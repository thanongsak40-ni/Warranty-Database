# Warranty Database — Entity Relationship Diagram

> ระบบฐานข้อมูลรับประกันงานก่อสร้าง วัสดุ อุปกรณ์  
> สำหรับแบรนด์ SENA · LivNex · RentNex (บ้าน + คอนโด + ส่วนกลาง)  
> แบ่งเป็น **6 กลุ่มประกัน**: SENA-บ้าน, SENA-คอนโด, LivNex-บ้าน, LivNex-คอนโด, RentNex-บ้าน, RentNex-คอนโด

---

## ER Diagram (Mermaid)

```mermaid
erDiagram

    %% ========================  MASTER DATA  ========================

    product {
        uuid id PK
        varchar name_th "SENA / LivNex / RentNex"
        varchar name_en
        text[]  unit_warranty_type_codes
        text[]  common_warranty_type_codes
        boolean is_active
    }

    property_types {
        uuid id PK
        varchar name_th "บ้าน / คอนโด"
        varchar name_en
    }

    asset_scopes {
        uuid id PK
        varchar name_en "UNIT / COMMON_AREA"
        varchar name_th
    }

    warranty_types {
        uuid id PK
        varchar code UK
        varchar name_th "โครงสร้าง สถาปัตย์ ส่วนควบ ฯลฯ"
        boolean in_unit
        boolean in_common_area
        int     display_order
    }

    base_date_types {
        uuid id PK
        varchar name_en "TRANSFER / MOVE_IN / LEASE_START"
        varchar name_th
    }

    %% ==================  CATEGORY HIERARCHY  ====================
    %% 6 กลุ่ม = product × property_type × asset_scope
    %% subcategory ต้องเลือก policy_version ก่อน แล้วค่อยผูก warranty_type

    main_categories {
        uuid id PK
        uuid product_id         FK "SENA / LivNex / RentNex"
        uuid property_type_id   FK "บ้าน / คอนโด"
        uuid asset_scope_id     FK "UNIT / COMMON_AREA"
        varchar name_th         UK "ชื่อหมวดหมู่หลักบนแอป"
        int     display_order
    }

    subcategories {
        uuid id PK
        uuid main_category_id   FK
        uuid warranty_version_id  FK "เลือก version ก่อนเสมอ"
        uuid warranty_type_id   FK "ผูกหลังเลือก version แล้ว"
        varchar name_th         "หมวดหมู่ย่อยบนแอป"
        int     display_order
    }

    issue_symptoms {
        uuid id PK
        uuid subcategory_id FK
        varchar name_th "อาการ/ปัญหาบนแอป"
        boolean is_other  "อื่นๆ โปรดระบุ"
    }

    product          ||--o{ main_categories    : "แบรนด์"
    property_types   ||--o{ main_categories    : "ประเภทอสังหา"
    asset_scopes     ||--o{ main_categories    : "ขอบเขต"
    main_categories  ||--o{ subcategories      : "มี"
    subcategories    ||--o{ issue_symptoms     : "มี"

    %% ==================  POLICY VERSIONING  =====================

    warranty_versions {
        uuid id PK
        varchar version_code UK "V1, V2 ..."
        varchar name
        date    effective_date
        enum    status "draft / active / expired / archived"
        varchar approved_by
    }

    warranty_policy_rules {
        uuid id PK
        uuid warranty_version_id  FK
        uuid brand_id           "FK → product"
        uuid property_type_id   FK
        uuid asset_scope_id     FK
        uuid subcategory_id     FK
        uuid issue_symptom_id   FK
        uuid warranty_type_id   FK
        numeric duration_value
        enum    duration_unit   "day / month / year"
        uuid    base_date_type_id FK
        varchar condition_group "NULL / within_1yr / after_1yr"
        boolean is_urgent
        int     sla_days
    }

    warranty_policy_conditions {
        uuid id PK
        uuid warranty_version_id  FK
        uuid brand_id           "FK → product"
        uuid property_type_id   FK
        varchar condition_group
        varchar condition_label
        jsonb   condition_expression
        int     evaluation_order
    }

    warranty_versions ||--o{ warranty_policy_rules      : "version มีกฎหลายข้อ"
    warranty_versions ||--o{ warranty_policy_conditions : "version มีเงื่อนไข"
    warranty_versions ||--o{ subcategories              : "subcategory ล็อก version"
    warranty_types           ||--o{ subcategories              : "warranty type ของ subcategory"
    property_types           ||--o{ warranty_policy_rules      : "ประเภทอสังหา"
    asset_scopes             ||--o{ warranty_policy_rules      : "ขอบเขต"
    issue_symptoms           ||--o{ warranty_policy_rules      : "อาการ"
    warranty_types           ||--o{ warranty_policy_rules      : "ประเภทประกัน"
    base_date_types          ||--o{ warranty_policy_rules      : "นับจาก"
    property_types           ||--o{ warranty_policy_conditions : "ประเภทอสังหา"

    %% ==================  PROJECTS & UNITS  ======================

    projects {
        uuid id PK
        uuid product_id         FK "แบรนด์ของโครงการ"
        uuid property_type_id   FK "บ้าน / คอนโด"
        varchar project_code    UK
        varchar name_th         "ชื่อโครงการ"
        date    building_registration_date "วันจดทะเบียนอาคารชุด"
    }

    units {
        uuid id PK
        uuid project_id         FK
        varchar unit_number
        enum    sale_type        "sena / resale / lease"
        uuid    warranty_version_id FK "ล็อก version ณ วันโอน"
        date    transfer_date    "วันโอน (SENA)"
        date    move_in_date     "วันเข้าอยู่ (LivNex)"
        date    lease_start_date "วันเริ่มเช่า (RentNex)"
        date    lease_end_date
        varchar owner_name
    }

    product          ||--o{ projects : "แบรนด์"
    property_types   ||--o{ projects : "ประเภท"
    projects         ||--o{ units    : "มียูนิต"
    warranty_versions ||--o{ units : "ล็อก version"

    %% ===============  WARRANTY COVERAGE (Computed)  =============

    unit_warranty_coverages {
        uuid id PK
        uuid unit_id            FK
        uuid warranty_type_id   FK
        uuid policy_rule_id     FK
        date base_date          "วันเริ่มนับ"
        uuid base_date_type_id  FK
        numeric duration_value
        enum    duration_unit
        date    expiry_date     "วันหมดประกัน"
        date    extended_expiry_date "หลังขยาย"
        varchar condition_matched
    }

    project_common_area_coverages {
        uuid id PK
        uuid project_id         FK
        uuid warranty_type_id   FK
        date base_date
        numeric duration_value
        enum    duration_unit
        date    expiry_date
        date    extended_expiry_date
    }

    units                 ||--o{ unit_warranty_coverages          : "สิทธิประกัน"
    warranty_types        ||--o{ unit_warranty_coverages          : "ประเภท"
    warranty_policy_rules ||--o{ unit_warranty_coverages          : "คำนวณจากกฎ"
    base_date_types       ||--o{ unit_warranty_coverages          : "นับจาก"
    projects              ||--o{ project_common_area_coverages    : "ส่วนกลาง"
    warranty_types        ||--o{ project_common_area_coverages    : "ประเภท"

    %% ===============  EXTENSIONS  ===============================

    warranty_extensions {
        uuid id PK
        uuid unit_id            FK
        uuid warranty_type_id   FK "NULL = ทุกประเภท"
        enum extension_type     "delay / defect / goodwill / other"
        date original_expiry_date
        date new_expiry_date    "goodwill = NULL"
        text reason
        enum status             "pending / approved / rejected"
        varchar approved_by
    }

    units          ||--o{ warranty_extensions : "ขยาย/goodwill"
    warranty_types ||--o{ warranty_extensions : "ประเภท"

    %% ===============  AUDIT LOG  ================================

    audit_log {
        uuid id PK
        varchar table_name
        uuid    record_id
        varchar action "INSERT / UPDATE / DELETE"
        jsonb   old_data
        jsonb   new_data
        varchar changed_by
        timestamptz changed_at
    }
```

