-- ============================================================
-- Migration 032: Add effective_expiry to unit warranty layer
-- เพื่อให้สอดคล้องกับ v_common_area_warranty_status
-- ============================================================

-- ─── 1. View v_unit_warranty_coverages ───────────────────────
-- เพิ่ม effective_expiry, warranty_status, days_remaining
-- UnitDetail.tsx จะ query จาก view นี้แทน table โดยตรง
-- ─────────────────────────────────────────────────────────────
CREATE OR REPLACE VIEW v_unit_warranty_coverages AS
SELECT
    c.id,
    c.unit_id,
    c.warranty_type_id,
    c.base_date,
    c.expiry_date,
    c.extended_expiry_date,
    COALESCE(c.extended_expiry_date, c.expiry_date)                    AS effective_expiry,
    CASE
        WHEN (COALESCE(c.extended_expiry_date, c.expiry_date) - CURRENT_DATE) > 90  THEN 'active'
        WHEN (COALESCE(c.extended_expiry_date, c.expiry_date) - CURRENT_DATE) BETWEEN 0 AND 90 THEN 'expiring_soon'
        ELSE 'expired'
    END                                                                 AS warranty_status,
    (COALESCE(c.extended_expiry_date, c.expiry_date) - CURRENT_DATE)  AS days_remaining,
    c.notes,
    c.created_at,
    c.updated_at
FROM unit_warranty_coverages c;

GRANT SELECT ON v_unit_warranty_coverages TO anon, authenticated;

-- ─── 2. อัปเดต RPC get_warranty_status ───────────────────────
-- เพิ่ม effective_expiry แยกจาก expiry_date (ซึ่งเป็นต้นฉบับ)
-- ─────────────────────────────────────────────────────────────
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
            'expiry_date',         c.expiry_date,
            'extended_expiry_date', c.extended_expiry_date,
            'effective_expiry',    COALESCE(c.extended_expiry_date, c.expiry_date),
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

GRANT EXECUTE ON FUNCTION get_warranty_status(UUID, VARCHAR) TO anon;
GRANT EXECUTE ON FUNCTION get_warranty_status(UUID, VARCHAR) TO authenticated;
