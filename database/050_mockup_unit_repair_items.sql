-- ═══════════════════════════════════════════════════════════════════════════
-- 050: Mockup รายการซ่อมของ UNIT PVs — ผูก PV × warranty_type
--      ใช้ชุดรายการเดียวกันทุก PV (SENA/LivNex/RentNex × CONDO/HOUSE)
-- ═══════════════════════════════════════════════════════════════════════════

BEGIN;

-- เคลียร์ของเดิมที่ผูก UNIT PV (กันซ้ำถ้ารันซ้ำ)
DELETE FROM repair_items
WHERE policy_version_id IN (
  SELECT pv.id FROM warranty_policy_versions pv
  JOIN asset_scopes sc ON sc.id=pv.asset_scope_id
  WHERE sc.name_en='UNIT'
);

DO $$
DECLARE
  unit_scp UUID := (SELECT id FROM asset_scopes WHERE name_en='UNIT');
  wt_struct  UUID := (SELECT id FROM warranty_types WHERE code='STRUCTURE');
  wt_arch    UUID := (SELECT id FROM warranty_types WHERE code='ARCHITECTURE');
  wt_fix     UUID := (SELECT id FROM warranty_types WHERE code='FIXTURE');
  wt_fixess  UUID := (SELECT id FROM warranty_types WHERE code='FIXTURE_ESSENTIAL');
  wt_consum  UUID := (SELECT id FROM warranty_types WHERE code='CONSUMABLE');
  wt_free    UUID := (SELECT id FROM warranty_types WHERE code='FREEBIE');
  pv RECORD;
BEGIN
  FOR pv IN
    SELECT v.id FROM warranty_policy_versions v
    JOIN asset_scopes sc ON sc.id=v.asset_scope_id WHERE sc.name_en='UNIT'
  LOOP
    INSERT INTO repair_items (name_th, asset_scope_id, policy_version_id, warranty_type_id, is_active) VALUES
      -- STRUCTURE
      ('ผนัง',             unit_scp, pv.id, wt_struct,  TRUE),
      ('พื้น',             unit_scp, pv.id, wt_struct,  TRUE),
      ('ฝ้าเพดาน',         unit_scp, pv.id, wt_struct,  TRUE),
      ('หลังคากันสาด',     unit_scp, pv.id, wt_struct,  TRUE),
      ('ราวกันตก',         unit_scp, pv.id, wt_struct,  TRUE),
      -- ARCHITECTURE
      ('ประตู',            unit_scp, pv.id, wt_arch,    TRUE),
      ('หน้าต่าง',         unit_scp, pv.id, wt_arch,    TRUE),
      ('มุ้งลวด',          unit_scp, pv.id, wt_arch,    TRUE),
      ('กระจก',            unit_scp, pv.id, wt_arch,    TRUE),
      ('บานเลื่อนระเบียง', unit_scp, pv.id, wt_arch,    TRUE),
      ('กระเบื้องห้องน้ำ', unit_scp, pv.id, wt_arch,    TRUE),
      -- FIXTURE
      ('เคาน์เตอร์ครัว',   unit_scp, pv.id, wt_fix,     TRUE),
      ('ตู้บิวท์อิน',      unit_scp, pv.id, wt_fix,     TRUE),
      ('อ่างล้างหน้า',     unit_scp, pv.id, wt_fix,     TRUE),
      ('อ่างล้างจาน',      unit_scp, pv.id, wt_fix,     TRUE),
      ('ชักโครก',          unit_scp, pv.id, wt_fix,     TRUE),
      ('ฝักบัว',           unit_scp, pv.id, wt_fix,     TRUE),
      ('ก๊อกน้ำ',          unit_scp, pv.id, wt_fix,     TRUE),
      -- FIXTURE_ESSENTIAL
      ('ท่อน้ำดี',         unit_scp, pv.id, wt_fixess,  TRUE),
      ('ท่อน้ำทิ้ง',       unit_scp, pv.id, wt_fixess,  TRUE),
      ('ปลั๊กไฟ',          unit_scp, pv.id, wt_fixess,  TRUE),
      ('สวิตช์ไฟ',         unit_scp, pv.id, wt_fixess,  TRUE),
      ('ตู้เบรกเกอร์',     unit_scp, pv.id, wt_fixess,  TRUE),
      ('ดวงโคม',           unit_scp, pv.id, wt_fixess,  TRUE),
      -- CONSUMABLE
      ('พัดลมระบายอากาศ',  unit_scp, pv.id, wt_consum,  TRUE),
      ('อินเตอร์คอม',      unit_scp, pv.id, wt_consum,  TRUE),
      -- FREEBIE
      ('เครื่องปรับอากาศ', unit_scp, pv.id, wt_free,    TRUE),
      ('เครื่องทำน้ำอุ่น', unit_scp, pv.id, wt_free,    TRUE);
  END LOOP;
END $$;

-- Verify
DO $$
DECLARE n INT;
BEGIN
  SELECT COUNT(*) INTO n FROM repair_items ri
  JOIN warranty_policy_versions pv ON pv.id=ri.policy_version_id
  JOIN asset_scopes sc ON sc.id=pv.asset_scope_id WHERE sc.name_en='UNIT';
  RAISE NOTICE 'UNIT repair_items linked: %', n;
END $$;

COMMIT;