---

## คำอธิบายกลุ่มตาราง

### 1. Master Data (ข้อมูลหลัก)

| ตาราง | หน้าที่ |
| --- | --- |
| `product` | แบรนด์: SENA, LivNex, RentNex |
| `property_types` | ประเภทอสังหา: บ้าน, คอนโด |
| `asset_scopes` | ขอบเขต: ยูนิต, ส่วนกลาง |
| `warranty_types` | ประเภทการรับประกัน (9 ประเภท) |
| `base_date_types` | วันเริ่มนับประกัน (3 แบบ) |

### 2. Category Hierarchy — 6 กลุ่ม

| ตาราง | หน้าที่ |
| --- | --- |
| `main_categories` | หมวดหมู่หลัก ผูก product × property_type × asset_scope → ได้ 6 กลุ่ม |
| `subcategories` | หมวดหมู่ย่อย — ต้องเลือก `warranty_version_id` ก่อน แล้วค่อยผูก `warranty_type_id` |
| `issue_symptoms` | อาการ/ปัญหา ภายใต้ subcategory |

### 3. Policy Versioning (เวอร์ชันกฎประกัน)

| ตาราง | หน้าที่ |
| --- | --- |
| `warranty_versions` | เวอร์ชัน เช่น V1 — ยูนิตล็อก version ตอนโอน, subcategory ผูก version |
| `warranty_policy_rules` | กฎประกัน: subcategory/อาการ → ประเภท + ระยะ + นับจาก |
| `warranty_policy_conditions` | เงื่อนไขพิเศษ (SENA คอนโด 2 ชุดกฎ) |

