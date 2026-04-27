-- ============================================================
-- WARRANTY DATABASE  —  SENA / LivNex / RentNex
-- 020_rules_to_subcategory.sql
--
-- REFACTOR: ย้าย warranty_policy_rules จาก issue_symptom level
--           ไปเป็น subcategory level
--
-- เหตุผล: ทุกอาการในหมวดย่อยเดียวกันมีระยะประกันเท่ากัน
--         → กฎประกันควรอยู่ที่ subcategory ไม่ใช่ symptom
-- ============================================================

BEGIN;

-- ─────────────────────────────────────────────────────────
-- STEP 1: เพิ่ม subcategory_id column
-- ─────────────────────────────────────────────────────────
ALTER TABLE warranty_policy_rules
    ADD COLUMN IF NOT EXISTS subcategory_id UUID REFERENCES subcategories(id);

-- ─────────────────────────────────────────────────────────
-- STEP 2: Populate subcategory_id จาก issue_symptom_id เดิม
-- ─────────────────────────────────────────────────────────
UPDATE warranty_policy_rules wr
SET subcategory_id = iss.subcategory_id
FROM issue_symptoms iss
WHERE iss.id = wr.issue_symptom_id
  AND wr.subcategory_id IS NULL;

-- ─────────────────────────────────────────────────────────
-- STEP 3: Deduplicate — เก็บไว้แค่ 1 row ต่อ
--   (policy_version_id, brand_id, property_type_id,
--    asset_scope_id, subcategory_id, warranty_type_id, condition_group)
-- ─────────────────────────────────────────────────────────
-- NULL out policy_rule_id references ก่อน delete เพื่อหลีกเลี่ยง FK violation
UPDATE unit_warranty_coverages
SET policy_rule_id = NULL
WHERE policy_rule_id IN (
    SELECT id FROM (
        SELECT id,
               ROW_NUMBER() OVER (
                   PARTITION BY policy_version_id, brand_id, property_type_id,
                                asset_scope_id, subcategory_id, warranty_type_id,
                                COALESCE(condition_group, '__NULL__')
                   ORDER BY created_at ASC
               ) AS rn
        FROM warranty_policy_rules
        WHERE subcategory_id IS NOT NULL
    ) ranked
    WHERE rn > 1
);

DELETE FROM warranty_policy_rules
WHERE id IN (
    SELECT id FROM (
        SELECT id,
               ROW_NUMBER() OVER (
                   PARTITION BY policy_version_id, brand_id, property_type_id,
                                asset_scope_id, subcategory_id, warranty_type_id,
                                COALESCE(condition_group, '__NULL__')
                   ORDER BY created_at ASC
               ) AS rn
        FROM warranty_policy_rules
        WHERE subcategory_id IS NOT NULL
    ) ranked
    WHERE rn > 1
);

-- ─────────────────────────────────────────────────────────
-- STEP 4: ปรับ index ใหม่
-- ─────────────────────────────────────────────────────────
DROP INDEX IF EXISTS idx_policy_rules_symptom;

CREATE INDEX IF NOT EXISTS idx_policy_rules_subcategory
    ON warranty_policy_rules (subcategory_id);

-- ─────────────────────────────────────────────────────────
-- STEP 5: ทำให้ issue_symptom_id เป็น nullable
--   (เก็บไว้ก่อน ไม่ลบทิ้ง เพื่อ backwards compat)
-- ─────────────────────────────────────────────────────────
ALTER TABLE warranty_policy_rules
    ALTER COLUMN issue_symptom_id DROP NOT NULL;

-- ─────────────────────────────────────────────────────────
-- STEP 6: Drop unique constraint เดิม + สร้างใหม่ที่ subcategory level
-- ─────────────────────────────────────────────────────────
ALTER TABLE warranty_policy_rules
    DROP CONSTRAINT IF EXISTS warranty_policy_rules_policy_version_id_brand_id_property_type_key;

-- Unique ใหม่: 1 กฎต่อ (version, brand, property, scope, subcategory, warranty_type, condition)
ALTER TABLE warranty_policy_rules
    DROP CONSTRAINT IF EXISTS uq_policy_rules_subcategory;

ALTER TABLE warranty_policy_rules
    ADD CONSTRAINT uq_policy_rules_subcategory
    UNIQUE (policy_version_id, brand_id, property_type_id,
            asset_scope_id, subcategory_id, warranty_type_id, condition_group);

-- ─────────────────────────────────────────────────────────
-- STEP 7: อัปเดต fn_check_warranty_coverage
--   เดิม: หา warranty_type จาก issue_symptom_id
--   ใหม่: หา subcategory จาก issue_symptom → หา warranty_type จาก subcategory
-- ─────────────────────────────────────────────────────────
CREATE OR REPLACE FUNCTION fn_check_warranty_coverage(
    p_unit_id        UUID,
    p_symptom_id     UUID,
    p_check_date     DATE DEFAULT CURRENT_DATE
) RETURNS TEXT
LANGUAGE plpgsql STABLE AS $$
DECLARE
    v_wt_id        UUID;
    v_subcategory  UUID;
    v_coverage     unit_warranty_coverages%ROWTYPE;
    v_ext          warranty_extensions%ROWTYPE;
