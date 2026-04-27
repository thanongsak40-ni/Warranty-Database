-- ═══════════════════════════════════════════════════════════════════════════
-- 045: Reset Policy Versions + rules และย้าย coverages ให้ผูก rule ใหม่
--   1. Drop legacy NOT NULL (brand_id) ของ warranty_policy_rules
--   2. สำรอง map old_rule → (pv_id, warranty_type_id) ลง temp
--   3. สร้าง rule set ใหม่ (UNIT: SENA/LivNex/RentNex × คอนโด/บ้าน)
--   4. สร้าง PV COMMON_AREA ×3 + rules
--   5. Map coverages: old_rule → find PV ใหม่ของ unit (จาก sale_type+property_type)
--         → new_rule โดย (new_pv, warranty_type)
--   6. ลบ V3.2 + rule เก่าที่ไม่มี coverage ชี้แล้ว
-- ═══════════════════════════════════════════════════════════════════════════

BEGIN;

-- ── 1) Drop legacy NOT NULL ─────────────────────────────────────────────
ALTER TABLE warranty_policy_rules ALTER COLUMN brand_id DROP NOT NULL;

-- ── 2) สร้าง PV COMMON_AREA ×3 ถ้ายังไม่มี ──────────────────────────────
DO $$
DECLARE
  common_scope UUID := (SELECT id FROM asset_scopes WHERE name_en = 'COMMON_AREA');
  sena_id      UUID := (SELECT id FROM product WHERE name_en = 'SENA');
  livnex_id    UUID := (SELECT id FROM product WHERE name_en = 'LivNex');
  rentnex_id   UUID := (SELECT id FROM product WHERE name_en = 'RentNex');
BEGIN
  INSERT INTO warranty_policy_versions
    (version_code, name, description, product_id, property_type_id, asset_scope_id, effective_date, status)
  VALUES
    ('SENA_COMMON_V1',    'นโยบายรับประกันส่วนกลาง เสนา V1.0',    'ระยะประกันส่วนกลางของโครงการเสนา',    sena_id,    NULL, common_scope, '2025-01-01', 'active'),
    ('LIVNEX_COMMON_V1',  'นโยบายรับประกันส่วนกลาง LivNex V1.0',  'ระยะประกันส่วนกลางของโครงการ LivNex',  livnex_id,  NULL, common_scope, '2025-01-01', 'active'),
    ('RENTNEX_COMMON_V1', 'นโยบายรับประกันส่วนกลาง RentNex V1.0', 'ระยะประกันส่วนกลางของโครงการ RentNex', rentnex_id, NULL, common_scope, '2025-01-01', 'active')
  ON CONFLICT (version_code) DO NOTHING;
END $$;

-- ── 3) สร้าง rules ใหม่ของทุก PV (คู่ขนานกับ rule เก่า — ยังไม่ลบของเก่า) ──
DO $$
DECLARE
  unit_scope   UUID := (SELECT id FROM asset_scopes WHERE name_en = 'UNIT');
  common_scope UUID := (SELECT id FROM asset_scopes WHERE name_en = 'COMMON_AREA');
  bd_transfer  UUID := (SELECT id FROM base_date_types WHERE name_en = 'TRANSFER_DATE');
  bd_register  UUID := (SELECT id FROM base_date_types WHERE name_en = 'REGISTRATION_DATE');
  pt_condo     UUID := (SELECT id FROM property_types WHERE name_th = 'คอนโด');
  pt_house     UUID := (SELECT id FROM property_types WHERE name_th = 'บ้าน');
  wt_struct    UUID := (SELECT id FROM warranty_types WHERE code = 'STRUCTURE');
  wt_arch      UUID := (SELECT id FROM warranty_types WHERE code = 'ARCHITECTURE');
  wt_fix       UUID := (SELECT id FROM warranty_types WHERE code = 'FIXTURE');
  wt_fixess    UUID := (SELECT id FROM warranty_types WHERE code = 'FIXTURE_ESSENTIAL');
  wt_consum    UUID := (SELECT id FROM warranty_types WHERE code = 'CONSUMABLE');
  wt_free      UUID := (SELECT id FROM warranty_types WHERE code = 'FREEBIE');
  wt_archdec   UUID := (SELECT id FROM warranty_types WHERE code = 'ARCHITECTURE_DECO');
  wt_equip     UUID := (SELECT id FROM warranty_types WHERE code = 'EQUIPMENT_FIXTURE');
  wt_commeq    UUID := (SELECT id FROM warranty_types WHERE code = 'COMMON_EQUIPMENT');
  pv RECORD;
  pt_id UUID;
