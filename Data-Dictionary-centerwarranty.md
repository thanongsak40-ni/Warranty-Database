# Data Dictionary — centerwarranty

> **Database:** centerwarranty
> **Server:** 172.22.24.10:5432 (DB Server Production)
> **Schema:** public
> **Version:** Warranty V2
> **Created:** 22 April 2026

---

## ENUM Types

| Enum Name | Values | ใช้ใน |
|-----------|--------|-------|
| `duration_unit_enum` | year, month, day | warranty_policy_rules, unit_warranty_coverages, project_common_area_coverages |
| `policy_status_enum` | draft, active, expired, archived | warranty_versions |
| `sale_type_enum` | sena, resale, lease | units |
| `extension_status_enum` | pending, approved, rejected | warranty_extensions |
| `extension_type_enum` | delay, defect, goodwill, other | warranty_extensions |

---

## PART 1: Master Data Tables

### 1.1 product
> ประเภทสินค้า — กำหนดว่าสินค้านั้นใช้ warranty type codes ใดบ้าง

| Column | Type | Nullable | Default | Description |
|--------|------|----------|---------|-------------|
| id | UUID | NO | gen_random_uuid() | PK |
| name_th | VARCHAR | NO | - | ชื่อสินค้า (ไทย) เช่น บ้านเดี่ยว, คอนโด |
| name_en | VARCHAR | YES | - | ชื่อสินค้า (อังกฤษ) |
| unit_warranty_type_codes | TEXT[] | NO | '{}' | รหัสประเภทการรับประกันในยูนิต |
| common_warranty_type_codes | TEXT[] | NO | '{}' | รหัสประเภทการรับประกันพื้นที่ส่วนกลาง |
| is_active | BOOLEAN | NO | true | สถานะใช้งาน |
| created_at | TIMESTAMPTZ | NO | now() | วันที่สร้าง |
| updated_at | TIMESTAMPTZ | NO | now() | วันที่แก้ไขล่าสุด |

**FK:** ไม่มี (เป็น root table)

---

### 1.2 property_types
> ประเภทอสังหาริมทรัพย์ — บ้านเดี่ยว, ทาวน์โฮม, คอนโด ฯลฯ

| Column | Type | Nullable | Default | Description |
|--------|------|----------|---------|-------------|
| id | UUID | NO | gen_random_uuid() | PK |
| name_th | VARCHAR | NO | - | ชื่อประเภท (ไทย) |
| name_en | VARCHAR | YES | - | ชื่อประเภท (อังกฤษ) |
| is_active | BOOLEAN | NO | true | สถานะใช้งาน |
| created_at | TIMESTAMPTZ | NO | now() | วันที่สร้าง |
| updated_at | TIMESTAMPTZ | NO | now() | วันที่แก้ไขล่าสุด |

**FK:** ไม่มี (เป็น root table)

---

### 1.3 asset_scopes
> ขอบเขตทรัพย์สิน — ในยูนิต (in-unit) หรือพื้นที่ส่วนกลาง (common area)

| Column | Type | Nullable | Default | Description |
|--------|------|----------|---------|-------------|
| id | UUID | NO | gen_random_uuid() | PK |
| name_en | VARCHAR | NO | - | ชื่อขอบเขต (อังกฤษ) |
| name_th | VARCHAR | NO | - | ชื่อขอบเขต (ไทย) |
| created_at | TIMESTAMPTZ | NO | now() | วันที่สร้าง |

**FK:** ไม่มี (เป็น root table)

---

### 1.4 warranty_types
> ประเภทการรับประกัน — รับประกันโครงสร้าง, งานระบบ, วัสดุ ฯลฯ

| Column | Type | Nullable | Default | Description |
|--------|------|----------|---------|-------------|
| id | UUID | NO | gen_random_uuid() | PK |
| code | VARCHAR | NO | - | รหัสประเภท (unique code) |
| name_th | VARCHAR | NO | - | ชื่อประเภท (ไทย) |
| name_en | VARCHAR | YES | - | ชื่อประเภท (อังกฤษ) |
| display_order | INTEGER | NO | 0 | ลำดับการแสดงผล |
| in_unit | BOOLEAN | NO | false | ใช้กับในยูนิตหรือไม่ |
| in_common_area | BOOLEAN | NO | false | ใช้กับพื้นที่ส่วนกลางหรือไม่ |
| is_active | BOOLEAN | NO | true | สถานะใช้งาน |
| created_at | TIMESTAMPTZ | NO | now() | วันที่สร้าง |
| updated_at | TIMESTAMPTZ | NO | now() | วันที่แก้ไขล่าสุด |

