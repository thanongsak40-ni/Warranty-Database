# Database Tables Reference

ระบบฐานข้อมูลประกันคุณภาพ (Warranty Database)  
**Total: 18 Tables** | Engine: PostgreSQL (Supabase)

---

## โครงสร้าง 6 กลุ่มประกัน

ระบบแบ่งหมวดหมู่แจ้งซ่อมออกเป็น **6 กลุ่มหลัก** ตาม Product × Property Type:

| กลุ่ม | Product | ประเภทอสังหา |
| ----- | ------- | ----------- |
| 1 | SENA | บ้าน |
| 2 | SENA | คอนโด |
| 3 | LivNex | บ้าน |
| 4 | LivNex | คอนโด |
| 5 | RentNex | บ้าน |
| 6 | RentNex | คอนโด |

แต่ละกลุ่มมีหมวดหมู่แจ้งซ่อม (`main_categories`) และหมวดหมู่ย่อย (`subcategories`) ของตนเอง  
**หมวดหมู่ย่อย** ต้องผูกกับ `policy_version` ก่อน แล้วค่อยผูกกับ `warranty_type`

---

## กลุ่ม 1 — Master / Config (ข้อมูลพื้นฐาน)

ข้อมูลอ้างอิงที่ไม่ค่อยเปลี่ยนแปลง ใช้ผูกกับ table อื่น

| Table | หน้าที่ | ตัวอย่างข้อมูล |
|-------|---------|---------------|
| `asset_scopes` | ประเภทของทรัพย์สิน | `UNIT` (ห้องชุด/บ้าน), `COMMON_AREA` (ส่วนกลาง) |
| `property_types` | ประเภทอสังหาริมทรัพย์ | บ้าน, คอนโด |
| `product` | แบรนด์สินค้า | SENA, LivNex, RentNex |
| `base_date_types` | ประเภทวันที่ใช้นับอายุประกัน | วันโอนกรรมสิทธิ์, วันเข้าอยู่, วันเริ่มเช่า |
| `warranty_types` | ประเภทของประกัน | `STRUCTURE`, `ARCHITECTURE`, `FIXTURE`, `FIXTURE_ESSENTIAL`, `FREEBIE`, `CONSUMABLE` (UNIT) / `ARCHITECTURE_DECO`, `EQUIPMENT_FIXTURE`, `COMMON_EQUIPMENT` (COMMON_AREA) |

---

## กลุ่ม 2 — Policy / Rules (นโยบายประกัน)

กำหนดว่า subcategory ไหน ได้ประกันกี่ปี ภายใต้เงื่อนไขอะไร

| Table | หน้าที่ | ตัวอย่างข้อมูล |
|-------|---------|---------------|
| `warranty_versions` | เวอร์ชันของนโยบายประกัน | V1 (active) |
| `warranty_policy_rules` | กฎประกันต่อ subcategory | ฝ้าเพดาน → ARCHITECTURE → 2 ปี |
| `warranty_policy_conditions` | เงื่อนไขพิเศษของกฎแต่ละข้อ | SENA คอนโด → 2 ชุดกฎตามระยะห่างวันโอน-วันจดทะเบียน |

---

## กลุ่ม 3 — Category / Symptom (หมวดหมู่และอาการ)

โครงสร้างลำดับชั้นสำหรับจำแนกประเภทงาน แยกตาม 6 กลุ่มประกัน

| Table | หน้าที่ | ตัวอย่างข้อมูล |
|-------|---------|---------------|
| `main_categories` | หมวดหมู่หลัก ผูกกับ `product` × `property_type` × `asset_scope` | โครงสร้าง, ระบบไฟฟ้า (ต่างกันตาม SENA-บ้าน / LivNex-คอนโด ฯลฯ) |
| `subcategories` | หมวดหมู่ย่อย — **ต้องผูก `warranty_version_id` ก่อน แล้วค่อยผูก `warranty_type_id`** | ฝ้าเพดาน (V1 → ARCHITECTURE), ชักโครก (V1 → FIXTURE) |
| `issue_symptoms` | อาการที่พบได้ในแต่ละ subcategory | ฝ้าเพดานแตกร้าว, ประตูปิดไม่สนิท, น้ำรั่ว |

---

