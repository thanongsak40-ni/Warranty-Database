-- ═══════════════════════════════════════════════════════════════════════════
-- 042: Flatten warranty hierarchy
--   • Drop main_categories, issue_symptoms
--   • Rename subcategories → repair_items (inherit asset_scope_id from main_category)
--   • Collapse warranty_policy_rules to unique (policy_version, warranty_type)
--     - duration chosen via mode (most frequent); ties → longest duration
--     - drop subcategory_id / issue_symptom_id columns
--     - remap unit_warranty_coverages.policy_rule_id to the winner row
--   • Replace RPC: *_by_subcategory → *_by_repair_item
-- ═══════════════════════════════════════════════════════════════════════════

BEGIN;

-- ── 1. repair_items: add asset_scope_id (copy from main_category) ────────────
ALTER TABLE subcategories ADD COLUMN IF NOT EXISTS asset_scope_id UUID REFERENCES asset_scopes(id);

UPDATE subcategories sc
SET    asset_scope_id = mc.asset_scope_id
FROM   main_categories mc
WHERE  sc.main_category_id = mc.id
  AND  sc.asset_scope_id IS NULL;

-- ── 2. Build "winner rule" mapping per (policy_version, warranty_type) ──────
CREATE TEMP TABLE rule_winners AS
SELECT DISTINCT ON (policy_version_id, warranty_type_id)
    id AS winner_id,
    policy_version_id,
    warranty_type_id,
    brand_id, property_type_id, asset_scope_id,
    duration_value, duration_unit, base_date_type_id,
    condition_group, is_urgent, sla_days, notes
FROM (
    SELECT
        r.*,
        cnt
    FROM warranty_policy_rules r
    JOIN (
        SELECT policy_version_id, warranty_type_id, duration_value, duration_unit, COUNT(*) AS cnt
        FROM warranty_policy_rules
        WHERE is_active = TRUE
        GROUP BY policy_version_id, warranty_type_id, duration_value, duration_unit
    ) m
      ON m.policy_version_id = r.policy_version_id
     AND m.warranty_type_id  = r.warranty_type_id
     AND m.duration_value    = r.duration_value
     AND m.duration_unit     = r.duration_unit
    WHERE r.is_active = TRUE
) ranked
ORDER BY policy_version_id, warranty_type_id,
         cnt DESC,
         CASE duration_unit
             WHEN 'year'  THEN duration_value * 365
             WHEN 'month' THEN duration_value * 30
             ELSE duration_value
         END DESC;

-- ── 3. Remap unit_warranty_coverages.policy_rule_id to winner ───────────────
UPDATE unit_warranty_coverages c
SET    policy_rule_id = rw.winner_id
FROM   warranty_policy_rules old_r
JOIN   rule_winners rw
       ON rw.policy_version_id = old_r.policy_version_id
      AND rw.warranty_type_id  = old_r.warranty_type_id
WHERE  c.policy_rule_id = old_r.id
  AND  c.policy_rule_id <> rw.winner_id;

-- ── 4. Delete loser rules (keep only winners) ───────────────────────────────
DELETE FROM warranty_policy_rules
WHERE id NOT IN (SELECT winner_id FROM rule_winners);

-- ── 5. Drop subcategory_id / issue_symptom_id columns (+ their FKs) ─────────
ALTER TABLE warranty_policy_rules DROP COLUMN IF EXISTS subcategory_id;
ALTER TABLE warranty_policy_rules DROP COLUMN IF EXISTS issue_symptom_id;

-- Unique constraint: one rule per (policy_version, warranty_type)
ALTER TABLE warranty_policy_rules
    ADD CONSTRAINT warranty_policy_rules_pv_wt_uniq UNIQUE (policy_version_id, warranty_type_id);

-- ── 6. Drop legacy tables ───────────────────────────────────────────────────
DROP TABLE issue_symptoms CASCADE;

ALTER TABLE subcategories DROP COLUMN IF EXISTS main_category_id;
DROP TABLE main_categories CASCADE;

