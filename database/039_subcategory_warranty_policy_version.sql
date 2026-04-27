-- ============================================================
-- 039_subcategory_warranty_policy_version.sql
-- แก้ไข schema ให้ตรงกับ Logic การรับประกัน 6 กลุ่ม
--
-- การเปลี่ยนแปลง:
--   1. projects       → เพิ่ม product_id FK → product(id)
--   2. subcategories  → เพิ่ม policy_version_id FK → warranty_policy_versions(id)
--   3. subcategories  → เพิ่ม warranty_type_id  FK → warranty_types(id)
--   4. main_categories → เพิ่ม UNIQUE constraint (product, property_type, scope, name)
--   5. subcategories  → เพิ่ม UNIQUE constraint (main_category, policy_version, name)
--   6. เพิ่ม indexes ใหม่
--
-- Logic:
--   - แบ่ง 6 กลุ่ม: SENA-บ้าน, SENA-คอนโด, LivNex-บ้าน,
--     LivNex-คอนโด, RentNex-บ้าน, RentNex-คอนโด
--   - ต้องเลือก policy_version ก่อน แล้วค่อยผูก warranty_type
--     กับ subcategory (ไม่สามารถผูก warranty_type โดยไม่มี version)
-- ============================================================

BEGIN;

-- ── 1. projects: เพิ่ม product_id ────────────────────────────

ALTER TABLE projects
    ADD COLUMN product_id UUID REFERENCES product(id);

-- กำหนด product_id จาก project_code prefix ที่มีอยู่แล้ว
-- (ถ้ามีข้อมูล mockup อยู่แล้ว ให้ update ตาม pattern ของ project_code)
-- SENA-*  → product ที่ name_en = 'SENA'
-- LNX-*   → product ที่ name_en = 'LivNex'
-- RNX-*   → product ที่ name_en = 'RentNex'
UPDATE projects p
SET product_id = (
    SELECT id FROM product
    WHERE name_en = CASE
        WHEN p.project_code LIKE 'SENA-%' THEN 'SENA'
        WHEN p.project_code LIKE 'LNX-%'  THEN 'LivNex'
        WHEN p.project_code LIKE 'RNX-%'  THEN 'RentNex'
    END
    LIMIT 1
)
WHERE p.project_code LIKE 'SENA-%'
   OR p.project_code LIKE 'LNX-%'
   OR p.project_code LIKE 'RNX-%';

-- หลัง migrate ข้อมูลแล้วค่อย set NOT NULL
ALTER TABLE projects
    ALTER COLUMN product_id SET NOT NULL;

CREATE INDEX IF NOT EXISTS idx_projects_product ON projects(product_id);


-- ── 2. subcategories: เพิ่ม policy_version_id และ warranty_type_id ──

ALTER TABLE subcategories
    ADD COLUMN policy_version_id UUID REFERENCES warranty_policy_versions(id),
    ADD COLUMN warranty_type_id  UUID REFERENCES warranty_types(id);

-- ถ้า subcategory มีกฎอยู่ใน warranty_policy_rules แล้ว ดึงมา backfill
UPDATE subcategories sc
SET
    policy_version_id = r.policy_version_id,
    warranty_type_id  = r.warranty_type_id
FROM (
    SELECT DISTINCT ON (subcategory_id)
        subcategory_id,
        policy_version_id,
        warranty_type_id
    FROM warranty_policy_rules
    WHERE subcategory_id IS NOT NULL
    ORDER BY subcategory_id, created_at
) r
WHERE sc.id = r.subcategory_id;

-- หลัง migrate ข้อมูลแล้วค่อย set NOT NULL
-- (comment out ถ้ายังมี subcategory ที่ยังไม่มีข้อมูลใน rules)
-- ALTER TABLE subcategories
--     ALTER COLUMN policy_version_id SET NOT NULL,
--     ALTER COLUMN warranty_type_id  SET NOT NULL;

CREATE INDEX IF NOT EXISTS idx_sub_policy_version ON subcategories(policy_version_id);
CREATE INDEX IF NOT EXISTS idx_sub_warranty_type  ON subcategories(warranty_type_id);


-- ── 3. main_categories: เพิ่ม UNIQUE constraint ──────────────

ALTER TABLE main_categories
    DROP CONSTRAINT IF EXISTS main_categories_product_id_property_type_id_asset_scope_id_na_key;

ALTER TABLE main_categories
    ADD CONSTRAINT uq_main_cat_product_proptype_scope_name
    UNIQUE (product_id, property_type_id, asset_scope_id, name_th);


-- ── 4. subcategories: เพิ่ม UNIQUE constraint ─────────────────

ALTER TABLE subcategories
    ADD CONSTRAINT uq_subcat_main_cat_policy_version_name
    UNIQUE (main_category_id, policy_version_id, name_th);


-- ── 5. indexes เพิ่มเติม ──────────────────────────────────────

CREATE INDEX IF NOT EXISTS idx_main_cat_product_proptype
    ON main_categories(product_id, property_type_id, asset_scope_id);

COMMIT;
