-- ============================================================
-- 007_api_rpc_functions.sql
-- RPC Functions สำหรับ Supabase REST API
-- เรียกผ่าน POST /rest/v1/rpc/get_warranty_status
-- ============================================================

BEGIN;

-- =========================================================
-- FUNCTION: get_warranty_status
-- ดึงข้อมูลสถานะประกันแบบ flat list (1 row = 1 warranty)
--
-- Parameters:
--   p_project_id  (optional) — กรองเฉพาะโครงการ
--   p_unit_number (optional) — กรองเฉพาะห้อง/ยูนิต
--
-- Usage:
--   ดึงทั้งหมด:    POST {}
--   รายโครงการ:    POST { "p_project_id": 1 }
--   รายห้อง:       POST { "p_project_id": 1, "p_unit_number": "59/101" }
-- =========================================================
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
            'project_code',   p.project_code,
            'name_en',        p.name_en,
            'name_th',        p.name_th,
            'unit_number',    u.unit_number,
            'sale_type',      u.sale_type::TEXT,
            'property_type',  pt.name_th,
            'transfer_date',  u.transfer_date,
            'move_in_date',   u.move_in_date,
            'base_date',      c.base_date,
            'owner_name',     u.owner_name,
            'owner_contact',  u.owner_contact,
            'warranty_type',  wt.name_th,
            'warranty_status',
                CASE WHEN COALESCE(c.extended_expiry_date, c.expiry_date) >= CURRENT_DATE
                     THEN 'active' ELSE 'expired' END,
            'expiry_date',    COALESCE(c.extended_expiry_date, c.expiry_date),
            'days_remaining', (COALESCE(c.extended_expiry_date, c.expiry_date) - CURRENT_DATE)
        )                      AS row_json,
        p.project_code,
        u.unit_number,
        wt.display_order       AS sort_order
        FROM units u
        JOIN projects p                ON p.id  = u.project_id
        JOIN property_types pt         ON pt.id = p.property_type_id
        JOIN unit_warranty_coverages c ON c.unit_id = u.id
        JOIN warranty_types wt         ON wt.id = c.warranty_type_id
        WHERE u.is_active = TRUE
          AND (p_project_id  IS NULL OR p.id = p_project_id)
          AND (p_unit_number IS NULL OR u.unit_number = p_unit_number)
    ) sub;

    RETURN v_result;
END;
$$;

-- =========================================================
-- PERMISSIONS: อนุญาตให้ anon / authenticated เรียกได้
-- =========================================================
GRANT EXECUTE ON FUNCTION get_warranty_status(UUID, VARCHAR) TO anon;
GRANT EXECUTE ON FUNCTION get_warranty_status(UUID, VARCHAR) TO authenticated;

COMMIT;
