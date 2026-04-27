-- ============================================================
-- WARRANTY DATABASE  —  SENA / LivNex / RentNex
-- 002_seed_master_data.sql
-- Master data พื้นฐาน (ไม่รวม categories — ใช้ 005 import จาก Excel)
-- ============================================================

BEGIN;

-- ===================  PRODUCT  =============================

-- unit_warranty_type_codes   = ประเภทที่ใช้ใน UNIT
-- common_warranty_type_codes = ประเภทที่ใช้ใน COMMON_AREA (เฉพาะ SENA)
INSERT INTO product (name_th, name_en, unit_warranty_type_codes, common_warranty_type_codes) VALUES
    ('เสนา',      'SENA',
        ARRAY['STRUCTURE','ARCHITECTURE','FIXTURE','FREEBIE','CONSUMABLE'],
        ARRAY['STRUCTURE','ARCHITECTURE_DECO','EQUIPMENT_FIXTURE','COMMON_EQUIPMENT']),
    ('ลิฟเน็กซ์',  'LivNex',
        ARRAY['STRUCTURE','ARCHITECTURE','FIXTURE','FIXTURE_ESSENTIAL'],
        ARRAY[]::TEXT[]),
    ('เรนท์เน็กซ์', 'RentNex',
        ARRAY['STRUCTURE','ARCHITECTURE','FIXTURE','FREEBIE','CONSUMABLE'],
        ARRAY[]::TEXT[]);

-- ===================  PROPERTY TYPES  =======================

INSERT INTO property_types (name_th, name_en) VALUES
    ('บ้าน',   'House'),
    ('คอนโด',  'Condominium');

-- ===================  ASSET SCOPES  =========================

INSERT INTO asset_scopes (name_en, name_th) VALUES
    ('UNIT',        'ยูนิต (ห้องชุด/บ้าน)'),
    ('COMMON_AREA', 'ส่วนกลาง');

-- ===================  WARRANTY TYPES  =======================
-- in_unit=TRUE → ใช้ใน UNIT | in_common_area=TRUE → ใช้ใน COMMON_AREA

INSERT INTO warranty_types (code, name_th, display_order, in_unit, in_common_area) VALUES
--                                                          order   unit    common
    ('STRUCTURE',         'โครงสร้าง',                       1,   TRUE,   TRUE),
    ('ARCHITECTURE',      'สถาปัตย์',                        2,   TRUE,  FALSE),
    ('ARCHITECTURE_DECO', 'สถาปัตยกรรม',                     3,  FALSE,   TRUE),
    ('FIXTURE',           'ส่วนควบ',                         4,   TRUE,  FALSE),
    ('FIXTURE_ESSENTIAL', 'ส่วนควบที่กระทบต่อการอาศัย',           5,   TRUE,  FALSE),
    ('EQUIPMENT_FIXTURE', 'อุปกรณ์และส่วนควบ',                 6,  FALSE,   TRUE),
    ('COMMON_EQUIPMENT',  'อุปกรณ์ในส่วนที่เป็นทรัพย์ส่วนกลาง',    7,  FALSE,   TRUE),
    ('FREEBIE',           'ของแถม',                          8,   TRUE,  FALSE),
    ('CONSUMABLE',        'วัสดุสิ้นเปลือง(งานอื่น ๆ)',           9,   TRUE,  FALSE);

-- ===================  BASE DATE TYPES  ======================

INSERT INTO base_date_types (name_en, name_th, description) VALUES
    ('TRANSFER_DATE',     'วันโอนกรรมสิทธิ์',       'วันที่โอนกรรมสิทธิ์ให้ลูกค้า — ใช้เสมอสำหรับบ้าน'),
    ('MOVE_IN_DATE',      'วันเข้าอยู่',            'วันที่ลูกค้าเข้าอยู่จริง'),
    ('REGISTRATION_DATE', 'วันจดทะเบียนอาคารชุด',   'วันจดทะเบียนนิติบุคคลอาคารชุด');

-- ===================  POLICY VERSION V3.2  ==================

INSERT INTO warranty_policy_versions (version_code, name, description, effective_date, status, created_by)
VALUES (
    'V3.2',
    'Warranty SENA/LivNex/RentNex/Common V3.2',
    'เวอร์ชันเริ่มต้นจากไฟล์ Excel V3.2',
    '2569-03-13',
    'active',
    'system'
);

-- ===================  POLICY CONDITIONS  ====================

INSERT INTO warranty_policy_conditions
    (policy_version_id, brand_id, property_type_id,
     condition_group, condition_label, condition_expression, evaluation_order)
VALUES
    (
        (SELECT id FROM warranty_policy_versions WHERE version_code = 'V3.2'),
        (SELECT id FROM product WHERE name_en = 'SENA'),
        (SELECT id FROM property_types WHERE name_en = 'Condominium'),
        'within_1yr_reg',
        'โอนในวันที่ยังไม่เกิน 1 ปีนับจากวันจดทะเบียนอาคารชุด',
        '{"field_a": "transfer_date", "field_b": "building_registration_date", "operator": "<=", "interval": "1 year"}'::jsonb,
        1
    ),
    (
        (SELECT id FROM warranty_policy_versions WHERE version_code = 'V3.2'),
        (SELECT id FROM product WHERE name_en = 'SENA'),
        (SELECT id FROM property_types WHERE name_en = 'Condominium'),
        'after_1yr_reg',
        'โอนในวันที่เกิน 1 ปีนับจากวันจดทะเบียนอาคารชุด',
        '{"field_a": "transfer_date", "field_b": "building_registration_date", "operator": ">", "interval": "1 year"}'::jsonb,
        2
    );

-- ===================  NOTE  =================================
-- main_categories, subcategories, issue_symptoms, warranty_policy_rules
-- import ผ่าน database/005_import_via_api.py จากไฟล์ Excel
-- ============================================================

COMMIT;