**FK:** ไม่มี (เป็น root table)

---

### 1.5 base_date_types
> ประเภทวันเริ่มนับการรับประกัน — วันโอน, วันเข้าอยู่, วันจดทะเบียนอาคาร

| Column | Type | Nullable | Default | Description |
|--------|------|----------|---------|-------------|
| id | UUID | NO | gen_random_uuid() | PK |
| name_en | VARCHAR | NO | - | ชื่อประเภท (อังกฤษ) |
| name_th | VARCHAR | NO | - | ชื่อประเภท (ไทย) |
| description | TEXT | YES | - | รายละเอียดเพิ่มเติม |
| created_at | TIMESTAMPTZ | NO | now() | วันที่สร้าง |

**FK:** ไม่มี (เป็น root table)

---

## PART 2: Category & Symptom Tables

### 2.1 main_categories
> หมวดหมู่หลักของปัญหา — ผูกกับ product, property_type, asset_scope

| Column | Type | Nullable | Default | Description |
|--------|------|----------|---------|-------------|
| id | UUID | NO | gen_random_uuid() | PK |
| product_id | UUID | NO | - | FK → product(id) |
| property_type_id | UUID | NO | - | FK → property_types(id) |
| asset_scope_id | UUID | NO | - | FK → asset_scopes(id) |
| name_th | VARCHAR | NO | - | ชื่อหมวดหมู่ (ไทย) |
| display_order | INTEGER | NO | 0 | ลำดับการแสดงผล |
| icon_url | VARCHAR | YES | - | URL ของไอคอน |
| is_active | BOOLEAN | NO | true | สถานะใช้งาน |
| created_at | TIMESTAMPTZ | NO | now() | วันที่สร้าง |
| updated_at | TIMESTAMPTZ | NO | now() | วันที่แก้ไขล่าสุด |

**FK:** product(id), property_types(id), asset_scopes(id)

---

### 2.2 subcategories
> หมวดหมู่ย่อย — ลูกของ main_categories  
> **ขั้นตอน:** ต้องเลือก `warranty_version_id` ก่อน จึงค่อยกำหนด `warranty_type_id`

| Column | Type | Nullable | Default | Description |
|--------|------|----------|---------|-------------|
| id | UUID | NO | gen_random_uuid() | PK |
| main_category_id | UUID | NO | - | FK → main_categories(id) |
| warranty_version_id | UUID | NO | - | FK → warranty_versions(id) — เลือก version ก่อนเสมอ |
| warranty_type_id | UUID | NO | - | FK → warranty_types(id) — ผูกหลังเลือก version แล้ว |
| name_th | VARCHAR | NO | - | ชื่อหมวดหมู่ย่อย (ไทย) |
| display_order | INTEGER | NO | 0 | ลำดับการแสดงผล |
| is_active | BOOLEAN | NO | true | สถานะใช้งาน |
| created_at | TIMESTAMPTZ | NO | now() | วันที่สร้าง |
| updated_at | TIMESTAMPTZ | NO | now() | วันที่แก้ไขล่าสุด |

**FK:** main_categories(id), warranty_versions(id), warranty_types(id)  
**UNIQUE:** (main_category_id, warranty_version_id, name_th)  
**Business Rule:** ต้องระบุ policy_version ก่อนเสมอ warranty_type จะถูกผูกภายใต้ version นั้น

---

### 2.3 issue_symptoms
> อาการ/ปัญหาเฉพาะ — ลูกของ subcategories

| Column | Type | Nullable | Default | Description |
|--------|------|----------|---------|-------------|
| id | UUID | NO | gen_random_uuid() | PK |
| subcategory_id | UUID | NO | - | FK → subcategories(id) |
| name_th | VARCHAR | NO | - | ชื่ออาการ (ไทย) |
| is_other | BOOLEAN | NO | false | เป็นตัวเลือก "อื่นๆ" หรือไม่ |
| display_order | INTEGER | NO | 0 | ลำดับการแสดงผล |
| is_active | BOOLEAN | NO | true | สถานะใช้งาน |
| created_at | TIMESTAMPTZ | NO | now() | วันที่สร้าง |
| updated_at | TIMESTAMPTZ | NO | now() | วันที่แก้ไขล่าสุด |

**FK:** subcategories(id)

---

## PART 3: Policy & Rules Tables

### 3.1 warranty_versions
> เวอร์ชันของนโยบายรับประกัน — ควบคุมว่านโยบายใดบังคับใช้เมื่อไหร่

