-- =========================================================
-- 051_rename_policy_to_warranty_version.sql
--
-- Rename:
--   • TABLE  warranty_policy_versions  → warranty_versions
--   • COLUMN policy_version_id         → warranty_version_id
--             (units, repair_items, warranty_policy_rules, warranty_policy_conditions)
--   • PARAM  p_policy_version_id (in fn_evaluate_condition_group)
--                                      → p_warranty_version_id
--
-- ไม่แตะ:
--   • warranty_policy_rules / warranty_policy_conditions  (คำว่า "policy" หมายถึงนโยบาย/กฎ)
--   • version_code, policy_status_enum                    (ไม่ได้กำกวม)
--
-- หลังรัน migration นี้ ต้องอัปเดต API + Frontend ให้ใช้ชื่อใหม่
-- =========================================================

BEGIN;

-- ── 1. Drop dependent views (จะ recreate ทีหลัง) ───────────
DROP VIEW IF EXISTS v_unit_warranty_coverages    CASCADE;
DROP VIEW IF EXISTS v_unit_warranty_status       CASCADE;
DROP VIEW IF EXISTS v_common_area_warranty_status CASCADE;
DROP VIEW IF EXISTS v_expiring_soon              CASCADE;

-- ── 2. Drop functions ที่อ้างชื่อเก่า (จะ recreate ทีหลัง) ──
DROP FUNCTION IF EXISTS public.get_warranty_status(uuid, varchar)                                              CASCADE;
DROP FUNCTION IF EXISTS public.get_warranty_status_by_repair_item(uuid, uuid, varchar, varchar)                CASCADE;
DROP FUNCTION IF EXISTS public.get_warranty_duration_by_repair_item(uuid, uuid, varchar, varchar)              CASCADE;
DROP FUNCTION IF EXISTS public.fn_evaluate_condition_group(uuid, uuid, uuid, uuid)                             CASCADE;
DROP FUNCTION IF EXISTS public.fn_generate_unit_coverages(uuid)                                                CASCADE;

-- ── 3. Rename table ────────────────────────────────────────
ALTER TABLE warranty_policy_versions RENAME TO warranty_versions;

-- ── 4. Rename FK columns ───────────────────────────────────
ALTER TABLE units                 RENAME COLUMN policy_version_id TO warranty_version_id;
ALTER TABLE repair_items          RENAME COLUMN policy_version_id TO warranty_version_id;
ALTER TABLE warranty_policy_rules RENAME COLUMN policy_version_id TO warranty_version_id;

DO $$
BEGIN
    IF EXISTS (
        SELECT 1 FROM information_schema.columns
        WHERE table_name = 'warranty_policy_conditions'
          AND column_name = 'policy_version_id'
    ) THEN
        EXECUTE 'ALTER TABLE warranty_policy_conditions RENAME COLUMN policy_version_id TO warranty_version_id';
    END IF;
END $$;

-- ── 5. Rename indexes ──────────────────────────────────────
ALTER INDEX IF EXISTS idx_rules_policy_version RENAME TO idx_rules_warranty_version;
ALTER INDEX IF EXISTS idx_sub_policy_version   RENAME TO idx_sub_warranty_version;

-- ── 6. Recreate views ──────────────────────────────────────

CREATE VIEW v_unit_warranty_coverages AS
SELECT
    c.id, c.unit_id, c.warranty_type_id,
    c.base_date, c.expiry_date, c.extended_expiry_date,
    COALESCE(c.extended_expiry_date, c.expiry_date) AS effective_expiry,
    CASE
        WHEN (COALESCE(c.extended_expiry_date, c.expiry_date) - CURRENT_DATE) > 90  THEN 'active'
        WHEN (COALESCE(c.extended_expiry_date, c.expiry_date) - CURRENT_DATE) BETWEEN 0 AND 90 THEN 'expiring_soon'
        ELSE 'expired'
    END AS warranty_status,
    (COALESCE(c.extended_expiry_date, c.expiry_date) - CURRENT_DATE) AS days_remaining,
    c.notes, c.created_at, c.updated_at
FROM unit_warranty_coverages c;

