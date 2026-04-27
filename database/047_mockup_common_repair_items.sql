-- ═══════════════════════════════════════════════════════════════════════════
-- 047: Mockup repair_items ของ COMMON_AREA ผูก PV (COMMON_V1) × warranty_type
--      ทุกรายการต้องมี wt + pv
-- ═══════════════════════════════════════════════════════════════════════════

BEGIN;

DO $$
DECLARE
  common_scope UUID := (SELECT id FROM asset_scopes WHERE name_en='COMMON_AREA');
  pv_id        UUID := (SELECT id FROM warranty_policy_versions WHERE version_code='COMMON_V1');
  wt_struct    UUID := (SELECT id FROM warranty_types WHERE code='STRUCTURE');
  wt_archdec   UUID := (SELECT id FROM warranty_types WHERE code='ARCHITECTURE_DECO');
  wt_equip     UUID := (SELECT id FROM warranty_types WHERE code='EQUIPMENT_FIXTURE');
  wt_commeq    UUID := (SELECT id FROM warranty_types WHERE code='COMMON_EQUIPMENT');
BEGIN
  -- ล้างของเดิมใน COMMON_AREA ที่ผูกกับ PV (เก็บ master ไว้)
  DELETE FROM repair_items
  WHERE asset_scope_id = common_scope
    AND policy_version_id IS NOT NULL;

  -- STRUCTURE (โครงสร้าง)
  INSERT INTO repair_items (name_th, asset_scope_id, policy_version_id, warranty_type_id, is_active) VALUES
    ('หลังคา',                   common_scope, pv_id, wt_struct, TRUE),
    ('ดาดฟ้า',                   common_scope, pv_id, wt_struct, TRUE),
    ('โครงสร้างอาคารส่วนกลาง', common_scope, pv_id, wt_struct, TRUE),
    ('บันไดหนีไฟ',              common_scope, pv_id, wt_struct, TRUE),
    ('รั้วโครงการ',              common_scope, pv_id, wt_struct, TRUE);

  -- ARCHITECTURE_DECO (สถาปัตยกรรม/ตกแต่ง)
  INSERT INTO repair_items (name_th, asset_scope_id, policy_version_id, warranty_type_id, is_active) VALUES
    ('โถง Lobby',                common_scope, pv_id, wt_archdec, TRUE),
    ('ทางเดินส่วนกลาง',         common_scope, pv_id, wt_archdec, TRUE),
    ('รางน้ำฝน',                 common_scope, pv_id, wt_archdec, TRUE),
    ('ท่อระบายน้ำ',              common_scope, pv_id, wt_archdec, TRUE),
    ('ที่จอดรถ',                 common_scope, pv_id, wt_archdec, TRUE),
    ('สวน/ต้นไม้',               common_scope, pv_id, wt_archdec, TRUE);

  -- EQUIPMENT_FIXTURE (อุปกรณ์และส่วนควบ)
  INSERT INTO repair_items (name_th, asset_scope_id, policy_version_id, warranty_type_id, is_active) VALUES
    ('ลิฟต์',                    common_scope, pv_id, wt_equip, TRUE),
    ('ปั๊มน้ำ',                  common_scope, pv_id, wt_equip, TRUE),
    ('ถังเก็บน้ำ',               common_scope, pv_id, wt_equip, TRUE),
    ('ระบบดับเพลิง',             common_scope, pv_id, wt_equip, TRUE),
    ('สปริงเกลอร์',              common_scope, pv_id, wt_equip, TRUE),
    ('เครื่องกำเนิดไฟฟ้า',       common_scope, pv_id, wt_equip, TRUE),
    ('หม้อแปลงไฟฟ้า',            common_scope, pv_id, wt_equip, TRUE);

  -- COMMON_EQUIPMENT (อุปกรณ์ในทรัพย์ส่วนกลาง)
  INSERT INTO repair_items (name_th, asset_scope_id, policy_version_id, warranty_type_id, is_active) VALUES
    ('ไฟส่องสว่างส่วนกลาง',      common_scope, pv_id, wt_commeq, TRUE),
    ('ไฟฉุกเฉิน',                 common_scope, pv_id, wt_commeq, TRUE),
    ('ระบบคีย์การ์ด',            common_scope, pv_id, wt_commeq, TRUE),
    ('กล้อง CCTV',                common_scope, pv_id, wt_commeq, TRUE),
    ('ไม้กั้นทางเข้า-ออก',      common_scope, pv_id, wt_commeq, TRUE),
    ('ประตูอัตโนมัติ',           common_scope, pv_id, wt_commeq, TRUE),
    ('อินเตอร์คอมหน้าตึก',       common_scope, pv_id, wt_commeq, TRUE),
    ('สระว่ายน้ำ',               common_scope, pv_id, wt_commeq, TRUE),
    ('ระบบกรองสระ',              common_scope, pv_id, wt_commeq, TRUE),
    ('อุปกรณ์ฟิตเนส',            common_scope, pv_id, wt_commeq, TRUE),
    ('ระบบรดน้ำอัตโนมัติ',       common_scope, pv_id, wt_commeq, TRUE),
    ('เครื่องปรับอากาศส่วนกลาง', common_scope, pv_id, wt_commeq, TRUE),
    ('ระบบระบายอากาศ',           common_scope, pv_id, wt_commeq, TRUE);

  RAISE NOTICE 'Common repair_items linked: %',
    (SELECT COUNT(*) FROM repair_items WHERE asset_scope_id=common_scope AND policy_version_id=pv_id);
END $$;

COMMIT;
