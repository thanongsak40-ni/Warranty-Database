-- ============================================================
-- WARRANTY DATABASE — SENA / LivNex / RentNex
-- 023_one_rule_per_subcategory.sql
--
-- แก้ไขให้ 1 subcategory มีแค่ 1 warranty_policy_rule เสมอ
-- โดยเลือกเก็บ rule ที่มี duration ยาวที่สุด (เป็นธรรมต่อลูกบ้าน)
-- แล้วอัปเดต unique constraint + RPC functions ทั้งคู่
-- ============================================================

BEGIN;

-- ─── Step 1: หา rule ที่ "ดีที่สุด" ต่อ group ──────────────
-- group key = (policy_version_id, brand_id, property_type_id,
--              asset_scope_id, subcategory_id, condition_group)
-- เลือก rule ที่มี duration_in_days มากสุด
-- ถ้า duration เท่ากัน เลือก warranty_type display_order น้อยสุด

CREATE TEMP TABLE best_rules AS
SELECT DISTINCT ON (
    wr.policy_version_id,
    wr.brand_id,
    wr.property_type_id,
    wr.asset_scope_id,
    wr.subcategory_id,
    wr.condition_group
)
    wr.id AS keep_id
FROM warranty_policy_rules wr
JOIN warranty_types wt ON wt.id = wr.warranty_type_id
WHERE wr.is_active = TRUE
ORDER BY
    wr.policy_version_id,
    wr.brand_id,
    wr.property_type_id,
    wr.asset_scope_id,
    wr.subcategory_id,
    wr.condition_group,
    -- เลือก duration ยาวสุด (แปลงทุกอย่างเป็นวัน)
    CASE wr.duration_unit
        WHEN 'year'  THEN wr.duration_value * 365
        WHEN 'month' THEN wr.duration_value * 30
        ELSE wr.duration_value
    END DESC,
    wt.display_order ASC;

-- ─── Step 2: อัปเดต unit_warranty_coverages ─────────────────
-- ยูนิตที่ policy_rule_id ชี้ไป rule ที่จะถูกลบ
-- ให้ชี้ไปที่ best_rule ของ group เดียวกัน

UPDATE unit_warranty_coverages c
SET policy_rule_id = br.keep_id
FROM warranty_policy_rules old_rule
JOIN best_rules br ON TRUE
JOIN warranty_policy_rules best_rule ON best_rule.id = br.keep_id
WHERE c.policy_rule_id = old_rule.id
  AND old_rule.id <> br.keep_id
  AND old_rule.policy_version_id = best_rule.policy_version_id
  AND old_rule.brand_id          = best_rule.brand_id
  AND old_rule.property_type_id  = best_rule.property_type_id
  AND old_rule.asset_scope_id    = best_rule.asset_scope_id
  AND old_rule.subcategory_id    = best_rule.subcategory_id
  AND (old_rule.condition_group  = best_rule.condition_group
       OR (old_rule.condition_group IS NULL AND best_rule.condition_group IS NULL));

-- อัปเดต warranty_type_id ใน coverage ให้ตรงกับ rule ที่เลือกไว้ด้วย
UPDATE unit_warranty_coverages c
SET warranty_type_id = wr.warranty_type_id
FROM warranty_policy_rules wr
WHERE c.policy_rule_id = wr.id;

-- ─── Step 3: Soft-delete rules ที่ไม่ใช่ best ───────────────
UPDATE warranty_policy_rules
SET is_active = FALSE
WHERE id NOT IN (SELECT keep_id FROM best_rules)
  AND is_active = TRUE
  AND subcategory_id IS NOT NULL;

-- ─── Step 4: ปรับ unique constraint ─────────────────────────
-- เดิม: (policy_version_id, brand_id, property_type_id, asset_scope_id,
--        subcategory_id, warranty_type_id, condition_group)
-- ใหม่: ตัด warranty_type_id ออก → enforce 1 rule ต่อ subcategory

ALTER TABLE warranty_policy_rules
    DROP CONSTRAINT IF EXISTS warranty_policy_rules_policy_version_id_brand_id_property_ty;

ALTER TABLE warranty_policy_rules
    DROP CONSTRAINT IF EXISTS warranty_policy_rules_policy_version_id_brand_id_property_type_id_asset_scope_id_subcategory_id_warranty_type_id_condition_group_key;

-- สร้าง partial unique constraint เฉพาะ active rows
CREATE UNIQUE INDEX IF NOT EXISTS uq_policy_rule_per_subcategory
    ON warranty_policy_rules (
        policy_version_id, brand_id, property_type_id,
        asset_scope_id, subcategory_id, condition_group
    )
    WHERE is_active = TRUE AND subcategory_id IS NOT NULL;

-- ─── Step 5: อัปเดต get_warranty_status_by_subcategory ──────
-- เปลี่ยน DISTINCT ON (u.id, wt.id) → DISTINCT ON (u.id)
-- ให้ได้ 1 แถวต่อยูนิต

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
        -- DISTINCT ON (u.id) → 1 row ต่อ unit เสมอ
        -- ORDER ต้องขึ้นต้นด้วย u.id แล้วตามด้วย expiry DESC เพื่อเลือก coverage ที่ดีสุด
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
        JOIN projects p                ON p.id  = u.project_id
        JOIN unit_warranty_coverages c ON c.unit_id = u.id
        JOIN warranty_types wt         ON wt.id = c.warranty_type_id
        JOIN base_date_types bdt       ON bdt.id = c.base_date_type_id
        JOIN warranty_policy_rules wr
            ON wr.id                  = c.policy_rule_id
            AND wr.subcategory_id     = p_subcategory_id
            AND wr.is_active          = TRUE
        JOIN subcategories sc          ON sc.id = wr.subcategory_id
        WHERE u.is_active = TRUE
          AND (p_project_id   IS NULL OR p.id           = p_project_id)
          AND (p_unit_number  IS NULL OR u.unit_number  = p_unit_number
                                     OR u.house_number  = p_unit_number)
          AND (p_house_number IS NULL OR u.house_number = p_house_number)
        ORDER BY u.id,
                 COALESCE(c.extended_expiry_date, c.expiry_date) DESC
    ) sub;

    RETURN v_result;
END;
$$;

GRANT EXECUTE ON FUNCTION get_warranty_status_by_subcategory(UUID, UUID, VARCHAR, VARCHAR) TO anon;
GRANT EXECUTE ON FUNCTION get_warranty_status_by_subcategory(UUID, UUID, VARCHAR, VARCHAR) TO authenticated;

-- ─── Step 6: อัปเดต get_warranty_duration_by_subcategory ────
-- เช่นเดียวกัน — 1 row ต่อ unit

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
            ON wr.policy_version_id = u.policy_version_id
            AND wr.subcategory_id   = p_subcategory_id
            AND wr.is_active        = TRUE
        JOIN warranty_types wt             ON wt.id  = wr.warranty_type_id
        JOIN warranty_policy_versions pv   ON pv.id  = wr.policy_version_id
        JOIN base_date_types bdt           ON bdt.id = wr.base_date_type_id
        JOIN subcategories sc              ON sc.id  = wr.subcategory_id
        WHERE u.is_active = TRUE
          AND (p_project_id  IS NULL OR p.id           = p_project_id)
          AND (p_unit_number IS NULL OR u.unit_number  = p_unit_number
                                    OR u.house_number  = p_unit_number)
          AND (p_house_number IS NULL OR u.house_number = p_house_number)
        ORDER BY u.id,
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

DROP TABLE IF EXISTS best_rules;

COMMIT;