| Column | Type | Nullable | Default | Description |
|--------|------|----------|---------|-------------|
| id | UUID | NO | gen_random_uuid() | PK |
| version_code | VARCHAR | NO | - | รหัสเวอร์ชัน เช่น V1, V2 |
| name | VARCHAR | YES | - | ชื่อนโยบาย |
| description | TEXT | YES | - | รายละเอียด |
| effective_date | DATE | NO | - | วันที่มีผลบังคับใช้ |
| status | policy_status_enum | NO | 'draft' | สถานะ: draft/active/expired/archived |
| approved_by | VARCHAR | YES | - | ผู้อนุมัติ |
| approved_at | TIMESTAMPTZ | YES | - | วันที่อนุมัติ |
| created_by | VARCHAR | YES | - | ผู้สร้าง |
| created_at | TIMESTAMPTZ | NO | now() | วันที่สร้าง |
| updated_at | TIMESTAMPTZ | NO | now() | วันที่แก้ไขล่าสุด |

**FK:** ไม่มี (เป็น root table)

---

### 3.2 warranty_policy_rules
> กฎรับประกัน — กำหนดระยะเวลา, SLA, เงื่อนไข สำหรับแต่ละ combination

| Column | Type | Nullable | Default | Description |
|--------|------|----------|---------|-------------|
| id | UUID | NO | gen_random_uuid() | PK |
| warranty_version_id | UUID | NO | - | FK → warranty_versions(id) |
| brand_id | UUID | NO | - | รหัสแบรนด์ (external reference) |
| property_type_id | UUID | NO | - | FK → property_types(id) |
| asset_scope_id | UUID | NO | - | FK → asset_scopes(id) |
| issue_symptom_id | UUID | YES | - | FK → issue_symptoms(id) |
| subcategory_id | UUID | YES | - | FK → subcategories(id) |
| warranty_type_id | UUID | NO | - | FK → warranty_types(id) |
| duration_value | NUMERIC | NO | - | จำนวนระยะเวลา เช่น 2 |
| duration_unit | duration_unit_enum | NO | 'year' | หน่วย: year/month/day |
| base_date_type_id | UUID | NO | - | FK → base_date_types(id) |
| condition_group | VARCHAR | YES | - | กลุ่มเงื่อนไข (ถ้ามี) |
| is_urgent | BOOLEAN | NO | false | เป็นเรื่องด่วนหรือไม่ |
| sla_days | INTEGER | YES | - | จำนวนวัน SLA |
| notes | TEXT | YES | - | หมายเหตุ |
| is_active | BOOLEAN | NO | true | สถานะใช้งาน |
| created_at | TIMESTAMPTZ | NO | now() | วันที่สร้าง |
| updated_at | TIMESTAMPTZ | NO | now() | วันที่แก้ไขล่าสุด |

**FK:** warranty_versions(id), property_types(id), asset_scopes(id), issue_symptoms(id), subcategories(id), warranty_types(id), base_date_types(id)
**Note:** brand_id เป็น external reference — ไม่มี brands table ใน schema นี้

---

### 3.3 warranty_policy_conditions
> เงื่อนไขพิเศษ — ใช้ JSONB expression ประเมินเงื่อนไขเพิ่มเติม

| Column | Type | Nullable | Default | Description |
|--------|------|----------|---------|-------------|
| id | UUID | NO | gen_random_uuid() | PK |
| warranty_version_id | UUID | NO | - | FK → warranty_versions(id) |
| brand_id | UUID | NO | - | รหัสแบรนด์ (external reference) |
| property_type_id | UUID | NO | - | FK → property_types(id) |
| condition_group | VARCHAR | NO | - | กลุ่มเงื่อนไข |
| condition_label | VARCHAR | NO | - | ชื่อเงื่อนไข |
| condition_expression | JSONB | NO | - | นิพจน์เงื่อนไข (JSON) |
| evaluation_order | INTEGER | NO | 0 | ลำดับการประเมิน |
| notes | TEXT | YES | - | หมายเหตุ |
| created_at | TIMESTAMPTZ | NO | now() | วันที่สร้าง |

**FK:** warranty_versions(id), property_types(id)
**Note:** brand_id เป็น external reference

---

## PART 4: Project & Unit Tables

### 4.1 projects
> โครงการอสังหาริมทรัพย์ — ผูกกับแบรนด์ (SENA / LivNex / RentNex) และประเภทอสังหา (บ้าน / คอนโด)

