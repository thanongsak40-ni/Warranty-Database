-- ═══════════════════════════════════════════════════════════════════════════
-- 048: จัดข้อมูล Mockup ให้สอดคล้องกัน
--   1. ลบ repair_items ที่ผูก UNIT PV (UNIT ใช้ master อย่างเดียว)
--   2. ลบ UNIT coverages ที่ warranty_type ไม่อยู่ใน PV ใหม่
--   3. เติม UNIT coverages ให้ครบ 6 warranty_type ต่อยูนิต พร้อม policy_rule_id
-- ═══════════════════════════════════════════════════════════════════════════

BEGIN;

-- ── 1) ลบ repair_items ที่ผูกกับ UNIT PV ───────────────────────────────
DELETE FROM repair_items
WHERE policy_version_id IN (
  SELECT pv.id FROM warranty_policy_versions pv
  JOIN asset_scopes sc ON sc.id = pv.asset_scope_id
  WHERE sc.name_en = 'UNIT'
);

-- ── 2) ลบ UNIT coverages ที่ warranty_type ไม่อยู่ใน PV ใหม่ ──────────
DELETE FROM unit_warranty_coverages uwc
USING units u, projects pr, property_types pt, warranty_types wt, product p
WHERE uwc.unit_id = u.id
  AND u.project_id = pr.id
  AND pr.property_type_id = pt.id
  AND uwc.warranty_type_id = wt.id
  AND (
    (u.sale_type='sena'    AND p.name_en='SENA') OR
    (u.sale_type='livnex'  AND p.name_en='LivNex') OR
    (u.sale_type='rentnex' AND p.name_en='RentNex')
  )
  AND NOT EXISTS (
    SELECT 1 FROM warranty_policy_rules r
    JOIN warranty_policy_versions pv ON pv.id = r.policy_version_id
    WHERE pv.product_id = p.id
      AND pv.asset_scope_id = (SELECT id FROM asset_scopes WHERE name_en='UNIT')
      AND r.warranty_type_id = wt.id
      AND ((pt.name_th='คอนโด' AND pv.version_code LIKE '%CONDO%')
        OR (pt.name_th='บ้าน'  AND pv.version_code LIKE '%HOUSE%'))
  );

-- ── 3) เติม UNIT coverages ให้ครบ 6 warranty_type ต่อยูนิต ──────────
-- คำนวณ (unit × rule) ที่ควรมี → insert ส่วนที่ยังไม่มี
DO $$
DECLARE
  unit_scope UUID := (SELECT id FROM asset_scopes WHERE name_en='UNIT');
  bd_transfer UUID := (SELECT id FROM base_date_types WHERE name_en='TRANSFER_DATE');
  pt_condo UUID := (SELECT id FROM property_types WHERE name_th='คอนโด');
  pt_house UUID := (SELECT id FROM property_types WHERE name_th='บ้าน');
BEGIN
  INSERT INTO unit_warranty_coverages
    (unit_id, warranty_type_id, policy_rule_id,
     duration_value, duration_unit, base_date_type_id, base_date, expiry_date)
  SELECT u.id, r.warranty_type_id, r.id,
         r.duration_value, r.duration_unit, bd_transfer,
         COALESCE(u.transfer_date, u.move_in_date, u.lease_start_date, CURRENT_DATE),
         COALESCE(u.transfer_date, u.move_in_date, u.lease_start_date, CURRENT_DATE)
           + CASE r.duration_unit
               WHEN 'year'  THEN (r.duration_value * INTERVAL '1 year')
               WHEN 'month' THEN (r.duration_value * INTERVAL '1 month')
               WHEN 'day'   THEN (r.duration_value * INTERVAL '1 day')
             END
  FROM units u
  JOIN projects pr ON pr.id = u.project_id
  JOIN product p ON (
    (u.sale_type='sena'    AND p.name_en='SENA') OR
    (u.sale_type='livnex'  AND p.name_en='LivNex') OR
    (u.sale_type='rentnex' AND p.name_en='RentNex')
  )
  JOIN warranty_policy_versions pv ON pv.product_id = p.id
   AND pv.asset_scope_id = unit_scope
   AND ((pr.property_type_id = pt_condo AND pv.version_code LIKE '%CONDO%')
     OR (pr.property_type_id = pt_house AND pv.version_code LIKE '%HOUSE%'))
  JOIN warranty_policy_rules r ON r.policy_version_id = pv.id
  WHERE NOT EXISTS (
    SELECT 1 FROM unit_warranty_coverages uwc
    WHERE uwc.unit_id = u.id AND uwc.warranty_type_id = r.warranty_type_id
  );
END $$;

-- ── 4) Re-map coverages ที่มีอยู่แต่ policy_rule_id ยังไม่ตรง PV ใหม่ ──
UPDATE unit_warranty_coverages uwc
SET policy_rule_id = sub.rule_id,
    duration_value = sub.dv,
    duration_unit = sub.du,
    updated_at = NOW()
FROM (
  SELECT uwc2.id AS cov_id, r.id AS rule_id,
         r.duration_value AS dv, r.duration_unit AS du
  FROM unit_warranty_coverages uwc2
  JOIN units u ON u.id = uwc2.unit_id
  JOIN projects pr ON pr.id = u.project_id
  JOIN product p ON (
    (u.sale_type='sena'    AND p.name_en='SENA') OR
    (u.sale_type='livnex'  AND p.name_en='LivNex') OR
    (u.sale_type='rentnex' AND p.name_en='RentNex')
  )
  JOIN warranty_policy_versions pv
    ON pv.product_id = p.id
   AND pv.asset_scope_id = (SELECT id FROM asset_scopes WHERE name_en='UNIT')
   AND ((pr.property_type_id = (SELECT id FROM property_types WHERE name_th='คอนโด')
         AND pv.version_code LIKE '%CONDO%')
     OR (pr.property_type_id = (SELECT id FROM property_types WHERE name_th='บ้าน')
         AND pv.version_code LIKE '%HOUSE%'))
  JOIN warranty_policy_rules r
    ON r.policy_version_id = pv.id
   AND r.warranty_type_id = uwc2.warranty_type_id
) sub
WHERE uwc.id = sub.cov_id
  AND (uwc.policy_rule_id IS DISTINCT FROM sub.rule_id);

-- ── 5) Verify ─────────────────────────────────────────────────────────
DO $$
DECLARE
  total_units INT;
  total_cov   INT;
  mismatched  INT;
BEGIN
  SELECT COUNT(*) INTO total_units FROM units;
  SELECT COUNT(*) INTO total_cov FROM unit_warranty_coverages;
  -- คาดว่า coverages = units × 6
  RAISE NOTICE 'units=%, coverages=%, expected=%', total_units, total_cov, total_units*6;

  SELECT COUNT(*) INTO mismatched
  FROM unit_warranty_coverages uwc
  JOIN units u ON u.id = uwc.unit_id
  WHERE uwc.policy_rule_id IS NULL;
  RAISE NOTICE 'unit coverages with NULL rule: %', mismatched;
END $$;

COMMIT;
