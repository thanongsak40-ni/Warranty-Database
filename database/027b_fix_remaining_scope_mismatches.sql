-- ============================================================
-- Migration 027b: Fix remaining scope mismatches in rules
--   UNIT subcategories ที่ยังใช้ COMMON_AREA-only warranty_types
-- ============================================================

-- UNIT sc ที่ใช้ EQUIPMENT_FIXTURE (in_common_area only)
-- → เปลี่ยนเป็น FIXTURE (in_unit only)
-- ระบบไฟฟ้า → FIXTURE
UPDATE warranty_policy_rules
SET warranty_type_id = '2f82a996-1ae3-49b0-81fe-4f42c2d81855', -- FIXTURE
    updated_at = NOW()
WHERE subcategory_id = '6be6317d-80d0-46c2-b248-109613840a04'  -- ระบบไฟฟ้า
  AND warranty_type_id = '941a1e62-2fbf-45ca-b280-c135b32adc51' -- EQUIPMENT_FIXTURE
  AND is_active = TRUE;

-- UNIT sc ที่ใช้ COMMON_EQUIPMENT (in_common_area only)
-- → เปลี่ยนเป็น FIXTURE_ESSENTIAL (in_unit only)
-- สวิทช์ปิด – เปิด, ดวงโคม, เต้ารับ
UPDATE warranty_policy_rules
SET warranty_type_id = 'cf84468f-634f-44cf-af4e-f7bc092fbd28', -- FIXTURE_ESSENTIAL
    updated_at = NOW()
WHERE subcategory_id IN (
    'b692bee1-007c-448e-8d2d-2ce4dc4de852',  -- สวิทช์ปิด – เปิด
    '8a0a78cb-3ddf-466f-b659-6adea059cae9',  -- ดวงโคม
    '20d8c26c-7586-40e1-93ea-876f8c6ab858'   -- เต้ารับ
)
  AND warranty_type_id = '728a7b67-b486-4615-a04e-aeb225e046e6' -- COMMON_EQUIPMENT
  AND is_active = TRUE;

-- VERIFY
DO $$
DECLARE v INT;
BEGIN
  SELECT COUNT(*) INTO v
  FROM warranty_policy_rules r
  JOIN subcategories sc ON r.subcategory_id = sc.id
  JOIN main_categories mc ON sc.main_category_id = mc.id
  JOIN asset_scopes asi ON mc.asset_scope_id = asi.id
  JOIN warranty_types wt ON r.warranty_type_id = wt.id
  WHERE r.is_active = TRUE
    AND (
      (asi.name_en = 'UNIT' AND wt.in_unit = FALSE)
      OR (asi.name_en = 'COMMON_AREA' AND wt.in_common_area = FALSE)
    );
  IF v = 0 THEN
    RAISE NOTICE '✅ Zero scope mismatches remaining';
  ELSE
    RAISE WARNING '⚠️  % mismatches remain', v;
  END IF;
END $$;
