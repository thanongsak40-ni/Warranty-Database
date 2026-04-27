-- ═══════════════════════════════════════════════════════════════════════════
-- 049: แยก Policy Version ส่วนกลางเป็น 2 ตัว ตาม property_type
--      COMMON_V1 → COMMON_CONDO_V1 + COMMON_HOUSE_V1
-- ═══════════════════════════════════════════════════════════════════════════

BEGIN;

DO $$
DECLARE
  old_pv      UUID := (SELECT id FROM warranty_policy_versions WHERE version_code='COMMON_V1');
  common_scp  UUID := (SELECT id FROM asset_scopes WHERE name_en='COMMON_AREA');
  pt_condo    UUID := (SELECT id FROM property_types WHERE name_th='คอนโด');
  pt_house    UUID := (SELECT id FROM property_types WHERE name_th='บ้าน');
  bd_register UUID := (SELECT id FROM base_date_types WHERE name_en='REGISTRATION_DATE');
  new_condo   UUID;
  new_house   UUID;
BEGIN
  IF old_pv IS NULL THEN RAISE EXCEPTION 'COMMON_V1 not found'; END IF;

  -- 1) สร้าง PV ใหม่ 2 ตัว
  INSERT INTO warranty_policy_versions
    (version_code, name, description, product_id, property_type_id, asset_scope_id, effective_date, status)
  VALUES
    ('COMMON_CONDO_V1', 'นโยบายรับประกันส่วนกลาง คอนโด V1.0', 'ระยะประกันส่วนกลางของคอนโด', NULL, pt_condo, common_scp, '2025-01-01', 'active'),
    ('COMMON_HOUSE_V1', 'นโยบายรับประกันส่วนกลาง บ้าน V1.0',  'ระยะประกันส่วนกลางของบ้าน',  NULL, pt_house, common_scp, '2025-01-01', 'active');

  SELECT id INTO new_condo FROM warranty_policy_versions WHERE version_code='COMMON_CONDO_V1';
  SELECT id INTO new_house FROM warranty_policy_versions WHERE version_code='COMMON_HOUSE_V1';

  -- 2) Copy rules จาก old → ใหม่ (เปลี่ยน property_type ให้ตรง)
  INSERT INTO warranty_policy_rules
    (policy_version_id, warranty_type_id, duration_value, duration_unit, base_date_type_id, asset_scope_id, property_type_id, is_active)
  SELECT new_condo, r.warranty_type_id, r.duration_value, r.duration_unit, r.base_date_type_id, common_scp, pt_condo, TRUE
  FROM warranty_policy_rules r WHERE r.policy_version_id = old_pv;

  INSERT INTO warranty_policy_rules
    (policy_version_id, warranty_type_id, duration_value, duration_unit, base_date_type_id, asset_scope_id, property_type_id, is_active)
  SELECT new_house, r.warranty_type_id, r.duration_value, r.duration_unit, r.base_date_type_id, common_scp, pt_house, TRUE
  FROM warranty_policy_rules r WHERE r.policy_version_id = old_pv;

  -- 3) Copy repair_items จาก old → ใหม่ทั้ง 2
  INSERT INTO repair_items (name_th, asset_scope_id, policy_version_id, warranty_type_id, is_active)
  SELECT ri.name_th, ri.asset_scope_id, new_condo, ri.warranty_type_id, ri.is_active
  FROM repair_items ri WHERE ri.policy_version_id = old_pv;

  INSERT INTO repair_items (name_th, asset_scope_id, policy_version_id, warranty_type_id, is_active)
  SELECT ri.name_th, ri.asset_scope_id, new_house, ri.warranty_type_id, ri.is_active
  FROM repair_items ri WHERE ri.policy_version_id = old_pv;

  -- 4) ลบ old PV (repair_items, rules, conditions)
  DELETE FROM repair_items WHERE policy_version_id = old_pv;
  DELETE FROM warranty_policy_conditions WHERE policy_version_id = old_pv;
  DELETE FROM warranty_policy_rules WHERE policy_version_id = old_pv;
  DELETE FROM warranty_policy_versions WHERE id = old_pv;

  RAISE NOTICE 'Split done. condo_pv=%, house_pv=%', new_condo, new_house;
END $$;

-- Verify
DO $$
DECLARE n_pv INT; n_rules INT; n_items INT;
BEGIN
  SELECT COUNT(*) INTO n_pv FROM warranty_policy_versions pv
    JOIN asset_scopes sc ON sc.id=pv.asset_scope_id WHERE sc.name_en='COMMON_AREA';
  SELECT COUNT(*) INTO n_rules FROM warranty_policy_rules r
    JOIN warranty_policy_versions pv ON pv.id=r.policy_version_id
    JOIN asset_scopes sc ON sc.id=pv.asset_scope_id WHERE sc.name_en='COMMON_AREA';
  SELECT COUNT(*) INTO n_items FROM repair_items ri
    JOIN asset_scopes sc ON sc.id=ri.asset_scope_id
    WHERE sc.name_en='COMMON_AREA' AND ri.policy_version_id IS NOT NULL;
  RAISE NOTICE 'COMMON PVs=%, rules=%, items=%', n_pv, n_rules, n_items;
  IF n_pv <> 2 THEN RAISE EXCEPTION 'expected 2 common PVs'; END IF;
END $$;

COMMIT;
