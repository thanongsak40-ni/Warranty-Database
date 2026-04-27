-- ═══════════════════════════════════════════════════════════════════════════
-- Mockup master data: repair_items (policy_version_id IS NULL)
-- ชื่อเป็น item/อุปกรณ์เฉย ๆ ไม่ใช่อาการ
-- ═══════════════════════════════════════════════════════════════════════════

DO $$
DECLARE
  unit_scope_id   UUID;
  common_scope_id UUID;
BEGIN
  SELECT id INTO unit_scope_id   FROM asset_scopes WHERE name_en = 'UNIT';
  SELECT id INTO common_scope_id FROM asset_scopes WHERE name_en = 'COMMON_AREA';

  -- ── ล้าง master เดิม (เฉพาะที่ยังไม่ถูกผูกกับ PV) ─────────────────────
  DELETE FROM repair_items
  WHERE policy_version_id IS NULL
    AND asset_scope_id IN (unit_scope_id, common_scope_id);

  -- ── UNIT (ห้อง/บ้าน) ────────────────────────────────────────────────────
  INSERT INTO repair_items (name_th, asset_scope_id, policy_version_id, warranty_type_id, is_active)
  SELECT name, unit_scope_id, NULL, NULL, TRUE
  FROM (VALUES
    ('ผนัง'),
    ('พื้น'),
    ('ฝ้าเพดาน'),
    ('ประตู'),
    ('หน้าต่าง'),
    ('มุ้งลวด'),
    ('กระจก'),
    ('ก๊อกน้ำ'),
    ('ท่อน้ำทิ้ง'),
    ('ท่อน้ำดี'),
    ('ชักโครก'),
    ('ฝักบัว'),
    ('อ่างล้างหน้า'),
    ('อ่างล้างจาน'),
    ('กระเบื้องห้องน้ำ'),
    ('ปลั๊กไฟ'),
    ('สวิตช์ไฟ'),
    ('ดวงโคม'),
    ('ตู้เบรกเกอร์'),
    ('เครื่องปรับอากาศ'),
    ('เครื่องทำน้ำอุ่น'),
    ('พัดลมระบายอากาศ'),
    ('อินเตอร์คอม'),
    ('เคาน์เตอร์ครัว'),
    ('ตู้บิวท์อิน'),
    ('บานเลื่อนระเบียง'),
    ('ราวกันตก'),
    ('หลังคากันสาด')
  ) AS t(name);

  -- ── COMMON_AREA (ส่วนกลาง) ─────────────────────────────────────────────
  INSERT INTO repair_items (name_th, asset_scope_id, policy_version_id, warranty_type_id, is_active)
  SELECT name, common_scope_id, NULL, NULL, TRUE
  FROM (VALUES
    ('ลิฟต์'),
    ('ปั๊มน้ำ'),
    ('ถังเก็บน้ำ'),
    ('ระบบดับเพลิง'),
    ('สปริงเกลอร์'),
    ('ไฟส่องสว่างส่วนกลาง'),
    ('ไฟฉุกเฉิน'),
    ('ระบบคีย์การ์ด'),
    ('กล้อง CCTV'),
    ('ไม้กั้นทางเข้า-ออก'),
    ('ประตูอัตโนมัติ'),
    ('อินเตอร์คอมหน้าตึก'),
    ('หลังคา'),
    ('ดาดฟ้า'),
    ('รางน้ำฝน'),
    ('ท่อระบายน้ำ'),
    ('สระว่ายน้ำ'),
    ('ระบบกรองสระ'),
    ('อุปกรณ์ฟิตเนส'),
    ('ที่จอดรถ'),
    ('สวน/ต้นไม้'),
    ('ระบบรดน้ำอัตโนมัติ'),
    ('เครื่องปรับอากาศส่วนกลาง'),
    ('ระบบระบายอากาศ'),
    ('เครื่องกำเนิดไฟฟ้า'),
    ('หม้อแปลงไฟฟ้า'),
    ('โถง Lobby'),
    ('ทางเดินส่วนกลาง'),
    ('บันไดหนีไฟ'),
    ('รั้วโครงการ')
  ) AS t(name);

  RAISE NOTICE 'UNIT master items: %',
    (SELECT COUNT(*) FROM repair_items WHERE asset_scope_id = unit_scope_id AND policy_version_id IS NULL);
  RAISE NOTICE 'COMMON_AREA master items: %',
    (SELECT COUNT(*) FROM repair_items WHERE asset_scope_id = common_scope_id AND policy_version_id IS NULL);
END $$;
