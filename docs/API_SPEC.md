# Warranty Status API Specification

## Overview

API สำหรับดึงข้อมูลสถานะการรับประกันของยูนิต/ห้องในโครงการ SENA, LivNex, RentNex

- **Base URL:** `https://<YOUR_DOMAIN>` (หรือ `http://localhost:8000` สำหรับ local dev)
- **Protocol:** REST (HTTP GET)
- **Authentication:** ไม่ต้อง (API server ใช้ Service Role Key เชื่อมต่อ Supabase เอง)
- **Response Format:** JSON

---

## Endpoints

| Method | Path               | Description                              |
|--------|--------------------|------------------------------------------|
| GET    | `/`                | ข้อมูลทั่วไปของ API                        |
| GET    | `/warranty-status` | ดึงข้อมูลสถานะประกัน                       |
| GET    | `/projects`        cd api && uvicorn main:app --host 0.0.0.0 --port 8000| ดึงรายชื่อโครงการทั้งหมด                     |
| GET    | `/health`          | Health check                             |
| GET    | `/docs`            | Swagger UI (Interactive API Docs)        |
| GET    | `/redoc`           | ReDoc API Docs                           |

---

## 1. GET /warranty-status

ดึงข้อมูลสถานะประกัน — รองรับ 3 รูปแบบ

### Query Parameters

| Parameter     | Type   | Required | Description                                  |
|---------------|--------|----------|----------------------------------------------|
| `project_id`  | int    | ❌        | กรองตาม Project ID                            |
| `unit_number` | string | ❌        | กรองตาม Unit Number (ต้องส่ง project_id ด้วย)   |

### รูปแบบที่ 1: ดึงทั้งหมด (All Projects & Units)

```http
GET /warranty-status
```

ไม่ส่ง parameter ใดๆ → ได้ข้อมูลทุกโครงการ ทุกยูนิต

### รูปแบบที่ 2: ดึงรายโครงการ (By Project)

```http
GET /warranty-status?project_id=1
```

### รูปแบบที่ 3: ดึงรายห้อง/ยูนิต (By Unit)

```http
GET /warranty-status?project_id=1&unit_number=59/101
```

> ⚠️ **ต้องส่ง `project_id` เสมอเมื่อระบุ `unit_number`** — ไม่งั้นจะได้ HTTP 400

### Success Response (HTTP 200)

Response เป็น **flat array** — 1 object = 1 warranty ของ 1 ยูนิต

```json
[
  {
    "project_code": "SENA-PV",
    "name_en": "SENA Park Ville Bangna [MOCKUP]",
    "name_th": "เสนา พาร์ค วิลล์ บางนา",
    "unit_number": "59/101",
    "sale_type": "sena",
    "property_type": "บ้าน",
    "transfer_date": "2024-09-15",
    "move_in_date": null,
    "base_date": "2024-09-15",
    "owner_name": "สมชาย ใจดี",
    "owner_contact": "081-234-5678",
    "warranty_type": "โครงสร้าง",
    "warranty_status": "active",
    "expiry_date": "2029-09-15",
    "days_remaining": 1279
  },
  {
    "project_code": "SENA-PV",
    "name_en": "SENA Park Ville Bangna [MOCKUP]",
    "name_th": "เสนา พาร์ค วิลล์ บางนา",
    "unit_number": "59/101",
    "sale_type": "sena",
    "property_type": "บ้าน",
    "transfer_date": "2024-09-15",
    "move_in_date": null,
    "base_date": "2024-09-15",
    "owner_name": "สมชาย ใจดี",
    "owner_contact": "081-234-5678",
    "warranty_type": "สถาปัตย์",
    "warranty_status": "expired",
    "expiry_date": "2025-09-15",
    "days_remaining": -182
  }
]
```

---

## 2. GET /projects

ดึงรายชื่อโครงการทั้งหมด (สำหรับ lookup `project_id`)

```http
GET /projects
```

