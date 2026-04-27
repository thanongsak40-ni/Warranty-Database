-- ============================================================
-- WARRANTY DATABASE  —  SENA / LivNex / RentNex
-- 019_subcategory_api_functions.sql
-- RPC Functions สำหรับ Query ตาม Subcategory
-- ============================================================

BEGIN;

-- ============================================================
-- FUNCTION 1: get_warranty_status_by_subcategory
-- ดึงสถานะประกันของยูนิต กรองตาม subcategory_id
--
-- Parameters:
--   p_subcategory_id  (required) — UUID ของ subcategory
--   p_project_id      (optional) — UUID ของโครงการ
--   p_unit_number     (optional) — Unit Number หรือ House Number
--   p_house_number    (optional) — House Number (ใช้แทน p_unit_number ได้)
--
-- Logic:
--   subcategory → issue_symptoms → warranty_policy_rules (per unit's policy_version)
--   → warranty_type_id → unit_warranty_coverages → สถานะจริง
-- ============================================================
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
                'project_code',     p.project_code,
                'project_name_th',  p.name_th,
                'unit_number',      u.unit_number,
                'house_number',     u.house_number,
                'owner_name',       u.owner_name,
                'owner_contact',    u.owner_contact,
                'subcategory_id',   sc.id,
                'subcategory_name', sc.name_th,
                'warranty_type',    wt.name_th,
                'warranty_status',  c.warranty_status,
                'base_date',        c.base_date,
                'expiry_date',      COALESCE(c.extended_expiry_date, c.expiry_date),
                'extended_expiry_date', c.extended_expiry_date,
                'days_remaining',   c.days_remaining,
                'duration_value',   c.duration_value,
                'duration_unit',    c.duration_unit::TEXT
            ) AS row_json,
            p.project_code,
            u.unit_number
        FROM units u
        JOIN projects p                ON p.id  = u.project_id
        JOIN unit_warranty_coverages c ON c.unit_id = u.id
        JOIN warranty_types wt         ON wt.id = c.warranty_type_id
        -- เชื่อมผ่าน policy rules เพื่อกรอง warranty_type ที่ตรงกับ subcategory นี้
        JOIN warranty_policy_rules wr
            ON wr.warranty_type_id    = wt.id
            AND wr.policy_version_id  = u.policy_version_id
            AND wr.is_active          = TRUE
        JOIN issue_symptoms iss ON iss.id = wr.issue_symptom_id
        JOIN subcategories sc  ON sc.id  = iss.subcategory_id
        WHERE u.is_active = TRUE
          AND sc.id = p_subcategory_id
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

-- ============================================================
-- FUNCTION 2: get_warranty_duration_by_subcategory
-- ดึงระยะเวลาประกัน (จาก policy rules) ของ subcategory นั้น
-- แสดงผลต่อยูนิต เพราะแต่ละยูนิตอาจล็อก policy_version ต่างกัน
--
-- Parameters:
--   p_subcategory_id  (required) — UUID ของ subcategory
--   p_project_id      (optional) — UUID ของโครงการ
--   p_unit_number     (optional) — Unit Number หรือ House Number
--   p_house_number    (optional) — House Number (ใช้แทน p_unit_number ได้)
-- ============================================================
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
        JOIN warranty_policy_rules wr
            ON wr.policy_version_id = u.policy_version_id
            AND wr.is_active        = TRUE
        JOIN issue_symptoms iss ON iss.id = wr.issue_symptom_id
        JOIN subcategories sc   ON sc.id  = iss.subcategory_id
        JOIN warranty_types wt  ON wt.id  = wr.warranty_type_id
        JOIN base_date_types bdt ON bdt.id = wr.base_date_type_id
        JOIN warranty_policy_versions pv ON pv.id = wr.policy_version_id
        WHERE u.is_active = TRUE
          AND sc.id = p_subcategory_id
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