| Column | Type | Nullable | Default | Description |
|--------|------|----------|---------|-------------|
| id | UUID | NO | gen_random_uuid() | PK |
| product_id | UUID | NO | - | FK → product(id) — แบรนด์ของโครงการ: SENA / LivNex / RentNex |
| property_type_id | UUID | NO | - | FK → property_types(id) — บ้าน / คอนโด |
| project_code | VARCHAR | NO | - | รหัสโครงการ |
| name_th | VARCHAR | NO | - | ชื่อโครงการ (ไทย) |
| name_en | VARCHAR | YES | - | ชื่อโครงการ (อังกฤษ) |
| building_registration_date | DATE | YES | - | วันจดทะเบียนอาคาร (คอนโดเท่านั้น) |
| address | TEXT | YES | - | ที่อยู่โครงการ |
| is_active | BOOLEAN | NO | true | สถานะใช้งาน |
| created_at | TIMESTAMPTZ | NO | now() | วันที่สร้าง |
| updated_at | TIMESTAMPTZ | NO | now() | วันที่แก้ไขล่าสุด |

**FK:** product(id), property_types(id)

---

### 4.2 units
> ยูนิต/ห้อง — ข้อมูลเจ้าของ, วันโอน, วันเข้าอยู่

| Column | Type | Nullable | Default | Description |
|--------|------|----------|---------|-------------|
| id | UUID | NO | gen_random_uuid() | PK |
| project_id | UUID | NO | - | FK → projects(id) |
| unit_number | VARCHAR | NO | - | เลขที่ยูนิต |
| house_number | VARCHAR | YES | - | บ้านเลขที่ |
| sale_type | sale_type_enum | NO | 'sena' | ประเภทการขาย: sena/resale/lease |
| warranty_version_id | UUID | NO | - | FK → warranty_versions(id) |
| transfer_date | DATE | YES | - | วันโอนกรรมสิทธิ์ |
| move_in_date | DATE | YES | - | วันเข้าอยู่ |
| lease_start_date | DATE | YES | - | วันเริ่มสัญญาเช่า |
| lease_end_date | DATE | YES | - | วันสิ้นสุดสัญญาเช่า |
| owner_name | VARCHAR | YES | - | ชื่อเจ้าของ |
| owner_contact | VARCHAR | YES | - | ช่องทางติดต่อเจ้าของ |
| notes | TEXT | YES | - | หมายเหตุ |
| is_active | BOOLEAN | NO | true | สถานะใช้งาน |
| created_at | TIMESTAMPTZ | NO | now() | วันที่สร้าง |
| updated_at | TIMESTAMPTZ | NO | now() | วันที่แก้ไขล่าสุด |

**FK:** projects(id), warranty_versions(id)

---

## PART 5: Coverage & Extension Tables

### 5.1 unit_warranty_coverages
> ความคุ้มครองรับประกันของแต่ละยูนิต — คำนวณวันหมดอายุ, สถานะ

| Column | Type | Nullable | Default | Description |
|--------|------|----------|---------|-------------|
| id | UUID | NO | gen_random_uuid() | PK |
| unit_id | UUID | NO | - | FK → units(id) |
| warranty_type_id | UUID | NO | - | FK → warranty_types(id) |
| policy_rule_id | UUID | YES | - | FK → warranty_policy_rules(id) |
| base_date | DATE | NO | - | วันเริ่มนับ |
| base_date_type_id | UUID | NO | - | FK → base_date_types(id) |
| duration_value | NUMERIC | NO | - | จำนวนระยะเวลา |
| duration_unit | duration_unit_enum | NO | - | หน่วย: year/month/day |
| expiry_date | DATE | NO | - | วันหมดอายุ |
| extended_expiry_date | DATE | YES | - | วันหมดอายุหลังขยาย (ถ้ามี) |
| condition_matched | VARCHAR | YES | - | เงื่อนไขที่ match (ถ้ามี) |
| days_remaining | INTEGER | YES | - | จำนวนวันคงเหลือ (computed) |
| warranty_status | VARCHAR | YES | - | สถานะ: active/expired/extended |
| notes | TEXT | YES | - | หมายเหตุ |
| computed_at | TIMESTAMPTZ | NO | now() | วันที่คำนวณล่าสุด |
| created_at | TIMESTAMPTZ | NO | now() | วันที่สร้าง |
| updated_at | TIMESTAMPTZ | NO | now() | วันที่แก้ไขล่าสุด |

**FK:** units(id), warranty_types(id), warranty_policy_rules(id), base_date_types(id)

---

### 5.2 project_common_area_coverages
> ความคุ้มครองรับประกันพื้นที่ส่วนกลางของโครงการ