### Response

```json
{
  "success": true,
  "total": 6,
  "data": [
    {
      "project_id": 1,
      "project_code": "SENA-PV",
      "project_name": "เสนา พาร์ค วิลล์ บางนา",
      "project_name_en": "SENA Park Ville Bangna [MOCKUP]",
      "product": "SENA",
      "property_type": "บ้าน"
    }
  ]
}
```

---

## 3. GET /health

Health check — ตรวจสอบว่า API ทำงานและเชื่อมต่อ DB ได้

```http
GET /health
```

### Response

```json
{
  "status": "healthy",
  "database": "connected"
}
```

---

## Data Dictionary

> Response เป็น flat array — **1 object = 1 warranty ของ 1 ยูนิต**

| Field             | Type         | Description                                             |
|-------------------|--------------|---------------------------------------------------------|
| `project_code`    | string       | รหัสโครงการ (e.g. `SENA-PV`)                             |
| `name_en`         | string       | ชื่อโครงการ (ภาษาอังกฤษ)                                  |
| `name_th`         | string       | ชื่อโครงการ (ภาษาไทย)                                    |
| `unit_number`     | string       | เลขที่ยูนิต/ห้อง                                          |
| `sale_type`       | string       | `sena`, `livnex`, `rentnex`                             |
| `property_type`   | string       | ประเภท: `บ้าน`, `คอนโด`                                  |
| `transfer_date`   | date\|null   | วันโอนกรรมสิทธิ์ (SENA เท่านั้น)                          |
| `move_in_date`    | date\|null   | วันเข้าอยู่ (LivNex, RentNex)                             |
| `base_date`       | date         | วันเริ่มนับประกัน                                         |
| `owner_name`      | string\|null | ชื่อเจ้าของ/ผู้เช่า                                       |
| `owner_contact`   | string\|null | ข้อมูลติดต่อ                                              |
| `warranty_type`   | string       | ชื่อประเภทประกัน (e.g. `โครงสร้าง`, `สถาปัตย์`)             |
| `warranty_status` | string       | `active` = ยังอยู่ในประกัน, `expired` = หมดประกัน          |
| `expiry_date`     | date         | วันหมดประกัน (ถ้ามีการขยาย จะเป็นวันที่ขยายแล้ว)             |
| `days_remaining`  | int          | จำนวนวันที่เหลือ (ติดลบ = หมดแล้ว)                         |

### Warranty Type Codes

| Code                | ชื่อ (ไทย)                           |
|---------------------|--------------------------------------|
| `STRUCTURE`         | โครงสร้าง                             |
| `ARCHITECTURE`      | สถาปัตย์                              |
| `ARCHITECTURE_DECO` | สถาปัตยกรรม                           |
| `FIXTURE`           | ส่วนควบ                               |
| `FIXTURE_ESSENTIAL` | ส่วนควบที่กระทบต่อการอาศัย              |
| `EQUIPMENT_FIXTURE` | อุปกรณ์และส่วนควบ                      |
| `COMMON_EQUIPMENT`  | อุปกรณ์ในส่วนที่เป็นทรัพย์ส่วนกลาง       |
| `FREEBIE`           | ของแถม                                |
| `CONSUMABLE`        | วัสดุสิ้นเปลือง(งานอื่น ๆ)               |

---

## Date Rules ตาม Product

| Product    | วันเริ่มนับประกัน      | วันที่ต้องกรอก                                   |
|------------|----------------------|------------------------------------------------|
| **SENA**   | `transfer_date`      | transfer_date                                  |
| **LivNex** | `move_in_date`       | move_in_date                                   |
| **RentNex**| `lease_start_date`   | move_in_date, lease_start_date, lease_end_date |

---

## Project ID Reference

