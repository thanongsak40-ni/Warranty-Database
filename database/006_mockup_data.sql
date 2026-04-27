-- ============================================================
--  006_mockup_data.sql
--  ข้อมูล Mockup สำหรับทดสอบ / ดูภาพรวมระบบ
--  ⚠️  ข้อมูลทั้งหมดในไฟล์นี้เป็นข้อมูลจำลอง
--     ทุก record มี notes = '[MOCKUP]' เพื่อง่ายต่อการลบ
-- ============================================================

BEGIN;

-- ─────────────────────────────────────────────────────────────
--  1. PROJECTS  (6 โครงการ — 2 ต่อแบรนด์: 1 บ้าน + 1 คอนโด)
-- ─────────────────────────────────────────────────────────────

INSERT INTO projects (property_type_id, project_code, name_th, name_en,
                      building_registration_date, address)
VALUES
  -- SENA บ้าน
  ((SELECT id FROM property_types WHERE name_en = 'House'),
   'SENA-PV', 'เสนา พาร์ค วิลล์ บางนา', 'SENA Park Ville Bangna [MOCKUP]',
   NULL,
   'ถ.บางนา-ตราด กม.26 ต.บางโฉลง อ.บางพลี สมุทรปราการ'),

  -- SENA คอนโด (มี building_registration_date สำหรับทดสอบ condition_group)
  ((SELECT id FROM property_types WHERE name_en = 'Condominium'),
   'SENA-KB', 'เสนา คิทท์ บางนา', 'SENA KITH Bangna [MOCKUP]',
   '2023-06-15',
   'ซ.บางนา-ตราด 25 แขวงบางนา เขตบางนา กรุงเทพฯ'),

  -- LivNex บ้าน
  ((SELECT id FROM property_types WHERE name_en = 'House'),
   'LNX-TR', 'ลิฟเน็กซ์ ทาวน์ รังสิต', 'LivNex Town Rangsit [MOCKUP]',
   NULL,
   'ถ.รังสิต-นครนายก คลอง 3 ปทุมธานี'),

  -- LivNex คอนโด
  ((SELECT id FROM property_types WHERE name_en = 'Condominium'),
   'LNX-PP', 'ลิฟเน็กซ์ เพลส ปิ่นเกล้า', 'LivNex Place Pinklao [MOCKUP]',
   '2024-01-20',
   'ถ.บรมราชชนนี แขวงอรุณอมรินทร์ เขตบางกอกน้อย กรุงเทพฯ'),

  -- RentNex บ้าน (สำหรับเช่า)
  ((SELECT id FROM property_types WHERE name_en = 'House'),
   'RNX-HL', 'เรนท์เน็กซ์ โฮม ลาดพร้าว', 'RentNex Home Ladprao [MOCKUP]',
   NULL,
   'ซ.ลาดพร้าว 71 แขวงลาดพร้าว เขตลาดพร้าว กรุงเทพฯ'),

  -- RentNex คอนโด (สำหรับเช่า)
  ((SELECT id FROM property_types WHERE name_en = 'Condominium'),
   'RNX-SR', 'เรนท์เน็กซ์ สวีท รัชดา', 'RentNex Suite Ratchada [MOCKUP]',
   '2024-03-10',
   'ถ.รัชดาภิเษก แขวงดินแดง เขตดินแดง กรุงเทพฯ');


-- ─────────────────────────────────────────────────────────────
--  2. UNITS  (12 ยูนิต — 2 ต่อโครงการ, หลากหลายสถานการณ์)
-- ─────────────────────────────────────────────────────────────

-- ▸ จะใช้ currval ไม่ได้ เพราะ API ส่งทีเดียว → อ้าง project ด้วย subquery

-- === SENA บ้าน (project SENA-PV) ===
-- Unit 1: โอนเมื่อ 6 เดือนก่อน → ประกันยังเหลือเยอะ
INSERT INTO units (project_id, unit_number, sale_type, policy_version_id,
                   transfer_date, owner_name, owner_contact, notes)
VALUES
  ((SELECT id FROM projects WHERE project_code='SENA-PV'), '59/101', 'sena', (SELECT id FROM warranty_policy_versions WHERE version_code='V3.2'),
   '2024-09-15', 'สมชาย ใจดี', '081-234-5678', '[MOCKUP]'),
