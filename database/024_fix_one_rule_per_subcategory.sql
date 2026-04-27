-- ============================================================
-- WARRANTY DATABASE — SENA / LivNex / RentNex
-- 024_fix_one_rule_per_subcategory.sql
--
-- แก้ไข migration 023 ที่ TEMP TABLE ไม่ทำงานใน Supabase API:
--   1. Soft-delete duplicate rules (ใช้ CTE แทน TEMP TABLE)
--   2. แก้ RPC function ให้ join ผ่าน warranty_type_id (ไม่ใช่ policy_rule_id)
--      และใช้ DISTINCT ON (u.id) เพื่อได้ 1 row ต่อ unit
-- ============================================================

BEGIN;

-- ─── Step 1: Soft-delete rules ที่ซ้ำ (เก็บแต่ที่ duration ยาวสุด) ──
-- ใช้ CTE ฝังตรงเลย ไม่ต้อง TEMP TABLE

WITH ranked_rules AS (
    SELECT
        wr.id,
        wr.policy_version_id,
        wr.brand_id,
        wr.property_type_id,
        wr.asset_scope_id,
        wr.subcategory_id,
        wr.condition_group,
        ROW_NUMBER() OVER (
            PARTITION BY
                wr.policy_version_id,
                wr.brand_id,
                wr.property_type_id,
                wr.asset_scope_id,
                wr.subcategory_id,
                wr.condition_group
            ORDER BY
                CASE wr.duration_unit
                    WHEN 'year'  THEN wr.duration_value * 365
                    WHEN 'month' THEN wr.duration_value * 30
                    ELSE wr.duration_value
                END DESC,
                wt.display_order ASC
        ) AS rn
    FROM warranty_policy_rules wr
    JOIN warranty_types wt ON wt.id = wr.warranty_type_id
    WHERE wr.is_active = TRUE
      AND wr.subcategory_id IS NOT NULL
)
UPDATE warranty_policy_rules
SET is_active = FALSE
WHERE id IN (
    SELECT id FROM ranked_rules WHERE rn > 1
);

-- ─── Step 2: Drop old unique constraint (ถ้ายังมี) ───────────
ALTER TABLE warranty_policy_rules
    DROP CONSTRAINT IF EXISTS warranty_policy_rules_policy_version_id_brand_id_property_ty;

ALTER TABLE warranty_policy_rules
    DROP CONSTRAINT IF EXISTS warranty_policy_rules_policy_version_id_brand_id_property_type_id_asset_scope_id_subcategory_id_warranty_type_id_condition_group_key;

-- ─── Step 3: สร้าง partial unique index ใหม่ ─────────────────
-- enforce 1 active rule ต่อ subcategory+condition_group
DROP INDEX IF EXISTS uq_policy_rule_per_subcategory;

CREATE UNIQUE INDEX uq_policy_rule_per_subcategory
    ON warranty_policy_rules (
        policy_version_id,
        brand_id,
        property_type_id,
        asset_scope_id,
        subcategory_id,
        COALESCE(condition_group, '')
    )
    WHERE is_active = TRUE AND subcategory_id IS NOT NULL;

-- ─── Step 4: แก้ get_warranty_status_by_subcategory ──────────
-- - join ผ่าน warranty_type_id (c.warranty_type_id = wr.warranty_type_id)
-- - เพิ่ม wr.policy_version_id = u.policy_version_id เพื่อ filter ถูก policy
-- - DISTINCT ON (u.id) เพื่อได้แค่ 1 row ต่อ unit เสมอ
-- - ORDER: u.id, expiry_date DESC → เลือก coverage ที่ expire ไกลสุด

CREATE OR REPLACE FUNCTION get_warranty_status_by_subcategory(
    p_subcategory_id  UUID,
    p_project_id      UUID    DEFAULT NULL,
    p_unit_number     VARCHAR DEFAULT NULL,
    p_house_number    VARCHAR DEFAULT NULL
)
RETURNS JSON
LANGUAGE plpgsql STABLE SECURITY DEFINER AS $$
DECLARE
    v_result JSON;