BEGIN
    -- หา subcategory จาก symptom ก่อน
    SELECT subcategory_id INTO v_subcategory
    FROM issue_symptoms
    WHERE id = p_symptom_id;

    IF v_subcategory IS NULL THEN
        RETURN 'out_of_warranty';
    END IF;

    -- หา warranty_type จาก policy rule ของยูนิตนี้ ผ่าน subcategory
    SELECT r.warranty_type_id INTO v_wt_id
    FROM warranty_policy_rules r
    JOIN units u ON u.policy_version_id = r.policy_version_id
    JOIN projects p ON p.id = u.project_id
                   AND p.property_type_id = r.property_type_id
    JOIN product b ON b.id = r.brand_id
                  AND LOWER(b.name_en) = u.sale_type::TEXT
    WHERE u.id = p_unit_id
      AND r.subcategory_id = v_subcategory
      AND r.is_active = TRUE
    ORDER BY r.duration_value DESC
    LIMIT 1;

    IF v_wt_id IS NULL THEN
        RETURN 'out_of_warranty';
    END IF;

    -- ดึง coverage
    SELECT * INTO v_coverage
    FROM unit_warranty_coverages
    WHERE unit_id = p_unit_id
      AND warranty_type_id = v_wt_id;

    IF NOT FOUND THEN
        RETURN 'out_of_warranty';
    END IF;

    -- ตรวจ extended_expiry_date ก่อน
    IF v_coverage.extended_expiry_date IS NOT NULL
       AND p_check_date <= v_coverage.extended_expiry_date THEN
        RETURN 'extended';
    END IF;

    -- ตรวจ expiry_date ปกติ
    IF p_check_date <= v_coverage.expiry_date THEN
        RETURN 'in_warranty';
    END IF;

    -- ตรวจ goodwill
    SELECT * INTO v_ext
    FROM warranty_extensions
    WHERE unit_id = p_unit_id
      AND (warranty_type_id = v_wt_id OR warranty_type_id IS NULL)
      AND extension_type = 'goodwill'
      AND status = 'approved'
    ORDER BY approved_at DESC
    LIMIT 1;

    IF FOUND THEN
        RETURN 'goodwill';
    END IF;

    RETURN 'out_of_warranty';
END;
$$;

-- ─────────────────────────────────────────────────────────
-- STEP 8: อัปเดต 019 RPC functions ให้ join โดยตรงที่ subcategory_id
--         ไม่ต้องผ่าน issue_symptoms อีกต่อไป
-- ─────────────────────────────────────────────────────────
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
        SELECT DISTINCT ON (u.id, wt.id)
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
        -- Join โดยตรงที่ subcategory_id (ไม่ผ่าน issue_symptoms แล้ว)
        JOIN warranty_policy_rules wr
            ON wr.warranty_type_id    = wt.id
            AND wr.policy_version_id  = u.policy_version_id
            AND wr.subcategory_id     = p_subcategory_id
            AND wr.is_active          = TRUE
        JOIN subcategories sc ON sc.id = wr.subcategory_id
        WHERE u.is_active = TRUE
          AND (p_project_id   IS NULL OR p.id            = p_project_id)
          AND (p_unit_number  IS NULL OR u.unit_number   = p_unit_number
                                     OR u.house_number   = p_unit_number)
          AND (p_house_number IS NULL OR u.house_number  = p_house_number)
    ) sub;

    RETURN v_result;
END;
$$;

GRANT EXECUTE ON FUNCTION get_warranty_status_by_subcategory(UUID, UUID, VARCHAR, VARCHAR) TO anon;
GRANT EXECUTE ON FUNCTION get_warranty_status_by_subcategory(UUID, UUID, VARCHAR, VARCHAR) TO authenticated;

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
    SELECT COALESCE(json_agg(row_json ORDER BY project_code, unit_number, warranty_type_name), '[]'::JSON)
    INTO v_result
    FROM (
        SELECT DISTINCT ON (u.id, wr.warranty_type_id)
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
            u.unit_number,
            wt.name_th AS warranty_type_name
        FROM units u
        JOIN projects p ON p.id = u.project_id
        -- Join โดยตรงที่ subcategory_id
        JOIN warranty_policy_rules wr
            ON wr.policy_version_id = u.policy_version_id
            AND wr.subcategory_id   = p_subcategory_id
            AND wr.is_active        = TRUE
        JOIN subcategories sc    ON sc.id   = wr.subcategory_id
        JOIN warranty_types wt   ON wt.id   = wr.warranty_type_id
        JOIN base_date_types bdt ON bdt.id  = wr.base_date_type_id
        JOIN warranty_policy_versions pv ON pv.id = wr.policy_version_id
        WHERE u.is_active = TRUE
          AND (p_project_id   IS NULL OR p.id           = p_project_id)
          AND (p_unit_number  IS NULL OR u.unit_number  = p_unit_number
                                     OR u.house_number  = p_unit_number)
          AND (p_house_number IS NULL OR u.house_number = p_house_number)
    ) sub;

    RETURN v_result;
END;
$$;

GRANT EXECUTE ON FUNCTION get_warranty_duration_by_subcategory(UUID, UUID, VARCHAR, VARCHAR) TO anon;
GRANT EXECUTE ON FUNCTION get_warranty_duration_by_subcategory(UUID, UUID, VARCHAR, VARCHAR) TO authenticated;

COMMIT;