-- Unit 2: โอนเมื่อ 3 ปีก่อน → บางประกันใกล้หมด
  ((SELECT id FROM projects WHERE project_code='SENA-PV'), '59/202', 'sena', (SELECT id FROM warranty_policy_versions WHERE version_code='V3.2'),
   '2022-03-01', 'วิไล สุขใจ', '089-876-5432', '[MOCKUP]');

-- === SENA คอนโด (project SENA-KB) ===
-- Unit 3: โอนภายใน 1 ปีหลังจดทะเบียนอาคาร (within_1yr) → transfer 2023-12-01, reg 2023-06-15
INSERT INTO units (project_id, unit_number, sale_type, policy_version_id,
                   transfer_date, owner_name, owner_contact, notes)
VALUES
  ((SELECT id FROM projects WHERE project_code='SENA-KB'), 'A-1201', 'sena', (SELECT id FROM warranty_policy_versions WHERE version_code='V3.2'),
   '2023-12-01', 'ณัฐพล ศรีสุข', '062-111-2233', '[MOCKUP]'),
-- Unit 4: โอนหลัง 1 ปีจากจดทะเบียนอาคาร (after_1yr) → transfer 2025-01-10, reg 2023-06-15
  ((SELECT id FROM projects WHERE project_code='SENA-KB'), 'B-0803', 'sena', (SELECT id FROM warranty_policy_versions WHERE version_code='V3.2'),
   '2025-01-10', 'ปิยะ วงศ์สุวรรณ', '095-444-5566', '[MOCKUP]');

-- === LivNex บ้าน (project LNX-TR) ===
-- Unit 5: เข้าอยู่ล่าสุด
INSERT INTO units (project_id, unit_number, sale_type, policy_version_id,
                   move_in_date, owner_name, owner_contact, notes)
VALUES
  ((SELECT id FROM projects WHERE project_code='LNX-TR'), '88/15', 'livnex', (SELECT id FROM warranty_policy_versions WHERE version_code='V3.2'),
   '2025-02-01', 'กานต์ ทองคำ', '091-222-3344', '[MOCKUP]'),
-- Unit 6: เข้าอยู่เมื่อ 2 ปีก่อน
  ((SELECT id FROM projects WHERE project_code='LNX-TR'), '88/42', 'livnex', (SELECT id FROM warranty_policy_versions WHERE version_code='V3.2'),
   '2023-03-20', 'อรุณ เจริญผล', '086-333-4455', '[MOCKUP]');

-- === LivNex คอนโด (project LNX-PP) ===
INSERT INTO units (project_id, unit_number, sale_type, policy_version_id,
                   move_in_date, owner_name, owner_contact, notes)
VALUES
  ((SELECT id FROM projects WHERE project_code='LNX-PP'), 'C-1505', 'livnex', (SELECT id FROM warranty_policy_versions WHERE version_code='V3.2'),
   '2024-07-01', 'พิมพ์ใจ รัตนะ', '082-555-6677', '[MOCKUP]'),
  ((SELECT id FROM projects WHERE project_code='LNX-PP'), 'D-0301', 'livnex', (SELECT id FROM warranty_policy_versions WHERE version_code='V3.2'),
   '2024-12-15', 'ธนา ภูมิพัฒน์', '093-777-8899', '[MOCKUP]');

-- === RentNex บ้าน (project RNX-HL) — สำหรับเช่า ===
INSERT INTO units (project_id, unit_number, sale_type, policy_version_id,
                   move_in_date, lease_start_date, lease_end_date,
                   owner_name, owner_contact, notes)
VALUES
  ((SELECT id FROM projects WHERE project_code='RNX-HL'), '12/5', 'rentnex', (SELECT id FROM warranty_policy_versions WHERE version_code='V3.2'),
   '2024-05-01', '2024-05-01', '2026-04-30',
   'บริษัท เรนท์เน็กซ์ จำกัด', '02-123-4567', '[MOCKUP]'),
  ((SELECT id FROM projects WHERE project_code='RNX-HL'), '12/9', 'rentnex', (SELECT id FROM warranty_policy_versions WHERE version_code='V3.2'),
   '2023-09-01', '2023-09-01', '2025-08-31',
   'บริษัท เรนท์เน็กซ์ จำกัด', '02-123-4567', '[MOCKUP]');