CREATE VIEW v_common_area_warranty_status AS
SELECT
    c.id, c.warranty_type_id,
    p.id           AS project_id,
    p.project_code,
    p.name_th      AS project_name,
    pt.name_th     AS property_type,
    wt.name_th     AS warranty_type,
    wt.code        AS warranty_type_code,
    c.base_date, c.expiry_date, c.extended_expiry_date,
    COALESCE(c.extended_expiry_date, c.expiry_date) AS effective_expiry,
    CASE
        WHEN (COALESCE(c.extended_expiry_date, c.expiry_date) - CURRENT_DATE) > 90  THEN 'active'
        WHEN (COALESCE(c.extended_expiry_date, c.expiry_date) - CURRENT_DATE) BETWEEN 0 AND 90 THEN 'expiring_soon'
        ELSE 'expired'
    END AS warranty_status,
    (COALESCE(c.extended_expiry_date, c.expiry_date) - CURRENT_DATE) AS days_remaining,
    c.duration_value,
    c.duration_unit::TEXT AS duration_unit
FROM project_common_area_coverages c
JOIN projects       p   ON p.id  = c.project_id
JOIN property_types pt  ON pt.id = p.property_type_id
JOIN warranty_types wt  ON wt.id = c.warranty_type_id;

-- ── 7. Recreate functions ที่อ้างชื่อใหม่ ────────────────────

CREATE OR REPLACE FUNCTION public.fn_evaluate_condition_group(
    p_unit_id              uuid,
    p_warranty_version_id  uuid,
    p_brand_id             uuid,
    p_property_type_id     uuid
)
RETURNS character varying
LANGUAGE plpgsql STABLE AS $function$
DECLARE
    v_cond  warranty_policy_conditions%ROWTYPE;
    v_unit  units%ROWTYPE;
    v_proj  projects%ROWTYPE;
BEGIN
    SELECT * INTO v_unit FROM units WHERE id = p_unit_id;
    SELECT * INTO v_proj FROM projects WHERE id = v_unit.project_id;

    FOR v_cond IN
        SELECT *
        FROM warranty_policy_conditions
        WHERE warranty_version_id = p_warranty_version_id
          AND brand_id            = p_brand_id
          AND property_type_id    = p_property_type_id
        ORDER BY evaluation_order
    LOOP
        IF v_cond.condition_expression->>'field_a' = 'transfer_date'
           AND v_cond.condition_expression->>'field_b' = 'building_registration_date'
        THEN
            IF v_proj.building_registration_date IS NULL OR v_unit.transfer_date IS NULL THEN
                CONTINUE;
            END IF;

            CASE v_cond.condition_expression->>'operator'
                WHEN '<=' THEN
                    IF v_unit.transfer_date <=
                       v_proj.building_registration_date
                       + (v_cond.condition_expression->>'interval')::INTERVAL
                    THEN
                        RETURN v_cond.condition_group;
                    END IF;
                WHEN '>' THEN
                    IF v_unit.transfer_date >
                       v_proj.building_registration_date
                       + (v_cond.condition_expression->>'interval')::INTERVAL
                    THEN
                        RETURN v_cond.condition_group;
                    END IF;
                ELSE NULL;
            END CASE;
        END IF;
    END LOOP;

    RETURN NULL;
END;
$function$;

CREATE OR REPLACE FUNCTION public.fn_generate_unit_coverages(p_unit_id uuid)
RETURNS void
LANGUAGE plpgsql AS $function$
DECLARE
    v_unit      units%ROWTYPE;
    v_proj      projects%ROWTYPE;
    v_brand_id  UUID;
    v_cg        VARCHAR;
    v_rule      RECORD;
    v_base      DATE;
    v_expiry    DATE;