### 4. Projects & Units

| ตาราง | หน้าที่ |
| --- | --- |
| `projects` | โครงการ + **product_id** (บอกว่า SENA/LivNex/RentNex) + property_type |
| `units` | ยูนิต + วันโอน/เข้าอยู่/เช่า + policy_version ที่ล็อกไว้ |

### 5. Warranty Coverage (Computed)

| ตาราง | หน้าที่ |
| --- | --- |
| `unit_warranty_coverages` | สิทธิประกันจริงต่อยูนิต (คำนวณจาก policy + วัน) |
| `project_common_area_coverages` | สิทธิประกันส่วนกลางต่อโครงการ |
| `warranty_extensions` | ขยายระยะประกัน / goodwill ซ่อมครั้งเดียว |

### 6. Audit

| ตาราง | หน้าที่ |
| --- | --- |
| `audit_log` | บันทึกทุกการเปลี่ยนแปลง (table/record/old/new) |

---

## Business Rules ที่ฝังในโครงสร้าง

| # | กฎ | การรองรับในฐานข้อมูล |
| --- | --- | --- |
| 1 | **6 กลุ่มประกัน** | `main_categories` UNIQUE (product, property_type, asset_scope, name) |
| 2 | **เลือก version ก่อนผูก warranty_type** | `subcategories.warranty_version_id` FK บังคับ ก่อน `warranty_type_id` |
| 3 | **Project รู้ว่าเป็นแบรนด์ไหน** | `projects.product_id` FK → product |
| 4 | **Policy version ล็อกตอนโอน** | `units.warranty_version_id` FK → ยูนิตเดิมไม่เปลี่ยน |
| 5 | **SENA คอนโดมี 2 ชุดกฎ** | `condition_group` + `warranty_policy_conditions` |
| 6 | **Date rule ต่างกันตาม Product** | SENA=transfer, LivNex=move_in, RentNex=lease_start |

---

## Data Flow

```text
ตั้งค่า 6 กลุ่ม
    │
    ├── 1. สร้าง warranty_versions (V1)
    │
    ├── 2. สร้าง main_categories (product × property_type × scope)
    │
    ├── 3. สร้าง subcategories
    │       → เลือก warranty_version_id ก่อน
    │       → แล้วกำหนด warranty_type_id
    │
    └── 4. สร้าง warranty_policy_rules (กฎระยะเวลา + SLA)

เมื่อโอนยูนิตใหม่
    │
    ▼
fn_generate_unit_coverages(unit_id)
    → คำนวณวันหมดประกันต่อยูนิตต่อประเภท
    → INSERT unit_warranty_coverages

เมื่อลูกบ้านแจ้งซ่อม
    │
    ▼
fn_check_warranty_coverage(unit, symptom)
    → return 'in_warranty' / 'extended' / 'goodwill' / 'out_of_warranty'
```