-- === RentNex คอนโด (project RNX-SR) — สำหรับเช่า ===
INSERT INTO units (project_id, unit_number, sale_type, policy_version_id,
                   move_in_date, lease_start_date, lease_end_date,
                   owner_name, owner_contact, notes)
VALUES
  ((SELECT id FROM projects WHERE project_code='RNX-SR'), 'E-2210', 'rentnex', (SELECT id FROM warranty_policy_versions WHERE version_code='V3.2'),
   '2024-08-01', '2024-08-01', '2026-07-31',
   'บริษัท เรนท์เน็กซ์ จำกัด', '02-123-4567', '[MOCKUP]'),
  ((SELECT id FROM projects WHERE project_code='RNX-SR'), 'F-0415', 'rentnex', (SELECT id FROM warranty_policy_versions WHERE version_code='V3.2'),
   '2025-02-15', '2025-02-15', '2027-01-31',
   'บริษัท เรนท์เน็กซ์ จำกัด', '02-123-4567', '[MOCKUP]');


-- ─────────────────────────────────────────────────────────────
--  3. UNIT_WARRANTY_COVERAGES  (คำนวณอัตโนมัติจาก fn)
--     เรียก fn_generate_unit_coverages() สำหรับทุกยูนิต
-- ─────────────────────────────────────────────────────────────

DO $$
DECLARE
    v_uid UUID;
BEGIN
    FOR v_uid IN
        SELECT id FROM units WHERE notes = '[MOCKUP]' ORDER BY id
    LOOP
        PERFORM fn_generate_unit_coverages(v_uid);
        RAISE NOTICE 'Generated coverages for unit_id=%', v_uid;
    END LOOP;
END;
$$;


-- ─────────────────────────────────────────────────────────────
--  4. WARRANTY_EXTENSIONS  (4 ตัวอย่างหลากหลายสถานะ)
-- ─────────────────────────────────────────────────────────────

-- Extension (approved): ยูนิต 59/202 ขยายประกันโครงสร้างเพิ่ม 1 ปี
INSERT INTO warranty_extensions
    (unit_id, warranty_type_id, extension_type,
     original_expiry_date, new_expiry_date,
     reason, status, approved_by, approved_at, notes)
VALUES
  ( (SELECT id FROM units WHERE unit_number='59/202'),
    (SELECT id FROM warranty_types WHERE code = 'STRUCTURE'),
    'extension',
    '2027-03-01',  -- เดิมหมด 5 ปีจากโอน
    '2028-03-01',  -- ขยายเพิ่ม 1 ปี
    'ลูกบ้านร้องเรียนปัญหาโครงสร้างซ้ำ ขยายเวลาให้ตามมติที่ประชุม',
    'approved',
    'ผจก.ฝ่ายหลังการขาย',
    '2025-01-15 10:30:00+07',
    '[MOCKUP]'
  );

-- Goodwill (approved): ยูนิต 88/42 ประกันสถาปัตย์หมดแล้ว อนุมัติซ่อมครั้งเดียว
INSERT INTO warranty_extensions
    (unit_id, warranty_type_id, extension_type,
     original_expiry_date, new_expiry_date,
     reason, status, approved_by, approved_at, notes)
VALUES
  ( (SELECT id FROM units WHERE unit_number='88/42'),
    (SELECT id FROM warranty_types WHERE code = 'ARCHITECTURE'),
    'goodwill',
    '2024-03-20',  -- หมดประกันแล้ว
    NULL,           -- goodwill ไม่มี new_expiry_date
    'กระเบื้องผนังห้องน้ำหลุดร่อน เกินประกัน 3 เดือน อนุมัติซ่อมเป็นกรณีพิเศษ',
    'approved',
    'VP After-Sales',
    '2024-07-01 14:00:00+07',
    '[MOCKUP]'
  );

-- Extension (pending): ยูนิต A-1201 ขอขยายประกันส่วนควบ — รออนุมัติ
INSERT INTO warranty_extensions
    (unit_id, warranty_type_id, extension_type,
     original_expiry_date, new_expiry_date,
     reason, status, notes)
