-- ============================================================
-- Migration 027: Fix duplicate subcategories in UNIT scope
--                + Verify scope-to-warranty-type consistency
-- ============================================================

-- ============================================================
-- STEP 1: Deactivate duplicate UNIT subcategories
--         (keep the more complete one, deactivate the lesser)
-- ============================================================

-- ชักโครก: keep 5614b38b (สุขภัณฑ์ 10 symptoms, 7 rules)
--           deactivate 491b7f2c (ระบบประปา 2 symptoms, 2 rules)
UPDATE subcategories
SET is_active = FALSE,
    updated_at = NOW()
WHERE id = '491b7f2c-711c-4816-9114-bbb92d751483';

UPDATE issue_symptoms
SET is_active = FALSE,
    updated_at = NOW()
WHERE subcategory_id = '491b7f2c-711c-4816-9114-bbb92d751483';

UPDATE warranty_policy_rules
SET is_active = FALSE,
    updated_at = NOW()
WHERE subcategory_id = '491b7f2c-711c-4816-9114-bbb92d751483';

-- สายชำระ: keep 24c21fb7 (สุขภัณฑ์ 6 symptoms, 5 rules)
--           deactivate 35741b63 (ระบบประปา 6 symptoms, 2 rules)
UPDATE subcategories
SET is_active = FALSE,
    updated_at = NOW()
WHERE id = '35741b63-a215-4953-a677-0d797e99348f';

UPDATE issue_symptoms
SET is_active = FALSE,
    updated_at = NOW()
WHERE subcategory_id = '35741b63-a215-4953-a677-0d797e99348f';

UPDATE warranty_policy_rules
SET is_active = FALSE,
    updated_at = NOW()
WHERE subcategory_id = '35741b63-a215-4953-a677-0d797e99348f';

-- อ่างล้างหน้า: keep 6ab26652 (สุขภัณฑ์ 5 symptoms, 5 rules)
--               deactivate c07c15ee (ระบบประปา 3 symptoms, 2 rules)
UPDATE subcategories
SET is_active = FALSE,
    updated_at = NOW()
WHERE id = 'c07c15ee-bcff-4555-8f38-06b982d112a6';

UPDATE issue_symptoms
SET is_active = FALSE,
    updated_at = NOW()
WHERE subcategory_id = 'c07c15ee-bcff-4555-8f38-06b982d112a6';

UPDATE warranty_policy_rules
SET is_active = FALSE,
    updated_at = NOW()
WHERE subcategory_id = 'c07c15ee-bcff-4555-8f38-06b982d112a6';

-- ราวระเบียง แผงประดับ: keep 4349852a (3 symptoms, 5 rules)
--                       deactivate 416db285 (1 symptom, 2 rules)
UPDATE subcategories
SET is_active = FALSE,
    updated_at = NOW()
WHERE id = '416db285-b9c2-4b3d-b539-fb6ece54079f';

UPDATE issue_symptoms
SET is_active = FALSE,
    updated_at = NOW()
WHERE subcategory_id = '416db285-b9c2-4b3d-b539-fb6ece54079f';

UPDATE warranty_policy_rules
SET is_active = FALSE,
    updated_at = NOW()
WHERE subcategory_id = '416db285-b9c2-4b3d-b539-fb6ece54079f';

-- ============================================================
-- STEP 2: Fix scope mismatch — UNIT subcategories ที่มี rule
--         ใช้ COMMON_AREA-only warranty_type (ARCHITECTURE_DECO)
-- ============================================================
-- ARCHITECTURE_DECO id = '3cfde1e5-66f0-487b-a10e-1b81e1927ecf' (in_common_area only)
-- ARCHITECTURE      id = 'fddf569d-e99e-4648-9b15-7168c8886826' (in_unit only)

-- หา rules ที่ UNIT subcategory แต่ใช้ ARCHITECTURE_DECO และแก้เป็น ARCHITECTURE
UPDATE warranty_policy_rules AS r
SET warranty_type_id = 'fddf569d-e99e-4648-9b15-7168c8886826', -- ARCHITECTURE
    updated_at = NOW()
FROM subcategories sc
JOIN main_categories mc ON sc.main_category_id = mc.id
JOIN asset_scopes asi ON mc.asset_scope_id = asi.id
WHERE r.subcategory_id = sc.id
  AND r.warranty_type_id = '3cfde1e5-66f0-487b-a10e-1b81e1927ecf' -- ARCHITECTURE_DECO
  AND asi.name_en = 'UNIT'
  AND r.is_active = TRUE;

-- ============================================================
-- STEP 3: Fix scope mismatch — COMMON_AREA subcategories ที่มี rule
--         ใช้ UNIT-only warranty_type เช่น ARCHITECTURE
-- ============================================================
-- หา rules ที่ COMMON_AREA subcategory แต่ใช้ ARCHITECTURE (in_unit only)
-- และแก้เป็น ARCHITECTURE_DECO
UPDATE warranty_policy_rules AS r
SET warranty_type_id = '3cfde1e5-66f0-487b-a10e-1b81e1927ecf', -- ARCHITECTURE_DECO
    updated_at = NOW()
FROM subcategories sc
JOIN main_categories mc ON sc.main_category_id = mc.id
JOIN asset_scopes asi ON mc.asset_scope_id = asi.id
WHERE r.subcategory_id = sc.id
  AND r.warranty_type_id = 'fddf569d-e99e-4648-9b15-7168c8886826' -- ARCHITECTURE
  AND asi.name_en = 'COMMON_AREA'
  AND r.is_active = TRUE;

-- ============================================================
-- STEP 4: Add asset_scope column to main_categories for clarity
--         (ensure display_name documents which scope each item is)
-- ============================================================

-- ============================================================
-- VERIFY
-- ============================================================
DO $$
DECLARE
  v_unit_dup   INT;
  v_scope_mismatch INT;
BEGIN
  -- Check no active UNIT duplicates remain
  SELECT COUNT(*) INTO v_unit_dup
  FROM (
    SELECT sc.name_th, COUNT(*) as cnt
    FROM subcategories sc
    JOIN main_categories mc ON sc.main_category_id = mc.id
    JOIN asset_scopes asi ON mc.asset_scope_id = asi.id
    WHERE asi.name_en = 'UNIT'
      AND sc.is_active = TRUE
    GROUP BY sc.name_th
    HAVING COUNT(*) > 1
  ) t;

  IF v_unit_dup = 0 THEN
    RAISE NOTICE '✅ STEP 1: No duplicate active subcategory names in UNIT scope';
  ELSE
    RAISE WARNING '⚠️  STEP 1: Still % duplicate names in UNIT scope', v_unit_dup;
  END IF;

  -- Check no scope mismatch in rules
  SELECT COUNT(*) INTO v_scope_mismatch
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

  IF v_scope_mismatch = 0 THEN
    RAISE NOTICE '✅ STEP 2-3: No scope mismatches in warranty_policy_rules';
  ELSE
    RAISE WARNING '⚠️  STEP 2-3: % scope mismatches remain in rules', v_scope_mismatch;
  END IF;
END $$;