| project_id | project_code | ชื่อโครงการ                  | Product  | ประเภท |
|------------|-------------|------------------------------|----------|--------|
| 1          | SENA-PV     | เสนา พาร์ค วิลล์ บางนา        | SENA     | บ้าน   |
| 2          | SENA-KB     | เสนา คิทท์ บางนา              | SENA     | คอนโด  |
| 3          | LNX-TR      | ลิฟเน็กซ์ ทาวน์ รังสิต         | LivNex   | บ้าน   |
| 4          | LNX-PP      | ลิฟเน็กซ์ เพลส ปิ่นเกล้า       | LivNex   | คอนโด  |
| 5          | RNX-HL      | เรนท์เน็กซ์ โฮม ลาดพร้าว       | RentNex  | บ้าน   |
| 6          | RNX-SR      | เรนท์เน็กซ์ สวีท รัชดา         | RentNex  | คอนโด  |

---

## Code Examples

### cURL

```bash
# ดึงทั้งหมด
curl -s https://<YOUR_DOMAIN>/warranty-status

# ดึงรายโครงการ
curl -s "https://<YOUR_DOMAIN>/warranty-status?project_id=1"

# ดึงรายห้อง
curl -s "https://<YOUR_DOMAIN>/warranty-status?project_id=1&unit_number=59/101"

# ดึง project list
curl -s https://<YOUR_DOMAIN>/projects
```

### Python

```python
import requests

BASE = "https://<YOUR_DOMAIN>"

# ดึงทั้งหมด
response = requests.get(f"{BASE}/warranty-status")
data = response.json()

# ดึงรายโครงการ
response = requests.get(f"{BASE}/warranty-status", params={"project_id": 1})

# ดึงรายห้อง
response = requests.get(f"{BASE}/warranty-status", params={
    "project_id": 1,
    "unit_number": "59/101"
})

# ดึง project list
response = requests.get(f"{BASE}/projects")
```

### JavaScript (fetch)

```javascript
const BASE = "https://<YOUR_DOMAIN>";

// ดึงทั้งหมด
const res = await fetch(`${BASE}/warranty-status`);
const data = await res.json();

// ดึงรายโครงการ
const res2 = await fetch(`${BASE}/warranty-status?project_id=1`);

// ดึงรายห้อง
const res3 = await fetch(
  `${BASE}/warranty-status?project_id=1&unit_number=59/101`
);

// ดึง project list
const res4 = await fetch(`${BASE}/projects`);
```

---

## Error Responses

| HTTP Status | Meaning                                     | Example Response                                           |
|-------------|---------------------------------------------|------------------------------------------------------------|
| 200         | สำเร็จ                                       | (ดู Response Format ด้านบน)                                 |
| 400         | Bad Request — ส่ง unit_number โดยไม่มี project_id | `{"detail":"ต้องระบุ project_id เมื่อระบุ unit_number"}`      |
| 500         | Internal Server Error                       | `{"detail":"..."}`                                          |
| 503         | Database ไม่สามารถเชื่อมต่อได้                  | `{"detail":"Database unreachable"}`                          |

> **หมายเหตุ:** ถ้าไม่พบข้อมูล (เช่น project_id ไม่มีจริง) จะ return `data: []` และ `total_projects: 0` — ไม่ใช่ error

---

## Deployment

### Local Development

```bash
cd api
cp .env.example .env        # แก้ไข SUPABASE_URL & SUPABASE_SERVICE_KEY
pip install -r requirements.txt
uvicorn main:app --host 0.0.0.0 --port 8000 --reload
```

### Docker

```bash
cd api
docker build -t warranty-api .
docker run -p 8000:8000 --env-file .env warranty-api
```

### Environment Variables

| Variable              | Description                          |
|-----------------------|--------------------------------------|
| `SUPABASE_URL`        | Supabase project URL                 |
| `SUPABASE_SERVICE_KEY`| Supabase service_role key            |

### Interactive API Docs

เปิด browser ไปที่ `http://localhost:8000/docs` เพื่อดู Swagger UI — ลองเรียก API ได้เลย