BEGIN
  -- UNIT PVs
  FOR pv IN SELECT id, version_code FROM warranty_policy_versions WHERE asset_scope_id = unit_scope AND version_code <> 'V3.2' LOOP
    pt_id := CASE WHEN pv.version_code LIKE '%CONDO%' THEN pt_condo ELSE pt_house END;
    -- ลบ rule เก่าที่ "ไม่ใช่" ถูก coverage อ้างอยู่ (ปลอดภัย) — แต่เพื่อความเรียบง่าย
    -- เราจะ insert rule ใหม่ที่ไม่ซ้ำก่อน แล้วลบ rule เก่าในขั้นท้ายสุด
    INSERT INTO warranty_policy_rules (policy_version_id, warranty_type_id, duration_value, duration_unit, base_date_type_id, asset_scope_id, property_type_id, is_active)
    SELECT pv.id, v.wt, v.dv, v.du, bd_transfer, unit_scope, pt_id, TRUE
    FROM (VALUES
      (wt_struct, 5::numeric, 'year'::duration_unit_enum),
      (wt_arch,   1, 'year'),
      (wt_fix,    1, 'year'),
      (wt_fixess, 2, 'year'),
      (wt_consum, 6, 'month'),
      (wt_free,   1, 'year')
    ) AS v(wt, dv, du)
    WHERE NOT EXISTS (
      SELECT 1 FROM warranty_policy_rules r2
      WHERE r2.policy_version_id = pv.id
        AND r2.warranty_type_id = v.wt
        AND r2.duration_value = v.dv
        AND r2.duration_unit = v.du
    );
  END LOOP;

  -- COMMON_AREA PVs
  FOR pv IN SELECT id FROM warranty_policy_versions WHERE asset_scope_id = common_scope LOOP
    INSERT INTO warranty_policy_rules (policy_version_id, warranty_type_id, duration_value, duration_unit, base_date_type_id, asset_scope_id, property_type_id, is_active)
    SELECT pv.id, v.wt, v.dv, v.du, bd_register, common_scope, pt_condo, TRUE
    FROM (VALUES
      (wt_struct,  5::numeric, 'year'::duration_unit_enum),
      (wt_archdec, 2, 'year'),
      (wt_equip,   1, 'year'),
      (wt_commeq,  1, 'year')
    ) AS v(wt, dv, du)
    WHERE NOT EXISTS (
      SELECT 1 FROM warranty_policy_rules r2
      WHERE r2.policy_version_id = pv.id AND r2.warranty_type_id = v.wt
    );
  END LOOP;
END $$;

-- ── 4) Re-map coverages ทั้งหมดที่ผูก rule ของ V3.2 → rule ใหม่ของ PV ใหม่ ──
UPDATE unit_warranty_coverages uwc
SET policy_rule_id = sub.new_rule_id,
    updated_at     = NOW()
