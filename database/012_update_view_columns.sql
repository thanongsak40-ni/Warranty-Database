-- Update v_unit_warranty_status to include extra columns
DROP VIEW IF EXISTS v_expiring_soon;
DROP VIEW IF EXISTS v_unit_warranty_status;

CREATE VIEW v_unit_warranty_status AS
SELECT
    u.id                    AS unit_id,
    p.project_code,
    p.name_th               AS project_name,
    u.unit_number,
    u.house_number,
    u.sale_type::TEXT,
    b.name_th               AS brand,
    pt.name_th              AS property_type,
    wt.name_th              AS warranty_type,
    c.base_date,
    c.expiry_date,
    COALESCE(c.extended_expiry_date, c.expiry_date) AS effective_expiry,
    CASE
        WHEN COALESCE(c.extended_expiry_date, c.expiry_date) >= CURRENT_DATE
            THEN 'active'
        ELSE 'expired'
    END                     AS warranty_status,
    COALESCE(c.extended_expiry_date, c.expiry_date) - CURRENT_DATE
                            AS days_remaining,
    u.owner_name,
    u.owner_contact,
    u.transfer_date,
    u.move_in_date,
    u.lease_start_date
FROM units u
JOIN projects              p  ON p.id  = u.project_id
JOIN product               b  ON LOWER(b.name_en) = u.sale_type::TEXT
JOIN property_types       pt  ON pt.id = p.property_type_id
JOIN unit_warranty_coverages c ON c.unit_id = u.id
JOIN warranty_types       wt  ON wt.id = c.warranty_type_id;

CREATE VIEW v_expiring_soon AS
SELECT * FROM v_unit_warranty_status
WHERE warranty_status = 'active'
  AND days_remaining BETWEEN 0 AND 90
ORDER BY days_remaining ASC;