BEGIN
    SELECT * INTO v_unit FROM units WHERE id = p_unit_id;
    SELECT * INTO v_proj FROM projects WHERE id = v_unit.project_id;
    SELECT id INTO v_brand_id FROM product WHERE LOWER(name_en) = v_unit.sale_type::TEXT;

    v_cg := fn_evaluate_condition_group(
        p_unit_id, v_unit.warranty_version_id, v_brand_id, v_proj.property_type_id
    );

    DELETE FROM unit_warranty_coverages WHERE unit_id = p_unit_id;

    FOR v_rule IN
        SELECT DISTINCT ON (r.warranty_type_id)
               r.id            AS rule_id,
               r.warranty_type_id,
               r.duration_value,
               r.duration_unit,
               r.base_date_type_id,
               bdt.name_en     AS bdt_name,
               r.condition_group
        FROM warranty_policy_rules r
        JOIN base_date_types bdt ON bdt.id = r.base_date_type_id
        JOIN asset_scopes asc2   ON asc2.id = r.asset_scope_id
        WHERE r.warranty_version_id = v_unit.warranty_version_id
          AND r.brand_id            = v_brand_id
          AND r.property_type_id    = v_proj.property_type_id
          AND asc2.name_en          = 'UNIT'
          AND r.is_active           = TRUE
          AND (
              r.condition_group = v_cg
              OR r.condition_group IS NULL
          )
        ORDER BY r.warranty_type_id, r.duration_value DESC
    LOOP
        v_base := fn_resolve_base_date(p_unit_id, v_rule.bdt_name);
        IF v_base IS NULL THEN
            CONTINUE;
        END IF;
        v_expiry := fn_compute_expiry_date(v_base, v_rule.duration_value, v_rule.duration_unit);

        INSERT INTO unit_warranty_coverages
            (unit_id, warranty_type_id, policy_rule_id,
             base_date, base_date_type_id, duration_value, duration_unit,
             expiry_date, condition_matched)
        VALUES
            (p_unit_id, v_rule.warranty_type_id, v_rule.rule_id,
             v_base, v_rule.base_date_type_id, v_rule.duration_value, v_rule.duration_unit,
             v_expiry, v_cg)
        ON CONFLICT (unit_id, warranty_type_id) DO UPDATE
            SET base_date         = EXCLUDED.base_date,
                base_date_type_id = EXCLUDED.base_date_type_id,
                duration_value    = EXCLUDED.duration_value,
                duration_unit     = EXCLUDED.duration_unit,
                expiry_date       = EXCLUDED.expiry_date,
                condition_matched = EXCLUDED.condition_matched,
                policy_rule_id    = EXCLUDED.policy_rule_id,
                updated_at        = NOW();
    END LOOP;
END;
$function$;

CREATE OR REPLACE FUNCTION public.get_warranty_status(
    p_project_id   uuid    DEFAULT NULL,
    p_unit_number  varchar DEFAULT NULL
)
RETURNS json
LANGUAGE plpgsql STABLE SECURITY DEFINER AS $function$
DECLARE
    v_result JSON;
BEGIN
    SELECT COALESCE(json_agg(row_json ORDER BY project_code, unit_number, sort_order), '[]'::JSON)
    INTO v_result
    FROM (
        SELECT json_build_object(
            'project_code',          p.project_code,
            'name_en',               p.name_en,
            'name_th',               p.name_th,
            'unit_number',           u.unit_number,
            'sale_type',             u.sale_type::TEXT,
            'property_type',         pt.name_th,
            'transfer_date',         u.transfer_date,
            'move_in_date',          u.move_in_date,
            'base_date',             c.base_date,
            'base_date_type',        bdt.name_th,
            'base_date_type_en',     bdt.name_en,
            'owner_name',            u.owner_name,
            'owner_contact',         u.owner_contact,
            'warranty_type',         wt.name_th,
            'expiry_date',           c.expiry_date,
            'extended_expiry_date',  c.extended_expiry_date,
            'effective_expiry',      COALESCE(c.extended_expiry_date, c.expiry_date),
            'warranty_status',
                CASE
                    WHEN (COALESCE(c.extended_expiry_date, c.expiry_date) - CURRENT_DATE) > 90  THEN 'active'
                    WHEN (COALESCE(c.extended_expiry_date, c.expiry_date) - CURRENT_DATE) BETWEEN 0 AND 90 THEN 'expiring_soon'
                    ELSE 'expired'
                END,
            'days_remaining', (COALESCE(c.extended_expiry_date, c.expiry_date) - CURRENT_DATE)
        )                      AS row_json,
        p.project_code,
        u.unit_number,
        wt.code                AS sort_order
        FROM units u
        JOIN projects p                ON p.id  = u.project_id
        JOIN property_types pt         ON pt.id = p.property_type_id
        JOIN unit_warranty_coverages c ON c.unit_id = u.id
        JOIN warranty_types wt         ON wt.id = c.warranty_type_id
        LEFT JOIN base_date_types bdt  ON bdt.id = c.base_date_type_id
        WHERE u.is_active = TRUE
          AND (p_project_id  IS NULL OR p.id = p_project_id)
          AND (p_unit_number IS NULL OR u.unit_number = p_unit_number)
    ) sub;

    RETURN v_result;
END;
$function$;

