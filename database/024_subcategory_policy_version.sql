-- ============================================================
-- 024_subcategory_policy_version.sql
-- เพิ่ม policy_version_id ใน subcategories
-- เพื่อให้ subcategory ผูกกับ version ก่อน แล้วค่อยผูก warranty_type
-- ============================================================

ALTER TABLE subcategories
  ADD COLUMN IF NOT EXISTS policy_version_id UUID REFERENCES warranty_policy_versions(id);

COMMENT ON COLUMN subcategories.policy_version_id IS
  'Policy version ที่ subcategory นี้ใช้ — ต้องเลือก version ก่อน '
  'แล้วค่อยผูก warranty_type_id เพื่อกำหนดระยะเวลาประกัน';
