-- ============================================================
-- WARRANTY DATABASE  —  SENA / LivNex / RentNex
-- 021_add_base_date_type_to_responses.sql
--
-- เพิ่ม base_date_type (name_th) ใน response ของทุก endpoint
-- ที่มี base_date อยู่แล้ว:
--   1. get_warranty_status
--   2. get_warranty_status_by_subcategory
-- ============================================================

BEGIN;

-- ─────────────────────────────────────────────────────────
-- 1. get_warranty_status
--    เพิ่ม JOIN base_date_types และ base_date_type field
-- ─────────────────────────────────────────────────────────
CREATE OR REPLACE FUNCTION get_warranty_status(
    p_project_id   UUID    DEFAULT NULL,
    p_unit_number  VARCHAR DEFAULT NULL
)
RETURNS JSON
LANGUAGE plpgsql STABLE SECURITY DEFINER AS $$
DECLARE
    v_result JSON;
BEGIN
    SELECT COALESCE(json_agg(row_json ORDER BY project_code, unit_number, sort_order), '[]'::JSON)
    INTO v_result
    FROM (
        SELECT json_build_object(
            'project_code',    p.project_code,
            'name_en',         p.name_en,
            'name_th',         p.name_th,
            'unit_number',     u.unit_number,
            'house_number',    u.house_number,
            'sale_type',       u.sale_type::TEXT,
            'property_type',   pt.name_th,
            'transfer_date',   u.transfer_date,
            'move_in_date',    u.move_in_date,
            'base_date',       c.base_date,
            'base_date_type',  bdt.name_th,
            'owner_name',      u.owner_name,
            'owner_contact',   u.owner_contact,
            'warranty_type',   wt.name_th,
            'warranty_status',
                CASE WHEN COALESCE(c.extended_expiry_date, c.expiry_date) >= CURRENT_DATE
                     THEN 'active' ELSE 'expired' END,
            'expiry_date',     COALESCE(c.extended_expiry_date, c.expiry_date),
            'days_remaining',  (COALESCE(c.extended_expiry_date, c.expiry_date) - CURRENT_DATE)
        )                      AS row_json,
        p.project_code,
        u.unit_number,
        wt.display_order       AS sort_order
        FROM units u
        JOIN projects p                ON p.id  = u.project_id
        JOIN property_types pt         ON pt.id = p.property_type_id
        JOIN unit_warranty_coverages c ON c.unit_id = u.id
        JOIN warranty_types wt         ON wt.id = c.warranty_type_id
        JOIN base_date_types bdt       ON bdt.id = c.base_date_type_id
        WHERE u.is_active = TRUE
          AND (p_project_id  IS NULL OR p.id = p_project_id)
          AND (p_unit_number IS NULL OR u.unit_number  = p_unit_number
                                    OR u.house_number  = p_unit_number)
    ) sub;

    RETURN v_result;
END;
$$;

GRANT EXECUTE ON FUNCTION get_warranty_status(UUID, VARCHAR) TO anon;
GRANT EXECUTE ON FUNCTION get_warranty_status(UUID, VARCHAR) TO authenticated;

-- ─────────────────────────────────────────────────────────
-- 2. get_warranty_status_by_subcategory
--    เพิ่ม base_date_type field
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

COMMIT;