VALUES
  ( (SELECT id FROM units WHERE unit_number='A-1201'),
    (SELECT id FROM warranty_types WHERE code = 'FIXTURE'),
    'extension',
    '2024-12-01',
    '2025-06-01',
    'สุขภัณฑ์มีปัญหาซ้ำ 2 ครั้ง ขอขยายเวลาเพิ่ม 6 เดือน',
    'pending',
    '[MOCKUP]'
  );

-- Goodwill (rejected): ยูนิต 12/9 ขอซ่อมของแถม — ถูกปฏิเสธ
INSERT INTO warranty_extensions
    (unit_id, warranty_type_id, extension_type,
     original_expiry_date, new_expiry_date,
     reason, status, approved_by, approved_at, notes)
VALUES
  ( (SELECT id FROM units WHERE unit_number='12/9'),
    (SELECT id FROM warranty_types WHERE code = 'FREEBIE'),
    'goodwill',
    '2023-11-15',
    NULL,
    'ของแถม (ไมโครเวฟ) เสีย — เกินประกัน 1 ปีขึ้นไป',
    'rejected',
    'ผจก.ฝ่ายหลังการขาย',
    '2025-02-01 09:00:00+07',
    '[MOCKUP]'
  );


-- ─────────────────────────────────────────────────────────────
--  5. อัปเดต extended_expiry_date ใน unit_warranty_coverages
--     สำหรับ extension ที่ approved
-- ─────────────────────────────────────────────────────────────

UPDATE unit_warranty_coverages
SET    extended_expiry_date = '2028-03-01'
WHERE  unit_id = (SELECT id FROM units WHERE unit_number = '59/202')
  AND  warranty_type_id = (SELECT id FROM warranty_types WHERE code = 'STRUCTURE');


-- ─────────────────────────────────────────────────────────────
--  NOTE: audit_log จะถูกเติมอัตโนมัติผ่าน trigger fn_set_updated_at
--        ทุก INSERT/UPDATE ด้านบนจะสร้าง audit record ให้เอง
-- ─────────────────────────────────────────────────────────────

COMMIT;


-- ============================================================
--  006b_mockup_audit_log.sql  (ต่อจาก 006)
--  ข้อมูล Mockup สำหรับ audit_log — ครอบคลุม INSERT / UPDATE / DELETE
--  แต่ละ record จำลองเหตุการณ์จริงที่เกิดขึ้นในระบบ
-- ============================================================

BEGIN;

-- ─────────────────────────────────────────────────────────────
--  audit_log
--  ครอบคลุม 5 ตาราง: units, projects, unit_warranty_coverages,
--                    warranty_extensions, warranty_policy_versions
-- ─────────────────────────────────────────────────────────────

INSERT INTO audit_log (table_name, record_id, action, old_data, new_data, changed_by, changed_at)

-- ── units: INSERT ─────────────────────────────────────────
SELECT
    'units', id, 'INSERT',
    NULL,
    jsonb_build_object(
        'unit_number',  unit_number,
        'sale_type',    sale_type::TEXT,
        'owner_name',   owner_name,
        'owner_contact',owner_contact,
        'transfer_date',transfer_date,
        'move_in_date', move_in_date,
        'is_active',    is_active
    ),
    'system_import',
    created_at
FROM units
WHERE notes = '[MOCKUP]'

UNION ALL

-- ── units: UPDATE owner_contact (ยูนิต 59/101 เปลี่ยนเบอร์ติดต่อ) ───
SELECT
    'units',
    (SELECT id FROM units WHERE unit_number = '59/101'),
    'UPDATE',
    jsonb_build_object('owner_contact', '081-234-5678'),
    jsonb_build_object('owner_contact', '081-234-9999'),
    'staff_afterSales',
    NOW() - INTERVAL '45 days'

UNION ALL

-- ── units: UPDATE owner_name (ยูนิต 59/202 โอนเจ้าของใหม่) ──────────
SELECT
    'units',
    (SELECT id FROM units WHERE unit_number = '59/202'),
    'UPDATE',
    jsonb_build_object('owner_name', 'วิไล สุขใจ', 'owner_contact', '089-876-5432'),
    jsonb_build_object('owner_name', 'ประพันธ์ มั่งคั่ง', 'owner_contact', '087-000-1122'),
    'officer_transfer',
    NOW() - INTERVAL '20 days'

