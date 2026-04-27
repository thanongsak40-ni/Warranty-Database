# 📋 คู่มือเปลี่ยนจาก Mockup เป็นข้อมูลจริง

> เอกสารนี้อธิบายขั้นตอนการนำข้อมูลจริงเข้าสู่ระบบ Warranty Database  
> และวิธีลบข้อมูล Mockup ออกอย่างปลอดภัย

---

## สารบัญ

1. [ภาพรวมข้อมูลปัจจุบัน](#1-ภาพรวมข้อมูลปัจจุบัน)
2. [ลบข้อมูล Mockup](#2-ลบข้อมูล-mockup)
3. [เตรียมข้อมูลจริง](#3-เตรียมข้อมูลจริง)
4. [นำเข้าข้อมูลจริง — โครงการ (projects)](#4-นำเข้าข้อมูลจริง--โครงการ-projects)
5. [นำเข้าข้อมูลจริง — ยูนิต (units)](#5-นำเข้าข้อมูลจริง--ยูนิต-units)
6. [สร้าง warranty coverage อัตโนมัติ](#6-สร้าง-warranty-coverage-อัตโนมัติ)
7. [ขยาย/ต่อประกัน (warranty_extensions)](#7-ขยายต่อประกัน-warranty_extensions)
8. [ตรวจสอบข้อมูล](#8-ตรวจสอบข้อมูล)
9. [Checklist สรุป](#9-checklist-สรุป)

---

## 1. ภาพรวมข้อมูลปัจจุบัน

### ข้อมูลที่เป็น Master Data (ไม่ต้องลบ)
| ตาราง | จำนวน | ที่มา |
|---|---|---|
| brands | 3 | SENA, LivNex, RentNex |
| property_types | 2 | บ้าน, คอนโด |
| asset_scopes | 2 | ยูนิต, ส่วนกลาง |
| warranty_types | 9 | จาก Excel |
| base_date_types | 3 | วันโอน, วันเข้าอยู่, วันจดทะเบียน |
| main_categories | 24 | จาก Excel |
| subcategories | 97 | จาก Excel |
| issue_symptoms | 439 | จาก Excel |
| warranty_policy_rules | 1,186 | จาก Excel V3.2 |
| warranty_versions | 1 | V3.2 |
| warranty_policy_conditions | 2 | เงื่อนไข within_1yr / after_1yr |

> ⚠️ **ข้อมูลด้านบนนี้คือกฎประกัน** → ใช้ได้เลย ไม่ต้องลบ

### ข้อมูล Mockup (ต้องลบก่อนใช้งานจริง)
| ตาราง | จำนวน | วิธีระบุ |
|---|---|---|
| projects | 6 | `name_en LIKE '%[MOCKUP]%'` |
| units | 12 | `notes = '[MOCKUP]'` |
| unit_warranty_coverages | 50 | ถูกสร้างจาก mockup units |
| warranty_extensions | 4 | `notes = '[MOCKUP]'` |

---

## 2. ลบข้อมูล Mockup

### วิธี A: ลบทีเดียวทั้งหมด (แนะนำ)

```sql
-- ⚠️ รันใน transaction เพื่อความปลอดภัย
BEGIN;

-- ลบตามลำดับ dependency (ล่างสุดก่อน)
DELETE FROM warranty_extensions   WHERE notes = '[MOCKUP]';
DELETE FROM unit_warranty_coverages
  WHERE unit_id IN (SELECT id FROM units WHERE notes = '[MOCKUP]');
DELETE FROM units                 WHERE notes = '[MOCKUP]';
DELETE FROM projects              WHERE name_en LIKE '%[MOCKUP]%';

-- ตรวจสอบก่อน commit
SELECT 'projects'  AS tbl, COUNT(*) FROM projects
UNION ALL
SELECT 'units',    COUNT(*) FROM units
UNION ALL
SELECT 'coverages',COUNT(*) FROM unit_warranty_coverages
UNION ALL
SELECT 'extensions',COUNT(*) FROM warranty_extensions;

-- ถ้าทุกอย่างเป็น 0 → commit
COMMIT;
```

### วิธี B: ลบแบบระบุโครงการ

```sql
-- ลบแค่บางโครงการ เช่น เฉพาะ SENA-PV
DELETE FROM unit_warranty_coverages
  WHERE unit_id IN (
    SELECT u.id FROM units u
    JOIN projects p ON p.id = u.project_id
    WHERE p.code = 'SENA-PV'
  );
DELETE FROM units WHERE project_id = (SELECT id FROM projects WHERE code = 'SENA-PV');
DELETE FROM projects WHERE code = 'SENA-PV';
```

---

## 3. เตรียมข้อมูลจริง

### ข้อมูลที่ต้องเตรียม

| ลำดับ | ข้อมูล | แหล่งที่มา | ตัวอย่าง |
|---|---|---|---|
| 1 | รายชื่อโครงการ | ฝ่ายพัฒนาโครงการ | ชื่อ, ที่อยู่, วันจดทะเบียนอาคาร (คอนโด) |
| 2 | รายการยูนิต | ฝ่ายขาย / ฝ่ายโอน | เลขยูนิต, วันโอน, ชื่อเจ้าของ |
| 3 | ประวัติขยายประกัน | ฝ่ายหลังการขาย | (ถ้ามี) |

### Format ไฟล์ที่แนะนำ

**โครงการ** — Excel/CSV:
| brand | property_type | code | name_th | name_en | building_registration_date | address |
|---|---|---|---|---|---|---|
| SENA | HOUSE | SENA-GV-01 | เสนา แกรนด์วิลล์ | SENA Grand Ville | | ถ.พระราม 2 ... |
| SENA | CONDO | SENA-KT-01 | เสนา คิทท์ | SENA KITH | 2023-06-15 | ซ.บางนา... |

**ยูนิต** — Excel/CSV:
| project_code | unit_number | sale_type | transfer_date | move_in_date | owner_name | owner_contact |
|---|---|---|---|---|---|---|
| SENA-GV-01 | 59/101 | transfer | 2024-09-15 | | สมชาย ใจดี | 081-234-5678 |
| SENA-KT-01 | A-1201 | transfer | 2024-01-15 | 2024-02-01 | ณัฐพล ศรีสุข | 062-111-2233 |

> **สำคัญ:**  
> - `building_registration_date` จำเป็นสำหรับ **คอนโด** (ใช้คำนวณ condition_group)  
> - `move_in_date` จำเป็นสำหรับ **คอนโด** (ใช้คำนวณ base_date บางกฎ)  
> - `transfer_date` จำเป็นสำหรับ **ทุกยูนิต**  
> - **บ้าน** ใช้ `transfer_date` เป็น base date ตลอด (ตาม business rule)

---

## 4. นำเข้าข้อมูลจริง — โครงการ (projects)

### วิธี A: SQL ตรง

```sql
INSERT INTO projects (brand_id, property_type_id, code, name_th, name_en,
                      building_registration_date, address)
VALUES
  -- brand_id: 1=SENA, 2=LIVNEX, 3=RENTNEX
  -- property_type_id: 1=HOUSE, 2=CONDO
  (1, 1, 'SENA-GV-01', 'เสนา แกรนด์วิลล์ พระราม2', 'SENA Grand Ville Rama2',
   NULL,  -- บ้านไม่มีวันจดทะเบียนอาคาร
   'ถ.พระราม 2 กม.35 สมุทรสาคร'),

  (1, 2, 'SENA-KT-01', 'เสนา คิทท์ ลาดกระบัง', 'SENA KITH Ladkrabang',
   '2023-06-15',  -- ⚠️ สำคัญ สำหรับคอนโด
   'ซ.ลาดกระบัง 54 เขตลาดกระบัง กรุงเทพฯ');
```

### วิธี B: Import จาก Excel (Python)

```python
# ใช้ script คล้ายกับ 005_import_via_api.py
import openpyxl, requests, json

wb = openpyxl.load_workbook("projects.xlsx")
ws = wb.active

# Map ชื่อ brand → id
BRAND_MAP = {"SENA": 1, "LIVNEX": 2, "RENTNEX": 3}
PT_MAP    = {"HOUSE": 1, "CONDO": 2}

values = []
for row in ws.iter_rows(min_row=2, values_only=True):
    brand, pt, code, name_th, name_en, reg_date, address = row
    reg_str = f"'{reg_date}'" if reg_date else "NULL"
    values.append(
        f"({BRAND_MAP[brand]}, {PT_MAP[pt]}, '{code}', "
        f"'{name_th}', '{name_en}', {reg_str}, '{address}')"
    )

sql = f"""
INSERT INTO projects
    (brand_id, property_type_id, code, name_th, name_en,
     building_registration_date, address)
VALUES {','.join(values)};
"""

# ส่งผ่าน API
resp = requests.post(API_URL, headers=HEADERS, json={"query": sql})
print(resp.status_code, resp.text)
```

---

## 5. นำเข้าข้อมูลจริง — ยูนิต (units)

### ตัวอย่าง SQL

```sql
INSERT INTO units
    (project_id, unit_number, sale_type, warranty_version_id,
     transfer_date, move_in_date, owner_name, owner_contact)
VALUES
  -- อ้าง project ด้วย code
  ((SELECT id FROM projects WHERE code = 'SENA-GV-01'),
   '59/101', 'transfer', 1,
   '2024-09-15', NULL,
   'สมชาย ใจดี', '081-234-5678'),

  ((SELECT id FROM projects WHERE code = 'SENA-KT-01'),
   'A-1201', 'transfer', 1,
   '2024-01-15', '2024-02-01',
   'ณัฐพล ศรีสุข', '062-111-2233');
```

### สำหรับยูนิตเช่า (RentNex)

```sql
INSERT INTO units
    (project_id, unit_number, sale_type, warranty_version_id,
     transfer_date, lease_start_date, lease_end_date,
     owner_name, owner_contact)
VALUES
  ((SELECT id FROM projects WHERE code = 'RNX-HL-01'),
   '12/5', 'rent', 1,
   '2024-04-01', '2024-05-01', '2026-04-30',
   'บริษัท เรนท์เน็กซ์ จำกัด', '02-123-4567');
```

> **warranty_version_id = 1** คือ V3.2 (version ปัจจุบัน)  
> เมื่อมี version ใหม่ ให้สร้าง version ใหม่ก่อน แล้วยูนิตใหม่จะอ้างอิง version ใหม่

---

## 6. สร้าง warranty coverage อัตโนมัติ

หลังจาก INSERT ยูนิตแล้ว ต้องเรียก function เพื่อคำนวณ warranty coverage:

### วิธี A: ทีละยูนิต

```sql
SELECT fn_generate_unit_coverages(
    (SELECT id FROM units WHERE unit_number = '59/101')
);
```

### วิธี B: ทุกยูนิตในโครงการ

```sql
DO $$
DECLARE v_uid INT;
BEGIN
    FOR v_uid IN
        SELECT u.id FROM units u
        JOIN projects p ON p.id = u.project_id
        WHERE p.code = 'SENA-GV-01'
    LOOP
        PERFORM fn_generate_unit_coverages(v_uid);
    END LOOP;
END;
$$;
```

### วิธี C: ทุกยูนิตที่ยังไม่มี coverage

```sql
DO $$
DECLARE v_uid INT;
BEGIN
    FOR v_uid IN
        SELECT u.id FROM units u
        WHERE NOT EXISTS (
            SELECT 1 FROM unit_warranty_coverages c WHERE c.unit_id = u.id
        )
    LOOP
        PERFORM fn_generate_unit_coverages(v_uid);
    END LOOP;
END;
$$;
```

> **ผลลัพธ์:** Function จะ:
> 1. หากฎประกันที่ตรงกับ brand + property_type ของยูนิต
> 2. ตรวจ condition_group (เช่น within_1yr / after_1yr สำหรับคอนโด)
> 3. คำนวณ base_date + expiry_date ตาม business rule
> 4. INSERT เข้า `unit_warranty_coverages` อัตโนมัติ

---

## 7. ขยาย/ต่อประกัน (warranty_extensions)

ข้อมูลนี้สร้างเมื่อมีเคสจริง ไม่ต้อง import ล่วงหน้า

### ตัวอย่าง: ขยายประกัน (extension)

```sql
INSERT INTO warranty_extensions
    (unit_id, warranty_type_id, extension_type,
     original_expiry_date, new_expiry_date,
     reason, status, approved_by, approved_at)
VALUES
  ((SELECT id FROM units WHERE unit_number = '59/101'),
   1,  -- warranty_type_id: 1=โครงสร้าง
   'extension',
   '2029-09-15',      -- วันหมดเดิม
   '2030-09-15',      -- วันหมดใหม่
   'ขยายเวลาตามมติที่ประชุม',
   'approved',
   'ผจก.ฝ่ายหลังการขาย',
   NOW());

-- อัปเดต extended_expiry_date ใน coverages ด้วย
UPDATE unit_warranty_coverages
SET    extended_expiry_date = '2030-09-15'
WHERE  unit_id = (SELECT id FROM units WHERE unit_number = '59/101')
  AND  warranty_type_id = 1;
```

### ตัวอย่าง: อนุมัติพิเศษ (goodwill)

```sql
INSERT INTO warranty_extensions
    (unit_id, warranty_type_id, extension_type,
     original_expiry_date,
     reason, status, approved_by, approved_at)
VALUES
  ((SELECT id FROM units WHERE unit_number = '59/202'),
   2,  -- สถาปัตย์
   'goodwill',
   '2023-03-01',
   'อนุมัติซ่อมเป็นกรณีพิเศษ',
   'approved',
   'VP After-Sales',
   NOW());
-- goodwill ไม่ต้อง update extended_expiry_date
```

---

## 8. ตรวจสอบข้อมูล

### 8.1 ดูสถานะประกันทุกยูนิต

```sql
SELECT * FROM v_unit_warranty_status
ORDER BY unit_number, warranty_type;
```

### 8.2 ดูยูนิตที่ใกล้หมดประกัน (90 วัน)

```sql
SELECT * FROM v_expiring_soon
ORDER BY days_remaining;
```

### 8.3 ตรวจสอบประกันของยูนิตเฉพาะ

```sql
-- ตรวจว่ายูนิตนี้ + อาการนี้ ยังอยู่ในประกันไหม
SELECT fn_check_warranty_coverage(
    (SELECT id FROM units WHERE unit_number = '59/101'),
    (SELECT id FROM issue_symptoms WHERE name_th = 'ผนังร้าว'),
    CURRENT_DATE
);
-- ผลลัพธ์: 'in_warranty' | 'out_of_warranty' | 'extended' | 'goodwill'
```

### 8.4 นับจำนวนข้อมูลทั้งหมด

```sql
SELECT 'projects' AS table_name, COUNT(*) FROM projects
UNION ALL SELECT 'units', COUNT(*) FROM units
UNION ALL SELECT 'coverages', COUNT(*) FROM unit_warranty_coverages
UNION ALL SELECT 'extensions', COUNT(*) FROM warranty_extensions;
```

---

## 9. Checklist สรุป

### ก่อนเริ่มใช้งานจริง

- [ ] **ลบข้อมูล Mockup** — รัน SQL จากหัวข้อ 2
- [ ] **เตรียม Excel** โครงการ + ยูนิต ตาม format หัวข้อ 3
- [ ] **Import โครงการ** (projects) — หัวข้อ 4
- [ ] **Import ยูนิต** (units) — หัวข้อ 5
- [ ] **เรียก `fn_generate_unit_coverages()`** สำหรับทุกยูนิต — หัวข้อ 6
- [ ] **ตรวจสอบ** ด้วย Views — หัวข้อ 8

### เมื่อมีโครงการ/ยูนิตใหม่

1. INSERT เข้า `projects` (ถ้าเป็นโครงการใหม่)
2. INSERT เข้า `units`
3. เรียก `fn_generate_unit_coverages(unit_id)`
4. ตรวจสอบด้วย `v_unit_warranty_status`

### เมื่อมี Policy Version ใหม่ (เช่น V4.0)

1. INSERT `warranty_versions` ใหม่
2. Import กฎใหม่เข้า `warranty_policy_rules`
3. ยูนิตเก่ายังอ้าง version เดิม (ไม่กระทบ)
4. ยูนิตใหม่ อ้าง `warranty_version_id` ใหม่

---

## 📝 หมายเหตุ

- **audit_log** จะถูกเติมอัตโนมัติเมื่อมีการ INSERT/UPDATE ในตารางที่มี trigger
- **unit_warranty_coverages** ไม่ต้อง INSERT เอง — ใช้ `fn_generate_unit_coverages()` เท่านั้น
- ถ้าต้องการ **recalculate** warranty ของยูนิตเดิม (เช่น กฎเปลี่ยน) เรียก function ซ้ำได้เลย function จะลบ coverage เดิมและคำนวณใหม่