FROM (
  SELECT uwc2.id AS coverage_id, new_rule.id AS new_rule_id
  FROM unit_warranty_coverages uwc2
  JOIN warranty_policy_rules old_rule ON old_rule.id = uwc2.policy_rule_id
  JOIN units u    ON u.id = uwc2.unit_id
  JOIN projects pr ON pr.id = u.project_id
  JOIN product p  ON (
     (u.sale_type = 'sena'    AND p.name_en = 'SENA') OR
     (u.sale_type = 'livnex'  AND p.name_en = 'LivNex') OR
     (u.sale_type = 'rentnex' AND p.name_en = 'RentNex')
  )
  JOIN warranty_policy_versions new_pv
    ON new_pv.product_id = p.id
   AND new_pv.asset_scope_id = (SELECT id FROM asset_scopes WHERE name_en = 'UNIT')
   AND (
         (pr.property_type_id = (SELECT id FROM property_types WHERE name_th='คอนโด')
          AND new_pv.version_code LIKE '%CONDO%')
      OR (pr.property_type_id = (SELECT id FROM property_types WHERE name_th='บ้าน')
          AND new_pv.version_code LIKE '%HOUSE%')
   )
  JOIN warranty_policy_rules new_rule
    ON new_rule.policy_version_id = new_pv.id
   AND new_rule.warranty_type_id = old_rule.warranty_type_id
   AND new_rule.is_active = TRUE
  WHERE old_rule.policy_version_id = (SELECT id FROM warranty_policy_versions WHERE version_code='V3.2')
) sub
WHERE uwc.id = sub.coverage_id;

-- ── 5) ลบ coverages ของ V3.2 ที่ map ไม่ได้ (warranty_type ไม่อยู่ใน UNIT) ──
DELETE FROM unit_warranty_coverages
WHERE policy_rule_id IN (
  SELECT id FROM warranty_policy_rules
  WHERE policy_version_id = (SELECT id FROM warranty_policy_versions WHERE version_code='V3.2')
);

-- ── 6) ลบ rule เก่าของ PV ใหม่ (ที่ไม่ใช่ของที่เราสร้างในขั้น 3) ─────
--      วิธี: ลบ rule ที่มี "คู่ซ้ำ" (pv × warranty_type) — เก็บเฉพาะตัวใหม่สุด
DELETE FROM warranty_policy_rules r
WHERE r.policy_version_id <> (SELECT id FROM warranty_policy_versions WHERE version_code='V3.2')
  AND EXISTS (
    SELECT 1 FROM warranty_policy_rules r2
    WHERE r2.policy_version_id = r.policy_version_id
      AND r2.warranty_type_id  = r.warranty_type_id
      AND r2.id <> r.id
      AND r2.created_at > r.created_at
  )
  AND NOT EXISTS (
    SELECT 1 FROM unit_warranty_coverages uwc WHERE uwc.policy_rule_id = r.id
  );

-- ── 7) ลบ V3.2 ────────────────────────────────────────────────────────
DELETE FROM warranty_policy_conditions WHERE policy_version_id = (SELECT id FROM warranty_policy_versions WHERE version_code='V3.2');
DELETE FROM warranty_policy_rules      WHERE policy_version_id = (SELECT id FROM warranty_policy_versions WHERE version_code='V3.2');
DELETE FROM warranty_policy_versions   WHERE version_code = 'V3.2';

-- ── 8) Verify ─────────────────────────────────────────────────────────
DO $$
DECLARE orphan INT;
BEGIN
  SELECT COUNT(*) INTO orphan
  FROM unit_warranty_coverages uwc
  LEFT JOIN warranty_policy_rules r ON r.id = uwc.policy_rule_id
  WHERE uwc.policy_rule_id IS NOT NULL AND r.id IS NULL;
  IF orphan > 0 THEN RAISE EXCEPTION 'dangling coverage pointers: %', orphan; END IF;
  RAISE NOTICE 'PVs: %',       (SELECT COUNT(*) FROM warranty_policy_versions);
  RAISE NOTICE 'Rules: %',     (SELECT COUNT(*) FROM warranty_policy_rules);
  RAISE NOTICE 'Coverages: %', (SELECT COUNT(*) FROM unit_warranty_coverages);
END $$;

COMMIT;