-- ── 7. Rename subcategories → repair_items ──────────────────────────────────
ALTER TABLE subcategories RENAME TO repair_items;

-- ── 8. Drop old RPCs ────────────────────────────────────────────────────────
DROP FUNCTION IF EXISTS public.get_warranty_status_by_subcategory(uuid, uuid, varchar, varchar);
DROP FUNCTION IF EXISTS public.get_warranty_duration_by_subcategory(uuid, uuid, varchar, varchar);

-- ── 9. New RPC: get_warranty_status_by_repair_item ──────────────────────────
CREATE OR REPLACE FUNCTION public.get_warranty_status_by_repair_item(
    p_repair_item_id uuid,
    p_project_id     uuid    DEFAULT NULL,
    p_unit_number    varchar DEFAULT NULL,
    p_house_number   varchar DEFAULT NULL
)
RETURNS json
LANGUAGE plpgsql
STABLE SECURITY DEFINER
AS $$
DECLARE
    v_result       JSON;
    v_scope_name   VARCHAR;
    v_wt_id        UUID;
    v_pv_id        UUID;
BEGIN
    SELECT s.name_en, ri.warranty_type_id, ri.policy_version_id
    INTO   v_scope_name, v_wt_id, v_pv_id
    FROM   repair_items ri
    JOIN   asset_scopes s ON s.id = ri.asset_scope_id
    WHERE  ri.id = p_repair_item_id;

    IF v_scope_name = 'COMMON_AREA' THEN RETURN '[]'::JSON; END IF;
    IF v_wt_id IS NULL THEN RETURN '[]'::JSON; END IF;

    SELECT COALESCE(json_agg(row_json ORDER BY project_code, unit_number), '[]'::JSON)
    INTO v_result
    FROM (
        SELECT
            json_build_object(
                'project_code',         p.project_code,
                'project_name_th',      p.name_th,
                'unit_number',          u.unit_number,
                'house_number',         u.house_number,
                'owner_name',           u.owner_name,
                'owner_contact',        u.owner_contact,
                'repair_item_id',       ri.id,
                'repair_item_name',     ri.name_th,
                'warranty_type',        wt.name_th,
                'warranty_type_code',   wt.code,
                'policy_version',       pv.version_code,
                'warranty_status',      CASE
                    WHEN (COALESCE(c.extended_expiry_date, c.expiry_date) - CURRENT_DATE) > 90 THEN 'active'
                    WHEN (COALESCE(c.extended_expiry_date, c.expiry_date) - CURRENT_DATE) BETWEEN 0 AND 90 THEN 'expiring_soon'
                    ELSE 'expired'
                END,
                'base_date',            c.base_date,
                'base_date_type',       bdt.name_th,
                'expiry_date',          COALESCE(c.extended_expiry_date, c.expiry_date),
                'extended_expiry_date', c.extended_expiry_date,
                'days_remaining',       (COALESCE(c.extended_expiry_date, c.expiry_date) - CURRENT_DATE),
                'duration_value',       c.duration_value,
                'duration_unit',        c.duration_unit::TEXT
            ) AS row_json,
            p.project_code,
            u.unit_number
        FROM units u
        JOIN projects p                    ON p.id = u.project_id
        JOIN repair_items ri               ON ri.id = p_repair_item_id
        JOIN warranty_types wt             ON wt.id = ri.warranty_type_id
        JOIN warranty_policy_versions pv   ON pv.id = ri.policy_version_id
        LEFT JOIN unit_warranty_coverages c
               ON c.unit_id = u.id
              AND c.warranty_type_id = ri.warranty_type_id
        LEFT JOIN base_date_types bdt      ON bdt.id = c.base_date_type_id
        WHERE u.is_active = TRUE
          AND u.policy_version_id = ri.policy_version_id
          AND (p_project_id   IS NULL OR p.id           = p_project_id)
          AND (p_unit_number  IS NULL OR u.unit_number  = p_unit_number
                                     OR u.house_number  = p_unit_number)
          AND (p_house_number IS NULL OR u.house_number = p_house_number)
    ) sub;

    RETURN v_result;
END;
$$;