## กลุ่ม 4 — Project / Unit (โครงการและยูนิต)

ข้อมูลหลักของโครงการและห้อง/บ้านแต่ละยูนิต

| Table | หน้าที่ | ตัวอย่างข้อมูล |
|-------|---------|---------------|
| `projects` | โครงการอสังหา — **มี `product_id`** ระบุว่าเป็น SENA/LivNex/RentNex | SENA-PV (SENA-บ้าน), LNX-PP (LivNex-คอนโด) |
| `units` | ห้อง/บ้านแต่ละยูนิต — ล็อก `warranty_version_id` ณ วันโอน | SENA-PV-59/101, LNX-PP-A201 พร้อมวันโอน/เข้าอยู่/เช่า |

---

## กลุ่ม 5 — Coverage / Warranty Status (สถานะประกัน)

ข้อมูลสถานะประกันจริงของแต่ละยูนิตและส่วนกลาง

| Table | หน้าที่ | ตัวอย่างข้อมูล |
|-------|---------|---------------|
| `unit_warranty_coverages` | สถานะประกันของแต่ละ Unit ต่อ warranty_type | A201 → ARCHITECTURE → expiry 2026-09-01 → `active` |
| `project_common_area_coverages` | สถานะประกันส่วนกลางต่อโครงการ | SENA-PV → ARCHITECTURE_DECO → expiry 2028-03-15 |
| `warranty_extensions` | การต่ออายุประกัน | Unit X → ต่อเพิ่ม 1 ปี เนื่องจากซ่อมไม่แล้วเสร็จภายในกำหนด |

---

## กลุ่ม 6 — System (ระบบ)

| Table | หน้าที่ | ตัวอย่างข้อมูล |
|-------|---------|---------------|
| `audit_log` | บันทึกการเปลี่ยนแปลงทุกรายการ | ใคร แก้อะไร เมื่อไหร่ ค่าก่อน/หลัง |

---

## ความสัมพันธ์หลัก (ERD สรุป)

```
product × property_types × asset_scopes
    └──→ main_categories (6 กลุ่ม)
              └──→ subcategories
                    ├── warranty_version_id → warranty_versions  ← ต้องเลือกก่อน
                    ├── warranty_type_id  → warranty_types             ← ผูกหลังเลือก version
                    └──→ issue_symptoms

warranty_versions ──→ warranty_policy_rules ──→ warranty_policy_conditions

product
    └──→ projects (product_id + property_type_id)
              └──→ units (ล็อก warranty_version_id)
                    ├──→ unit_warranty_coverages
                    └──→ warranty_extensions
              └──→ project_common_area_coverages
```

---

## Warranty Type — Scope Matrix

| Code | ชื่อ | UNIT | COMMON_AREA |
|------|------|:----:|:-----------:|
| `STRUCTURE` | โครงสร้าง | ✅ | ✅ |
| `ARCHITECTURE` | สถาปัตย์ | ✅ | ❌ |
| `ARCHITECTURE_DECO` | สถาปัตยกรรม (ส่วนกลาง) | ❌ | ✅ |
| `FIXTURE` | ส่วนควบ | ✅ | ❌ |
| `FIXTURE_ESSENTIAL` | ส่วนควบที่กระทบต่อการอาศัย | ✅ | ❌ |
| `EQUIPMENT_FIXTURE` | อุปกรณ์และส่วนควบ | ❌ | ✅ |
| `COMMON_EQUIPMENT` | อุปกรณ์ในส่วนที่เป็นทรัพย์ส่วนกลาง | ❌ | ✅ |
| `FREEBIE` | ของแถม | ✅ | ❌ |
| `CONSUMABLE` | วัสดุสิ้นเปลือง | ✅ | ❌ |

---

## Date Rules ตาม Product

| Product | วันเริ่มนับประกัน | หมายเหตุ |
| ------- | --------------- | ------- |
| **SENA** | `transfer_date` | บ้านและคอนโด ใช้วันโอนเสมอ |
| **LivNex** | `move_in_date` | บ้านและคอนโด ใช้วันเข้าอยู่ |
| **RentNex** | `lease_start_date` | บ้านและคอนโด ใช้วันเริ่มสัญญาเช่า |

---

*Last updated: เมษายน 2569*