BEGIN
    SELECT COALESCE(json_agg(row_json ORDER BY project_code, unit_number), '[]'::JSON)
    INTO v_result
    FROM (
        SELECT DISTINCT ON (u.id)
            json_build_object(
                'project_code',         p.project_code,
                'project_name_th',      p.name_th,
                'unit_number',          u.unit_number,
                'house_number',         u.house_number,
                'owner_name',           u.owner_name,
                'owner_contact',        u.owner_contact,
                'subcategory_id',       sc.id,
                'subcategory_name',     sc.name_th,
                'warranty_type',        wt.name_th,
                'warranty_status',      c.warranty_status,
                'base_date',            c.base_date,
                'base_date_type',       bdt.name_th,
                'expiry_date',          COALESCE(c.extended_expiry_date, c.expiry_date),
                'extended_expiry_date', c.extended_expiry_date,
                'days_remaining',       c.days_remaining,
                'duration_value',       c.duration_value,
                'duration_unit',        c.duration_unit::TEXT
            ) AS row_json,
            p.project_code,
            u.unit_number
        FROM units u
        JOIN projects p ON p.id = u.project_id
        JOIN unit_warranty_coverages c ON c.unit_id = u.id
        JOIN warranty_types wt ON wt.id = c.warranty_type_id
        JOIN base_date_types bdt ON bdt.id = c.base_date_type_id
        JOIN warranty_policy_rules wr
            ON  wr.warranty_type_id   = c.warranty_type_id
            AND wr.policy_version_id  = u.policy_version_id
            AND wr.subcategory_id     = p_subcategory_id
            AND wr.is_active          = TRUE
        JOIN subcategories sc ON sc.id = wr.subcategory_id
        WHERE u.is_active = TRUE
          AND (p_project_id   IS NULL OR p.id           = p_project_id)
          AND (p_unit_number  IS NULL OR u.unit_number  = p_unit_number
                                     OR u.house_number  = p_unit_number)
          AND (p_house_number IS NULL OR u.house_number = p_house_number)
        ORDER BY
            u.id,
            -- เลือก coverage ที่ expire ไกลสุด (ดีที่สุดสำหรับลูกบ้าน)
            COALESCE(c.extended_expiry_date, c.expiry_date) DESC NULLS LAST
    ) sub;

    RETURN v_result;
END;
$$;

GRANT EXECUTE ON FUNCTION get_warranty_status_by_subcategory(UUID, UUID, VARCHAR, VARCHAR) TO anon;
GRANT EXECUTE ON FUNCTION get_warranty_status_by_subcategory(UUID, UUID, VARCHAR, VARCHAR) TO authenticated;

-- ─── Step 5: แก้ get_warranty_duration_by_subcategory ────────
-- function นี้ใช้ได้แล้วหลัง 023 แต่ rewrite ให้ consistent

CREATE OR REPLACE FUNCTION get_warranty_duration_by_subcategory(
    p_subcategory_id  UUID,
    p_project_id      UUID    DEFAULT NULL,
    p_unit_number     VARCHAR DEFAULT NULL,
    p_house_number    VARCHAR DEFAULT NULL
)
RETURNS JSON
LANGUAGE plpgsql STABLE SECURITY DEFINER AS $$
DECLARE
    v_result JSON;
BEGIN
    SELECT COALESCE(json_agg(row_json ORDER BY project_code, unit_number), '[]'::JSON)
    INTO v_result
    FROM (
        SELECT DISTINCT ON (u.id)
            json_build_object(
                'project_code',     p.project_code,
                'project_name_th',  p.name_th,
                'unit_number',      u.unit_number,
                'house_number',     u.house_number,
                'owner_name',       u.owner_name,
                'subcategory_id',   sc.id,
                'subcategory_name', sc.name_th,
                'warranty_type',    wt.name_th,
                'duration_value',   wr.duration_value,
                'duration_unit',    wr.duration_unit::TEXT,
                'base_date_type',   bdt.name_th,
                'policy_version',   pv.version_code,
                'condition_group',  wr.condition_group,
                'sla_days',         wr.sla_days,
                'notes',            wr.notes
            ) AS row_json,
            p.project_code,
            u.unit_number
        FROM units u
        JOIN projects p                   ON p.id = u.project_id
        JOIN warranty_policy_rules wr
            ON  wr.policy_version_id = u.policy_version_id
            AND wr.subcategory_id    = p_subcategory_id
            AND wr.is_active         = TRUE
        JOIN warranty_types wt             ON wt.id  = wr.warranty_type_id
        JOIN warranty_policy_versions pv   ON pv.id  = wr.policy_version_id
        JOIN base_date_types bdt           ON bdt.id = wr.base_date_type_id
        JOIN subcategories sc              ON sc.id  = wr.subcategory_id
        WHERE u.is_active = TRUE
          AND (p_project_id   IS NULL OR p.id           = p_project_id)
          AND (p_unit_number  IS NULL OR u.unit_number  = p_unit_number
                                     OR u.house_number  = p_unit_number)
          AND (p_house_number IS NULL OR u.house_number = p_house_number)
        ORDER BY
            u.id,
            CASE wr.duration_unit
                WHEN 'year'  THEN wr.duration_value * 365
                WHEN 'month' THEN wr.duration_value * 30
                ELSE wr.duration_value
            END DESC
    ) sub;

    RETURN v_result;
END;
$$;

GRANT EXECUTE ON FUNCTION get_warranty_duration_by_subcategory(UUID, UUID, VARCHAR, VARCHAR) TO anon;
GRANT EXECUTE ON FUNCTION get_warranty_duration_by_subcategory(UUID, UUID, VARCHAR, VARCHAR) TO authenticated;

COMMIT;