CREATE OR REPLACE FUNCTION public.get_warranty_status_by_repair_item(
    p_repair_item_id uuid,
    p_project_id     uuid    DEFAULT NULL,
    p_unit_number    varchar DEFAULT NULL,
    p_house_number   varchar DEFAULT NULL
)
RETURNS json
LANGUAGE plpgsql STABLE SECURITY DEFINER AS $function$
DECLARE
    v_result       JSON;
    v_scope_name   VARCHAR;
    v_wt_id        UUID;
    v_wv_id        UUID;
BEGIN
    SELECT s.name_en, ri.warranty_type_id, ri.warranty_version_id
    INTO   v_scope_name, v_wt_id, v_wv_id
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
                'warranty_version',     wv.version_code,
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
        JOIN projects p              ON p.id = u.project_id
        JOIN repair_items ri         ON ri.id = p_repair_item_id
        JOIN warranty_types wt       ON wt.id = ri.warranty_type_id
        JOIN warranty_versions wv    ON wv.id = ri.warranty_version_id
        LEFT JOIN unit_warranty_coverages c
               ON c.unit_id = u.id
              AND c.warranty_type_id = ri.warranty_type_id
        LEFT JOIN base_date_types bdt ON bdt.id = c.base_date_type_id
        WHERE u.is_active = TRUE
          AND u.warranty_version_id = ri.warranty_version_id
          AND (p_project_id   IS NULL OR p.id           = p_project_id)
          AND (p_unit_number  IS NULL OR u.unit_number  = p_unit_number
                                     OR u.house_number  = p_unit_number)
          AND (p_house_number IS NULL OR u.house_number = p_house_number)
    ) sub;

    RETURN v_result;
END;
$function$;

CREATE OR REPLACE FUNCTION public.get_warranty_duration_by_repair_item(
    p_repair_item_id uuid,
    p_project_id     uuid    DEFAULT NULL,
    p_unit_number    varchar DEFAULT NULL,
    p_house_number   varchar DEFAULT NULL
)
RETURNS json
LANGUAGE plpgsql STABLE SECURITY DEFINER AS $function$
DECLARE
    v_result     JSON;
    v_scope_name VARCHAR;
    v_wt_id      UUID;
    v_wv_id      UUID;
BEGIN
    SELECT s.name_en, ri.warranty_type_id, ri.warranty_version_id
    INTO   v_scope_name, v_wt_id, v_wv_id
    FROM   repair_items ri
    JOIN   asset_scopes s ON s.id = ri.asset_scope_id
    WHERE  ri.id = p_repair_item_id;

    IF v_scope_name = 'COMMON_AREA' THEN RETURN '[]'::JSON; END IF;
    IF v_wt_id IS NULL OR v_wv_id IS NULL THEN RETURN '[]'::JSON; END IF;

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
                'warranty_version',   wv.version_code,
                'condition_group',    wr.condition_group,
                'sla_days',           wr.sla_days,
                'notes',              wr.notes
            ) AS row_json,
            p.project_code,
            u.unit_number
        FROM units u
        JOIN projects p                ON p.id = u.project_id
        JOIN repair_items ri           ON ri.id = p_repair_item_id
        JOIN warranty_types wt         ON wt.id = ri.warranty_type_id
        JOIN warranty_versions wv      ON wv.id = ri.warranty_version_id
        LEFT JOIN warranty_policy_rules wr
               ON wr.warranty_version_id = ri.warranty_version_id
              AND wr.warranty_type_id    = ri.warranty_type_id
              AND wr.is_active           = TRUE
        LEFT JOIN base_date_types bdt  ON bdt.id = wr.base_date_type_id
        WHERE u.is_active = TRUE
          AND u.warranty_version_id = ri.warranty_version_id
          AND (p_project_id   IS NULL OR p.id           = p_project_id)
          AND (p_unit_number  IS NULL OR u.unit_number  = p_unit_number
                                     OR u.house_number  = p_unit_number)
          AND (p_house_number IS NULL OR u.house_number = p_house_number)
        ORDER BY u.id
    ) sub;

    RETURN v_result;
END;
$function$;

COMMIT;

-- ── ตรวจสอบหลังรัน ─────────────────────────────────────────
-- SELECT to_regclass('warranty_versions');                -- ควรมีค่า
-- SELECT to_regclass('warranty_policy_versions');         -- ควรเป็น NULL
-- SELECT column_name FROM information_schema.columns
--   WHERE table_name='units' AND column_name LIKE '%version%';   -- warranty_version_id