| Column | Type | Nullable | Default | Description |
|--------|------|----------|---------|-------------|
| id | UUID | NO | gen_random_uuid() | PK |
| project_id | UUID | NO | - | FK → projects(id) |
| warranty_type_id | UUID | NO | - | FK → warranty_types(id) |
| base_date | DATE | NO | - | วันเริ่มนับ |
| duration_value | NUMERIC | NO | - | จำนวนระยะเวลา |
| duration_unit | duration_unit_enum | NO | 'year' | หน่วย: year/month/day |
| expiry_date | DATE | NO | - | วันหมดอายุ |
| extended_expiry_date | DATE | YES | - | วันหมดอายุหลังขยาย |
| notes | TEXT | YES | - | หมายเหตุ |
| created_at | TIMESTAMPTZ | NO | now() | วันที่สร้าง |
| updated_at | TIMESTAMPTZ | NO | now() | วันที่แก้ไขล่าสุด |

**FK:** projects(id), warranty_types(id)

---

### 5.3 warranty_extensions
> คำขอขยายระยะเวลาประกัน — มีขั้นตอนอนุมัติ

| Column | Type | Nullable | Default | Description |
|--------|------|----------|---------|-------------|
| id | UUID | NO | gen_random_uuid() | PK |
| unit_id | UUID | NO | - | FK → units(id) |
| warranty_type_id | UUID | YES | - | FK → warranty_types(id) |
| extension_type | extension_type_enum | NO | - | ประเภทการขยาย: delay/defect/goodwill/other |
| original_expiry_date | DATE | NO | - | วันหมดอายุเดิม |
| new_expiry_date | DATE | YES | - | วันหมดอายุใหม่ |
| reason | TEXT | NO | - | เหตุผลในการขอขยาย |
| status | extension_status_enum | NO | 'pending' | สถานะ: pending/approved/rejected |
| approved_by | VARCHAR | YES | - | ผู้อนุมัติ |
| approved_at | TIMESTAMPTZ | YES | - | วันที่อนุมัติ |
| notes | TEXT | YES | - | หมายเหตุ |
| created_at | TIMESTAMPTZ | NO | now() | วันที่สร้าง |
| updated_at | TIMESTAMPTZ | NO | now() | วันที่แก้ไขล่าสุด |

**FK:** units(id), warranty_types(id)

---

## PART 6: System Table

### 6.1 audit_log
> บันทึกการเปลี่ยนแปลงทุก table — เก็บ old/new data เป็น JSONB

| Column | Type | Nullable | Default | Description |
|--------|------|----------|---------|-------------|
| id | UUID | NO | gen_random_uuid() | PK |
| table_name | VARCHAR | NO | - | ชื่อ table ที่เปลี่ยนแปลง |
| record_id | UUID | NO | - | ID ของ record ที่เปลี่ยนแปลง |
| action | VARCHAR | NO | - | การกระทำ: INSERT/UPDATE/DELETE |
| old_data | JSONB | YES | - | ข้อมูลเดิม (ก่อนเปลี่ยน) |
| new_data | JSONB | YES | - | ข้อมูลใหม่ (หลังเปลี่ยน) |
| changed_by | VARCHAR | YES | - | ผู้เปลี่ยนแปลง |
| changed_at | TIMESTAMPTZ | NO | now() | วันที่เปลี่ยนแปลง |

**FK:** ไม่มี (generic log — ไม่ผูกกับ table ใดโดยเฉพาะ)

---

## Entity Relationship Diagram (Text)

```
── 6 กลุ่มหลัก ──────────────────────────────────────────────────
product (SENA/LivNex/RentNex) × property_types (บ้าน/คอนโด) × asset_scopes
    └──→ main_categories (6 กลุ่ม: SENA-บ้าน, SENA-คอนโด,
    │                              LivNex-บ้าน, LivNex-คอนโด,
    │                              RentNex-บ้าน, RentNex-คอนโด)
    │
    └──→ subcategories [เลือก policy_version ก่อน → ผูก warranty_type]
         │   ├── warranty_version_id FK → warranty_versions
         │   └── warranty_type_id  FK → warranty_types
         └──→ issue_symptoms

warranty_versions ──→ warranty_policy_rules ──→ warranty_policy_conditions
    ↑ (ล็อก version ณ วันโอน)
    │
product ──→ projects (product_id บอกว่าเป็น SENA/LivNex/RentNex)
    └──→ property_types
    │
projects ──→ units [warranty_version_id ล็อก version]
    │           └──→ unit_warranty_coverages
    │           └──→ warranty_extensions
    │
    └──→ project_common_area_coverages

audit_log (standalone — logs ทุก table)
```

---

## Users & Permissions

| Username | Role | Permissions |
|----------|------|-------------|
| root | Super Admin | SUPERUSER — สิทธิ์เต็ม |
| warranty01 | App Connection | SELECT, INSERT, UPDATE, DELETE on all tables |

---

*Generated: 22 April 2026*