-- ── 10. New RPC: get_warranty_duration_by_repair_item ───────────────────────
CREATE OR REPLACE FUNCTION public.get_warranty_duration_by_repair_item(
    p_repair_item_id uuid,
    p_project_id     uuid    DEFAULT NULL,
    p_unit_number    varchar DEFAULT NULL,
    p_house_number   varchar DEFAULT NULL
)
RETURNS json
LANGUAGE plpgsql
STABLE SECURITY DEFINER
AS $$
DECLARE
    v_result     JSON;
    v_scope_name VARCHAR;
    v_wt_id      UUID;
    v_pv_id      UUID;
BEGIN
    SELECT s.name_en, ri.warranty_type_id, ri.policy_version_id
    INTO   v_scope_name, v_wt_id, v_pv_id
    FROM   repair_items ri
    JOIN   asset_scopes s ON s.id = ri.asset_scope_id
    WHERE  ri.id = p_repair_item_id;

    IF v_scope_name = 'COMMON_AREA' THEN RETURN '[]'::JSON; END IF;
    IF v_wt_id IS NULL OR v_pv_id IS NULL THEN RETURN '[]'::JSON; END IF;

    SELECT COALESCE(json_agg(row_json ORDER BY project_code, unit_number), '[]'::JSON)
    INTO v_result
    FROM (
        SELECT DISTINCT ON (u.id)
            json_build_object(
                'project_code',       p.project_code,
                'project_name_th',    p.name_th,
                'unit_number',        u.unit_number,
                'house_number',       u.house_number,
                'owner_name',         u.owner_name,
                'repair_item_id',     ri.id,
                'repair_item_name',   ri.name_th,
                'warranty_type',      wt.name_th,
                'warranty_type_code', wt.code,
                'duration_value',     wr.duration_value,
                'duration_unit',      wr.duration_unit::TEXT,
                'base_date_type',     bdt.name_th,
                'policy_version',     pv.version_code,
                'condition_group',    wr.condition_group,
                'sla_days',           wr.sla_days,
                'notes',              wr.notes
            ) AS row_json,
            p.project_code,
            u.unit_number
        FROM units u
        JOIN projects p                  ON p.id = u.project_id
        JOIN repair_items ri             ON ri.id = p_repair_item_id
        JOIN warranty_types wt           ON wt.id = ri.warranty_type_id
        JOIN warranty_policy_versions pv ON pv.id = ri.policy_version_id
        LEFT JOIN warranty_policy_rules wr
               ON wr.policy_version_id = ri.policy_version_id
              AND wr.warranty_type_id  = ri.warranty_type_id
              AND wr.is_active         = TRUE
        LEFT JOIN base_date_types bdt    ON bdt.id = wr.base_date_type_id
        WHERE u.is_active = TRUE
          AND u.policy_version_id = ri.policy_version_id
          AND (p_project_id   IS NULL OR p.id           = p_project_id)
          AND (p_unit_number  IS NULL OR u.unit_number  = p_unit_number
                                     OR u.house_number  = p_unit_number)
          AND (p_house_number IS NULL OR u.house_number = p_house_number)
        ORDER BY u.id
    ) sub;

    RETURN v_result;
END;
$$;

-- ── 11. Verify ──────────────────────────────────────────────────────────────
DO $$
DECLARE
    v_repair_items  INT;
    v_rules         INT;
    v_legacy_exists INT;
BEGIN
    SELECT COUNT(*) INTO v_repair_items FROM repair_items;
    SELECT COUNT(*) INTO v_rules FROM warranty_policy_rules;
    SELECT COUNT(*) INTO v_legacy_exists
    FROM information_schema.tables
    WHERE table_schema = 'public'
      AND table_name IN ('main_categories','issue_symptoms','subcategories');

    RAISE NOTICE 'repair_items: %, warranty_policy_rules: %, legacy tables remaining: %',
                 v_repair_items, v_rules, v_legacy_exists;

    IF v_legacy_exists > 0 THEN
        RAISE EXCEPTION 'legacy tables still exist';
    END IF;
END $$;

COMMIT;
