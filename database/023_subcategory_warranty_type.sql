-- ============================================================
-- 023_subcategory_warranty_type.sql
-- เชื่อม subcategories → warranty_types
-- หมวดหมู่ย่อยแจ้งซ่อมแต่ละรายการ อ้างอิงกับประกันประเภทไหน
-- ============================================================

ALTER TABLE subcategories
  ADD COLUMN IF NOT EXISTS warranty_type_id UUID REFERENCES warranty_types(id);

COMMENT ON COLUMN subcategories.warranty_type_id IS
  'ประเภทประกัน (warranty_types) ที่ครอบคลุมหมวดหมู่ย่อยนี้ '
  '— ช่วยให้ระบบแจ้งซ่อมรู้ว่างานซ่อมอ้างอิงประกันประเภทใด';
