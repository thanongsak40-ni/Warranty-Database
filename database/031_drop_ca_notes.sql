-- Migration 031: Drop notes column from project_common_area_coverages
-- เหตุผล: ไม่ใช้ notes ใน common area coverage แล้ว ลบออกจาก view + table

-- Step 1: Recreate view ไม่มี notes
DROP VIEW IF EXISTS v_common_area_warranty_status;

CREATE VIEW v_common_area_warranty_status AS
SELECT
    c.id,
    c.warranty_type_id,
    p.id                                                                AS project_id,
    p.project_code,
    p.name_th                                                           AS project_name,
    pt.name_th                                                          AS property_type,
    wt.name_th                                                          AS warranty_type,
    wt.code                                                             AS warranty_type_code,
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
    c.duration_value,
    c.duration_unit::TEXT                                               AS duration_unit
FROM  project_common_area_coverages c
JOIN  projects       p    ON p.id  = c.project_id
JOIN  property_types pt   ON pt.id = p.property_type_id
JOIN  warranty_types wt   ON wt.id = c.warranty_type_id;

-- Step 2: Drop column จาก table
ALTER TABLE project_common_area_coverages DROP COLUMN IF EXISTS notes;