UNION ALL

-- ── projects: UPDATE (เพิ่ม building_registration_date สำหรับโครงการ LNX-PP) ──
SELECT
    'projects',
    (SELECT id FROM projects WHERE project_code = 'LNX-PP'),
    'UPDATE',
    jsonb_build_object('building_registration_date', NULL),
    jsonb_build_object('building_registration_date', '2024-01-20'),
    'admin_legal',
    NOW() - INTERVAL '60 days'

UNION ALL

-- ── projects: UPDATE (แก้ address โครงการ RNX-SR) ────────────────────
SELECT
    'projects',
    (SELECT id FROM projects WHERE project_code = 'RNX-SR'),
    'UPDATE',
    jsonb_build_object('address', 'ถ.รัชดาภิเษก กรุงเทพฯ'),
    jsonb_build_object('address', 'ถ.รัชดาภิเษก แขวงดินแดง เขตดินแดง กรุงเทพฯ'),
    'admin_data',
    NOW() - INTERVAL '90 days'

UNION ALL

-- ── warranty_policy_versions: UPDATE status draft → active ───────────
SELECT
    'warranty_policy_versions',
    (SELECT id FROM warranty_policy_versions WHERE version_code = 'V3.2'),
    'UPDATE',
    jsonb_build_object('status', 'draft', 'approved_by', NULL, 'approved_at', NULL),
    jsonb_build_object('status', 'active', 'approved_by', 'VP_Operations', 'approved_at', NOW() - INTERVAL '120 days'),
    'VP_Operations',
    NOW() - INTERVAL '120 days'

UNION ALL

-- ── warranty_extensions: INSERT (pending — A-1201) ────────────────────
SELECT
    'warranty_extensions',
    we.id,
    'INSERT',
    NULL,
    jsonb_build_object(
        'unit_number',          u.unit_number,
        'extension_type',       we.extension_type::TEXT,
        'original_expiry_date', we.original_expiry_date,
        'new_expiry_date',      we.new_expiry_date,
        'reason',               we.reason,
        'status',               we.status::TEXT
    ),
    'officer_afterSales',
    we.created_at
FROM warranty_extensions we
JOIN units u ON u.id = we.unit_id
WHERE we.status = 'pending'

UNION ALL

-- ── warranty_extensions: UPDATE pending → approved (59/202 STRUCTURE) ─
SELECT
    'warranty_extensions',
    we.id,
    'UPDATE',
    jsonb_build_object('status', 'pending', 'approved_by', NULL, 'approved_at', NULL),
    jsonb_build_object('status', 'approved', 'approved_by', we.approved_by, 'approved_at', we.approved_at),
    we.approved_by,
    we.approved_at
FROM warranty_extensions we
JOIN units u ON u.id = we.unit_id
WHERE we.status = 'approved'

UNION ALL

-- ── warranty_extensions: UPDATE pending → rejected (12/9 FREEBIE) ─────
SELECT
    'warranty_extensions',
    we.id,
    'UPDATE',
    jsonb_build_object('status', 'pending', 'approved_by', NULL),
    jsonb_build_object('status', 'rejected', 'approved_by', we.approved_by, 'approved_at', we.approved_at),
    we.approved_by,
    we.approved_at
FROM warranty_extensions we
JOIN units u ON u.id = we.unit_id
WHERE we.status = 'rejected'

UNION ALL

-- ── units: DELETE (ลบยูนิตทดสอบที่ไม่ใช้แล้ว) ────────────────────────
SELECT
    'units',
    gen_random_uuid(),   -- UUID ของ record ที่ถูกลบไปแล้ว (จำลอง)
    'DELETE',
    jsonb_build_object(
        'unit_number',  'TEST-001',
        'sale_type',    'sena',
        'owner_name',   'ทดสอบ ระบบ',
        'is_active',    FALSE
    ),
    NULL,
    'admin_data',
    NOW() - INTERVAL '30 days';

COMMIT;
