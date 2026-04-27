-- ============================================================
-- WARRANTY DATABASE — 025_fix_warranty_type_in_rules.sql
--
-- แก้ไข warranty_policy_rules ที่ใช้ warranty_type ผิด:
--   - สถาปัตยกรรม (ARCHITECTURE_DECO, in_unit=FALSE) → สถาปัตย์ (ARCHITECTURE, in_unit=TRUE)
-- เพราะ unit coverage ใช้ ARCHITECTURE แต่ rule ใช้ ARCHITECTURE_DECO
-- ทำให้ join ใน RPC ไม่ตรงกัน → return 0 rows
-- ============================================================

BEGIN;

-- อัปเดต rules ที่ใช้ ARCHITECTURE_DECO → ARCHITECTURE
-- (เฉพาะ rule ที่ asset_scope = unit ซึ่งผูกกับ subcategory ของยูนิต)
UPDATE warranty_policy_rules
SET warranty_type_id = (
    SELECT id FROM warranty_types WHERE code = 'ARCHITECTURE' LIMIT 1
)
WHERE warranty_type_id = (
    SELECT id FROM warranty_types WHERE code = 'ARCHITECTURE_DECO' LIMIT 1
)
  AND asset_scope_id = (
    SELECT id FROM asset_scopes WHERE name_en = 'unit' LIMIT 1
  );

-- ยืนยันผลลัพธ์ (แสดงจำนวน rows ที่เปลี่ยน)
-- SELECT count(*) FROM warranty_policy_rules
-- WHERE warranty_type_id = (SELECT id FROM warranty_types WHERE code = 'ARCHITECTURE');

COMMIT;
