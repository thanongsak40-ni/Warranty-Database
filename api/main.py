"""
Warranty Status API — SENA / LivNex / RentNex
FastAPI server ที่ดึงข้อมูลสถานะประกันจาก Supabase
"""

import os
import smtplib
import secrets
from typing import Optional, List
from datetime import date, datetime, timezone
from email.mime.multipart import MIMEMultipart
from email.mime.text import MIMEText

from fastapi import FastAPI, HTTPException, Query, Request
from fastapi.middleware.cors import CORSMiddleware
from fastapi.responses import HTMLResponse
from pydantic import BaseModel
from supabase import create_client, Client
from dotenv import load_dotenv

load_dotenv()

# ─── Config ──────────────────────────────────────────────────
SUPABASE_URL = os.environ["SUPABASE_URL"]
SUPABASE_KEY = os.environ["SUPABASE_SERVICE_KEY"]

supabase: Client = create_client(SUPABASE_URL, SUPABASE_KEY)

# ─── SMTP Config ─────────────────────────────────────────────
SMTP_HOST     = os.environ.get("SMTP_HOST",     "smtp.sena.co.th")
SMTP_PORT     = int(os.environ.get("SMTP_PORT", "587"))
SMTP_USERNAME = os.environ.get("SMTP_USERNAME", "pridesena@sena.co.th")
SMTP_PASSWORD = os.environ.get("SMTP_PASSWORD", "")
SMTP_FROM     = os.environ.get("SMTP_FROM",     "info@sena.co.th")
API_BASE_URL  = os.environ.get("API_BASE_URL",  "http://localhost:8001")

# base_date field ต่อ sale_type (สำหรับ auto-assign warranty version)
_BASE_DATE_FIELD = {
    "sena":    "transfer_date",
    "livnex":  "move_in_date",
    "rentnex": "lease_start_date",
}

# sale_type → product name_en (brand lives at unit level via sale_type)
_SALE_TYPE_TO_BRAND = {
    "sena":    "SENA",
    "livnex":  "LivNex",
    "rentnex": "RentNex",
}


def _send_smtp_email(to_list: list, subject: str, html: str) -> bool:
    """ส่งอีเมลผ่าน SMTP SENA — returns True ถ้าสำเร็จ, False ถ้า fail (non-blocking)"""
    if not SMTP_PASSWORD:
        print("[EMAIL] SMTP_PASSWORD ไม่ได้ตั้งค่า — ข้าม")
        return False
    try:
        msg = MIMEMultipart("alternative")
        msg["Subject"] = subject
        msg["From"]    = SMTP_FROM
        msg["To"]      = ", ".join(to_list)
        msg.attach(MIMEText(html, "html", "utf-8"))
        with smtplib.SMTP(SMTP_HOST, SMTP_PORT, timeout=10) as srv:
            srv.starttls()
            srv.login(SMTP_USERNAME, SMTP_PASSWORD)
            srv.sendmail(SMTP_FROM, to_list, msg.as_string())
        return True
    except Exception as e:
        print(f"[EMAIL ERROR] {e}")
        return False


def _email_approval_request(unit_display: str, project_name: str,
                             original_expiry: str, new_expiry: str,
                             reason: str, requested_by: str,
                             approve_url: str, reject_url: str) -> str:
    return f"""<!DOCTYPE html><html lang="th"><head><meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1">
<title>คำขอขยายประกัน</title>
<style>body{{font-family:sans-serif;max-width:600px;margin:0 auto;padding:20px;background:#f9fafb}}
.card{{background:#fff;border-radius:10px;padding:28px;box-shadow:0 1px 6px rgba(0,0,0,.1)}}
h2{{color:#1e40af;margin:0 0 16px;font-size:1.1rem;border-bottom:2px solid #dbeafe;padding-bottom:10px}}
.row{{display:flex;padding:6px 0;border-bottom:1px solid #f0f0f0}}
.lbl{{width:180px;color:#6b7280;font-size:.875rem;flex-shrink:0}}.val{{font-weight:600;color:#111}}
.reason{{background:#fef9c3;border-left:4px solid #eab308;padding:12px 16px;border-radius:6px;margin:16px 0}}
.btns{{text-align:center;margin-top:24px}}
.btn{{display:inline-block;padding:12px 32px;border-radius:8px;text-decoration:none;font-weight:700;font-size:1rem;margin:0 8px}}
.approve{{background:#16a34a;color:#fff}}.reject{{background:#dc2626;color:#fff}}
.footer{{text-align:center;color:#9ca3af;font-size:.75rem;margin-top:24px}}</style></head>
<body><div class="card">
<h2>📋 คำขอขยายประกัน — รอการอนุมัติ</h2>
<div class="row"><span class="lbl">ห้อง/ยูนิต</span><span class="val">{unit_display}</span></div>
<div class="row"><span class="lbl">โครงการ</span><span class="val">{project_name}</span></div>
<div class="row"><span class="lbl">วันหมดประกันเดิม</span><span class="val">{original_expiry}</span></div>
<div class="row"><span class="lbl">วันหมดประกันใหม่</span><span class="val">{new_expiry}</span></div>
<div class="row"><span class="lbl">ผู้ขอ</span><span class="val">{requested_by}</span></div>
<div class="reason"><strong>เหตุผล:</strong> {reason}</div>
<div class="btns">
  <a href="{approve_url}" class="btn approve">✅ อนุมัติ</a>
  <a href="{reject_url}" class="btn reject">❌ ปฏิเสธ</a>
</div>
<div class="footer">ระบบ Warranty Management — SENA Group</div>
</div></body></html>"""


def _email_result(result: str, row: dict, reason: str = "") -> str:
    if result == "approved":
        color, icon, title = "#16a34a", "✅", "คำขอขยายประกันได้รับการอนุมัติ"
        detail = f"วันหมดประกันใหม่: <strong>{row.get('new_expiry_date', '-')}</strong>"
    else:
        color, icon, title = "#dc2626", "❌", "คำขอขยายประกันถูกปฏิเสธ"
        detail = f"เหตุผล: {reason or row.get('rejected_reason', 'ไม่ระบุ')}"
    return f"""<!DOCTYPE html><html lang="th"><head><meta charset="utf-8">
<style>body{{font-family:sans-serif;max-width:600px;margin:0 auto;padding:20px;background:#f9fafb}}
.card{{background:#fff;border-radius:10px;padding:28px;box-shadow:0 1px 6px rgba(0,0,0,.1);text-align:center}}
.icon{{font-size:3rem;margin-bottom:8px}}.title{{color:{color};font-size:1.2rem;font-weight:700;margin-bottom:8px}}
p{{color:#555}}.footer{{color:#9ca3af;font-size:.75rem;margin-top:24px}}</style></head>
<body><div class="card"><div class="icon">{icon}</div><div class="title">{title}</div>
<p>{detail}</p><p class="footer">ระบบ Warranty Management — SENA Group</p>
</div></body></html>"""


def _html_ok(title: str, message: str) -> str:
    return f"""<!DOCTYPE html><html lang="th"><head><meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1">
<title>{title}</title><style>body{{font-family:sans-serif;display:flex;justify-content:center;align-items:center;min-height:100vh;margin:0;background:#f9fafb}}
.card{{background:#fff;padding:2rem;border-radius:12px;box-shadow:0 2px 8px rgba(0,0,0,.1);text-align:center;max-width:420px;width:90%}}
.icon{{font-size:3rem;margin-bottom:.5rem}}.title{{color:#16a34a;font-size:1.2rem;font-weight:700}}p{{color:#555;margin-top:.5rem}}</style></head>
<body><div class="card"><div class="icon">✅</div><div class="title">{title}</div><p>{message}</p></div></body></html>"""


def _html_err(message: str) -> str:
    return f"""<!DOCTYPE html><html lang="th"><head><meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1">
<title>เกิดข้อผิดพลาด</title><style>body{{font-family:sans-serif;display:flex;justify-content:center;align-items:center;min-height:100vh;margin:0;background:#f9fafb}}
.card{{background:#fff;padding:2rem;border-radius:12px;box-shadow:0 2px 8px rgba(0,0,0,.1);text-align:center;max-width:420px;width:90%}}
.icon{{font-size:3rem}}.title{{color:#dc2626;font-size:1.2rem;font-weight:700}}p{{color:#555}}</style></head>
<body><div class="card"><div class="icon">❌</div><div class="title">เกิดข้อผิดพลาด</div><p>{message}</p></div></body></html>"""


def _html_reject_form(token: str) -> str:
    action_url = f"{API_BASE_URL}/warranty-extensions/approve-action"
    return f"""<!DOCTYPE html><html lang="th"><head><meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1">
<title>ปฏิเสธคำขอ</title><style>body{{font-family:sans-serif;display:flex;justify-content:center;align-items:center;min-height:100vh;margin:0;background:#f9fafb}}
.card{{background:#fff;padding:2rem;border-radius:12px;box-shadow:0 2px 8px rgba(0,0,0,.1);max-width:460px;width:90%}}
h2{{color:#dc2626;margin-bottom:1rem;font-size:1.1rem}}label{{display:block;margin-bottom:.5rem;color:#555;font-size:.9rem}}
textarea{{width:100%;border:1px solid #d1d5db;border-radius:6px;padding:.75rem;font-size:1rem;resize:vertical;min-height:100px;box-sizing:border-box}}
btn{{margin-top:1rem;width:100%;padding:.75rem;background:#dc2626;color:#fff;border:none;border-radius:8px;font-size:1rem;cursor:pointer;font-weight:700}}
btn:hover{{background:#b91c1c}}</style></head>
<body><div class="card"><h2>❌ ปฏิเสธคำขอขยายประกัน</h2>
<p style="color:#555;margin-bottom:1rem">กรุณาระบุเหตุผลในการปฏิเสธ</p>
<form method="POST" action="{action_url}">
  <input type="hidden" name="token" value="{token}">
  <input type="hidden" name="action" value="rejected">
  <label>เหตุผลการปฏิเสธ</label>
  <textarea name="reason" placeholder="ระบุเหตุผล..."></textarea>
  <button type="submit">ยืนยันการปฏิเสธ</button>
</form></div></body></html>"""


# ─── App ─────────────────────────────────────────────────────
tags_metadata = [
    {"name": "Projects & Units",      "description": "โครงการและยูนิต"},
    {"name": "Warranty Status",        "description": "ตรวจสอบสถานะและระยะเวลาประกัน (ยูนิต)"},
    {"name": "Common Area Warranty",   "description": "สถานะและระยะเวลาประกันส่วนกลาง (Common Area)"},
    {"name": "Categories",             "description": "หมวดหมู่งาน / อาการ"},
    {"name": "Warranty Extensions",    "description": "ขยายประกัน"},
    {"name": "Policy Rules",           "description": "กฎระยะประกันตาม Warranty Version"},
    {"name": "Warranty Versions",         "description": "จัดการ Warranty Version (แบรนด์ + ประเภทอสังหา + วันมีผล)"},
    {"name": "Approvers",               "description": "จัดการรายชื่อผู้อนุมัติ (หน้า Settings)"},
    {"name": "System",                 "description": "Health check และข้อมูล API"},
]

app = FastAPI(
    title="Warranty Status API",
    description="API สำหรับดึงข้อมูลสถานะการรับประกันของโครงการ SENA / LivNex / RentNex",
    version="1.0.0",
    openapi_tags=tags_metadata,
)

app.add_middleware(
    CORSMiddleware,
    allow_origins=["*"],
    allow_methods=["*"],
    allow_headers=["*"],
)


# ─── Helpers (shared resolvers) ──────────────────────────────

def _resolve_project_id(project_id: Optional[str], project_code: Optional[str]) -> Optional[str]:
    """Resolve project_code → project_id (UUID). Returns project_id if either provided."""
    if project_id:
        return project_id
    if not project_code:
        return None
    try:
        r = supabase.table("projects").select("id").eq("project_code", project_code.upper()).single().execute()
    except Exception:
        raise HTTPException(status_code=404, detail=f"ไม่พบโครงการ project_code='{project_code}'")
    if not r.data:
        raise HTTPException(status_code=404, detail=f"ไม่พบโครงการ project_code='{project_code}'")
    return r.data["id"]


def _resolve_scope_id(name_en: str) -> Optional[str]:
    """Get asset_scope.id by name_en (UNIT | COMMON_AREA)."""
    try:
        r = supabase.table("asset_scopes").select("id").eq("name_en", name_en).single().execute()
    except Exception:
        return None
    return r.data["id"] if r.data else None


def _ok(data, total: Optional[int] = None, **extra):
    """Standardized success response wrapper."""
    body = {"success": True}
    if total is not None:
        body["total"] = total
    elif isinstance(data, list):
        body["total"] = len(data)
    body["data"] = data
    body.update(extra)
    return body


# ─── Endpoints ───────────────────────────────────────────────

@app.get("/", tags=["System"])
def root():
    return {
        "service": "Warranty Status API",
        "version": "1.0.0",
        "docs": "/docs",
    }


@app.get("/warranty-status", tags=["Warranty Status"])
def get_warranty_status(
    project_id: Optional[str] = Query(None, description="Project ID (UUID)"),
    project_code: Optional[str] = Query(None, description="Project ID Code เช่น SENA-PV (ใช้แทน project_id แบบ UUID ได้)"),
    unit_number: Optional[str] = Query(None, description="Unit Number เช่น 59/101 (ต้องระบุ project_id หรือ project_code ด้วย)"),
    house_number: Optional[str] = Query(None, description="House Number เช่น 12/5 (ใช้แทน unit_number ได้)"),
):
    """
    ดึงข้อมูลสถานะประกัน

    - **ไม่ส่ง parameter** → ดึงทุกโครงการ ทุกยูนิต
    - **project_id** (UUID) หรือ **project_code** (Project ID Code เช่น SENA-PV) → ดึงเฉพาะโครงการนั้น
    - **project_id/project_code + unit_number หรือ house_number** → ดึงเฉพาะห้อง/ยูนิตนั้น
    """
    project_id = _resolve_project_id(project_id, project_code)
    if house_number and not unit_number:
        unit_number = house_number
    if unit_number and not project_id:
        raise HTTPException(
            status_code=400,
            detail="ต้องระบุ project_id หรือ project_code เมื่อระบุ unit_number หรือ house_number",
        )
    try:
        params = {}
        if project_id is not None:
            params["p_project_id"] = project_id
        if unit_number is not None:
            params["p_unit_number"] = unit_number
        result = supabase.rpc("get_warranty_status", params).execute()
        return _ok(result.data or [])
    except Exception as e:
        raise HTTPException(status_code=500, detail=str(e))


@app.get("/warranty-status/by-repair-item", tags=["Warranty Status"])
def get_warranty_status_by_repair_item(
    repair_item_id: str = Query(..., description="Repair Item ID (UUID) — ดึงจาก /repair-items"),
    unit_id: Optional[str] = Query(None, description="Unit ID (UUID) — ระบุยูนิตโดยตรง (แนะนำ)"),
    project_id: Optional[str] = Query(None, description="Project ID (UUID)"),
    project_code: Optional[str] = Query(None, description="Project ID Code เช่น SENA-PV (ใช้แทน project_id แบบ UUID ได้)"),
    unit_number: Optional[str] = Query(None, description="Unit Number เช่น 59/101"),
    house_number: Optional[str] = Query(None, description="House Number เช่น 12/5 (ใช้แทน unit_number ได้)"),
):
    """
    ดึงสถานะประกันของยูนิต กรองตาม Repair Item (รายการซ่อม)

    - **repair_item_id** (required) → รายการซ่อมที่ต้องการ
    - **unit_id** → ระบุยูนิตโดยตรง (แนะนำจากระบบอื่น — unique ไม่ต้องส่ง project)
    - หรือใช้ **project_code/project_id + unit_number/house_number** แทนได้
    """
    if unit_id:
        try:
            u = supabase.table("units").select("project_id, unit_number").eq("id", unit_id).execute()
        except Exception as e:
            raise HTTPException(status_code=500, detail=str(e))
        if not u.data:
            raise HTTPException(status_code=404, detail=f"ไม่พบยูนิต unit_id='{unit_id}'")
        project_id = u.data[0]["project_id"]
        unit_number = u.data[0]["unit_number"]

    project_id = _resolve_project_id(project_id, project_code)
    if house_number and not unit_number:
        unit_number = house_number
    try:
        params: dict = {"p_repair_item_id": repair_item_id}
        if project_id:
            params["p_project_id"] = project_id
        if unit_number:
            params["p_unit_number"] = unit_number
        result = supabase.rpc("get_warranty_status_by_repair_item", params).execute()
        return _ok(result.data or [])
    except Exception as e:
        raise HTTPException(status_code=500, detail=str(e))


@app.get("/warranty-duration/by-repair-item", tags=["Warranty Status"])
def get_warranty_duration_by_repair_item(
    repair_item_id: str = Query(..., description="Repair Item ID (UUID) — ดึงจาก /repair-items"),
    unit_id: Optional[str] = Query(None, description="Unit ID (UUID) — ระบุยูนิตโดยตรง (แนะนำ)"),
    project_id: Optional[str] = Query(None, description="Project ID (UUID)"),
    project_code: Optional[str] = Query(None, description="Project ID Code เช่น SENA-PV (ใช้แทน project_id แบบ UUID ได้)"),
    unit_number: Optional[str] = Query(None, description="Unit Number เช่น 59/101"),
    house_number: Optional[str] = Query(None, description="House Number เช่น 12/5 (ใช้แทน unit_number ได้)"),
):
    """
    ดึงระยะเวลาประกัน (จาก Policy Rules) ของ Repair Item นั้น

    - **repair_item_id** (required) → รายการซ่อมที่ต้องการ
    - **unit_id** → ระบุยูนิตโดยตรง (แนะนำจากระบบอื่น)
    - หรือใช้ **project_code/project_id + unit_number/house_number** แทนได้
    """
    if unit_id:
        try:
            u = supabase.table("units").select("project_id, unit_number").eq("id", unit_id).single().execute()
        except Exception:
            raise HTTPException(status_code=404, detail=f"ไม่พบยูนิต unit_id='{unit_id}'")
        if not u.data:
            raise HTTPException(status_code=404, detail=f"ไม่พบยูนิต unit_id='{unit_id}'")
        project_id = u.data["project_id"]
        unit_number = u.data["unit_number"]

    project_id = _resolve_project_id(project_id, project_code)
    if house_number and not unit_number:
        unit_number = house_number
    try:
        params: dict = {"p_repair_item_id": repair_item_id}
        if project_id:
            params["p_project_id"] = project_id
        if unit_number:
            params["p_unit_number"] = unit_number
        result = supabase.rpc("get_warranty_duration_by_repair_item", params).execute()
        return _ok(result.data or [])
    except Exception as e:
        raise HTTPException(status_code=500, detail=str(e))


@app.get("/projects", tags=["Projects & Units"])
def list_projects():
    """ดึงรายชื่อโครงการทั้งหมด พร้อม project_id (UUID) และ Project ID Code สำหรับใช้ใน /warranty-status"""
    try:
        result = (
            supabase.table("projects")
            .select(
                "id, project_code, name_th, name_en, "
                "property_types!inner(name_th)"
            )
            .eq("is_active", True)
            .order("project_code")
            .execute()
        )

        projects = []
        for row in result.data:
            projects.append({
                "project_id":      row["id"],
                "project_code":    row["project_code"],
                "project_name":    row["name_th"],
                "project_name_en": row["name_en"],
                "property_type":   row["property_types"]["name_th"],
            })

        return {"success": True, "total": len(projects), "data": projects}

    except Exception as e:
        raise HTTPException(status_code=500, detail=str(e))


@app.get("/health", tags=["System"])
def health_check():
    """Health check endpoint"""
    try:
        supabase.table("product").select("id").limit(1).execute()
        return {"status": "healthy", "database": "connected"}
    except Exception:
        raise HTTPException(status_code=503, detail="Database unreachable")


class UnitCoverageUpdate(BaseModel):
    base_date:            Optional[date]  = None
    duration_value:       Optional[float] = None
    duration_unit:        Optional[str]   = None   # day | month | year
    expiry_date:          Optional[date]  = None
    extended_expiry_date: Optional[date]  = None
    notes:                Optional[str]   = None
    attachment_url:       Optional[str]   = None


@app.patch("/warranty-coverages/{coverage_id}", tags=["Warranty Status"])
def update_unit_coverage(coverage_id: str, body: UnitCoverageUpdate):
    """
    อัปเดต coverage ของยูนิต (เฉพาะฟิลด์ที่ส่งมา)

    - แก้วันเริ่มประกัน → **base_date**
    - ขยายวันหมดประกัน → **extended_expiry_date**
    - แก้ระยะ → **duration_value** + **duration_unit** (day | month | year)
    - แนบไฟล์ → **attachment_url**
    """
    payload = {k: (str(v) if isinstance(v, date) else v)
               for k, v in body.model_dump(exclude_none=True).items()}
    if not payload:
        raise HTTPException(status_code=400, detail="ไม่มีฟิลด์ที่ต้องการอัปเดต")
    if "duration_unit" in payload and payload["duration_unit"] not in ("day", "month", "year"):
        raise HTTPException(status_code=400, detail="duration_unit ต้องเป็น 'day' | 'month' | 'year'")

    try:
        result = (
            supabase.table("unit_warranty_coverages")
            .update(payload).eq("id", coverage_id).execute()
        )
        if not result.data:
            raise HTTPException(status_code=404, detail=f"ไม่พบ coverage id='{coverage_id}'")
        return _ok(result.data[0])
    except HTTPException:
        raise
    except Exception as e:
        raise HTTPException(status_code=500, detail=str(e))


# ─── Common Area Warranty ──────────────────────────────────

@app.get("/common-area/warranty-status", tags=["Common Area Warranty"])
def get_common_area_warranty_status(
    project_id:   Optional[str] = Query(None, description="Project ID (UUID)"),
    project_code: Optional[str] = Query(None, description="Project ID Code เช่น BUNVI"),
    status:       Optional[str] = Query(None, description="กรองตามสถานะ: active | expired"),
):
    """
    ดึงสถานะประกันส่วนกลางของโครงการ

    - ไม่ส่ง parameter → ดึงทุกโครงการ
    - ระบุ **project_code** หรือ **project_id** → เฉพาะโครงการนั้น
    - ระบุ **status** → กรองตามสถานะประกัน (active / expired)
    """
    project_id = _resolve_project_id(project_id, project_code)
    try:
        q = supabase.table("v_common_area_warranty_status").select("*")
        if project_id:
            q = q.eq("project_id", project_id)
        if status:
            q = q.eq("warranty_status", status)
        result = q.order("project_code").order("warranty_type").execute()
        return _ok(result.data or [])
    except Exception as e:
        raise HTTPException(status_code=500, detail=str(e))


@app.get("/common-area/warranty-coverages", tags=["Common Area Warranty"])
def get_common_area_coverages(
    project_id:   Optional[str] = Query(None, description="Project ID (UUID)"),
    project_code: Optional[str] = Query(None, description="Project ID Code เช่น BUNVI"),
):
    """
    ดึงข้อมูล coverage ส่วนกลางแบบครบ — เหมาะสำหรับอัปเดตข้อมูล

    รวมถึง: `base_date`, `expiry_date`, `extended_expiry_date`, `duration_value`, `duration_unit`
    """
    project_id = _resolve_project_id(project_id, project_code)
    try:
        q = (
            supabase.table("project_common_area_coverages")
            .select(
                "id, base_date, duration_value, duration_unit, "
                "expiry_date, extended_expiry_date, "
                "projects!inner(project_code, name_th), "
                "warranty_types(name_th, code)"
            )
        )
        if project_id:
            q = q.eq("project_id", project_id)
        result = q.order("project_id").order("expiry_date").execute()
        return _ok(result.data or [])
    except Exception as e:
        raise HTTPException(status_code=500, detail=str(e))


@app.get("/common-area/warranty-status/by-repair-item", tags=["Common Area Warranty"])
def get_common_area_warranty_status_by_repair_item(
    repair_item_id: str           = Query(..., description="Repair Item ID (UUID) — ต้องเป็น item ของ scope COMMON_AREA"),
    project_id:     Optional[str] = Query(None, description="Project ID (UUID) — กรองเฉพาะโครงการเดียว"),
    project_code:   Optional[str] = Query(None, description="Project Code เช่น BUNVI — ใช้แทน project_id ได้"),
    status:         Optional[str] = Query(None, description="กรองตามสถานะ: active | expiring_soon | expired"),
):
    """
    ดึงสถานะประกันส่วนกลางตาม UUID ของ repair item (เช่น 'หลังคา', 'ดาดฟ้า')

    - หา **warranty_type** ของ repair item → list ทุกโครงการที่มี coverage ของ warranty_type นั้น
    - กรองตาม project + status ได้
    - คืน `[]` ถ้า repair_item ไม่ใช่ scope COMMON_AREA
    """
    # 1. หา repair item + ตรวจ scope
    try:
        ri = (supabase.table("repair_items")
              .select("id, name_th, warranty_type_id, warranty_version_id, "
                      "warranty_types(code, name_th), "
                      "asset_scopes!inner(name_en)")
              .eq("id", repair_item_id).single().execute())
    except Exception:
        raise HTTPException(status_code=404, detail=f"ไม่พบ repair_item id='{repair_item_id}'")

    if (ri.data.get("asset_scopes") or {}).get("name_en") != "COMMON_AREA":
        raise HTTPException(status_code=400,
            detail="repair_item นี้ไม่ใช่ scope COMMON_AREA — ใช้ /warranty-status/by-repair-item แทน")

    wt_id = ri.data["warranty_type_id"]
    project_id = _resolve_project_id(project_id, project_code)

    # 2. ดึงสถานะจาก v_common_area_warranty_status (มี warranty_status คำนวณแล้ว)
    try:
        q = (supabase.table("v_common_area_warranty_status")
             .select("*").eq("warranty_type_id", wt_id))
        if project_id:
            q = q.eq("project_id", project_id)
        if status:
            q = q.eq("warranty_status", status)
        rows = q.order("project_code").execute().data or []
    except Exception as e:
        raise HTTPException(status_code=500, detail=str(e))

    wt = ri.data.get("warranty_types") or {}
    return _ok(
        [
            {
                "project_id":           r["project_id"],
                "project_code":         r["project_code"],
                "project_name":         r["project_name"],
                "property_type":        r.get("property_type"),
                "warranty_type":        r.get("warranty_type"),
                "warranty_type_code":   r.get("warranty_type_code"),
                "base_date":            r.get("base_date"),
                "expiry_date":          r.get("expiry_date"),
                "extended_expiry_date": r.get("extended_expiry_date"),
                "effective_expiry":     r.get("effective_expiry"),
                "warranty_status":      r.get("warranty_status"),
                "days_remaining":       r.get("days_remaining"),
                "duration_value":       r.get("duration_value"),
                "duration_unit":        r.get("duration_unit"),
            }
            for r in rows
        ],
        repair_item_id=repair_item_id,
        repair_item_name=ri.data["name_th"],
        warranty_type=wt.get("name_th"),
        warranty_type_code=wt.get("code"),
    )


class CommonAreaCoverageUpdate(BaseModel):
    base_date:            Optional[date]  = None
    duration_value:       Optional[float] = None
    duration_unit:        Optional[str]   = None   # month | year
    expiry_date:          Optional[date]  = None
    extended_expiry_date: Optional[date]  = None


@app.patch("/common-area/warranty-coverages/{coverage_id}", tags=["Common Area Warranty"])
def update_common_area_coverage(coverage_id: str, body: CommonAreaCoverageUpdate):
    """
    อัปเดตข้อมูล coverage ส่วนกลาง เช่น

    - กำหนดวันเริ่มคือ **base_date**
    - ขยายวันหมดประกัน ใช้ **extended_expiry_date**
    - แก้ระยะ **duration_value** + **duration_unit** (month | year)
    """
    payload = {k: (str(v) if isinstance(v, date) else v)
               for k, v in body.model_dump(exclude_none=True).items()}
    if not payload:
        raise HTTPException(status_code=400, detail="ไม่มีฟิลด์ที่ต้องการอัปเดต")
    if "duration_unit" in payload and payload["duration_unit"] not in ("month", "year"):
        raise HTTPException(status_code=400, detail="duration_unit ต้องเป็น 'month' หรือ 'year'")

    try:
        result = (
            supabase.table("project_common_area_coverages")
            .update(payload)
            .eq("id", coverage_id)
            .execute()
        )
        if not result.data:
            raise HTTPException(status_code=404, detail=f"ไม่พบ coverage id='{coverage_id}'")
        return _ok(result.data[0])
    except HTTPException:
        raise
    except Exception as e:
        raise HTTPException(status_code=500, detail=str(e))


# ─── GET: Units ──────────────────────────────────────────────

@app.get("/units", tags=["Projects & Units"])
def get_units(
    project_id:   Optional[str] = Query(None, description="Project ID (UUID)"),
    project_code: Optional[str] = Query(None, description="Project ID Code เช่น BUNVI"),
    unit_number:  Optional[str] = Query(None, description="Unit Number เช่น 0208"),
    house_number: Optional[str] = Query(None, description="House Number เช่น 109/1"),
    owner_name:   Optional[str] = Query(None, description="ค้นหาจากชื่อเจ้าของ (partial match)"),
):
    """
    ค้นหายูนิต — ใช้ก่อนแจ้งซ่อมเพื่อยืนยันตัวตนและดึง unit_id

    - ระบุ project_code + unit_number/house_number เพื่อค้นหาห้องเดียว
    - ระบุแค่ project_code เพื่อดูทุกยูนิตในโครงการ
    """
    project_id = _resolve_project_id(project_id, project_code)
    try:
        q = (
            supabase.table("units")
            .select(
                "id, unit_number, house_number, sale_type, "
                "transfer_date, move_in_date, lease_start_date, "
                "owner_name, owner_contact, is_active, "
                "projects!inner(project_code, name_th, name_en), "
                "warranty_versions(version_code)"
            )
            .eq("is_active", True)
        )
        if project_id:
            q = q.eq("project_id", project_id)
        if unit_number:
            q = q.eq("unit_number", unit_number)
        if house_number:
            q = q.eq("house_number", house_number)
        if owner_name:
            q = q.ilike("owner_name", f"%{owner_name}%")

        result = q.order("unit_number").execute()

        units = []
        for row in result.data:
            units.append({
                "unit_id":        row["id"],
                "unit_number":    row["unit_number"],
                "house_number":   row["house_number"],
                "sale_type":      row["sale_type"],
                "project_code":   row["projects"]["project_code"],
                "project_name":   row["projects"]["name_th"],
                "owner_name":     row["owner_name"],
                "owner_contact":  row["owner_contact"],
                "transfer_date":  row["transfer_date"],
                "move_in_date":   row["move_in_date"],
                "lease_start_date": row["lease_start_date"],
                "warranty_version": row["warranty_versions"]["version_code"] if row["warranty_versions"] else None,
            })

        return _ok(units)

    except Exception as e:
        raise HTTPException(status_code=500, detail=str(e))


@app.get("/units/{unit_id}", tags=["Projects & Units"])
def get_unit(unit_id: str):
    """ดึงข้อมูลยูนิตเดียวพร้อมข้อมูลโครงการ + warranty version"""
    try:
        r = (supabase.table("units")
             .select("id, unit_number, house_number, sale_type, "
                     "transfer_date, move_in_date, lease_start_date, lease_end_date, "
                     "owner_name, owner_contact, notes, is_active, "
                     "projects!inner(project_code, name_th, name_en, address, "
                     "  building_registration_date, property_types(name_th)), "
                     "warranty_versions(id, version_code, name)")
             .eq("id", unit_id).single().execute())
    except Exception:
        raise HTTPException(status_code=404, detail=f"ไม่พบยูนิต id='{unit_id}'")
    if not r.data:
        raise HTTPException(status_code=404, detail=f"ไม่พบยูนิต id='{unit_id}'")
    return _ok(r.data)


# ─── GET: Repair Items (หมวดรายการซ่อม — flat, ผูกกับ warranty_type + warranty_version) ─

@app.get("/repair-items", tags=["Repair Items"])
def list_repair_items(
    warranty_version_id: Optional[str] = Query(None, description="กรองตาม Warranty Version ID (UUID)"),
    warranty_type_id:  Optional[str] = Query(None, description="กรองตาม Warranty Type ID (UUID)"),
    asset_scope:       Optional[str] = Query(None, description="กรองตาม asset scope: UNIT หรือ COMMON_AREA"),
):
    """
    ดึงรายการซ่อมทั้งหมด (flat list) พร้อม warranty_type + warranty_version ที่ผูกไว้
    ในประเภทรับประกันเดียวกัน (ภายใน warranty version เดียวกัน) → ระยะประกันจะเท่ากัน
    """
    try:
        q = (
            supabase.table("repair_items")
            .select(
                "id, name_th, warranty_version_id, warranty_type_id, "
                "asset_scope_id, "
                "warranty_types(code, name_th), "
                "warranty_versions(version_code), "
                "asset_scopes(name_en)"
            )
            .eq("is_active", True)
        )
        if warranty_version_id:
            q = q.eq("warranty_version_id", warranty_version_id)
        if warranty_type_id:
            q = q.eq("warranty_type_id", warranty_type_id)
        if asset_scope:
            scope_id = _resolve_scope_id(asset_scope.upper())
            if not scope_id:
                raise HTTPException(status_code=400, detail=f"asset_scope '{asset_scope}' ไม่ถูกต้อง (UNIT | COMMON_AREA)")
            q = q.eq("asset_scope_id", scope_id)

        result = q.order("name_th").execute()

        items = []
        for row in result.data:
            scope = (row.get("asset_scopes") or {}).get("name_en")
            wt = row.get("warranty_types") or {}
            pv = row.get("warranty_versions") or {}
            items.append({
                "repair_item_id":       row["id"],
                "repair_item_name":     row["name_th"],
                "asset_scope":          scope,
                "warranty_version_id":    row.get("warranty_version_id"),
                "warranty_version_code":  pv.get("version_code"),
                "warranty_type_id":     row.get("warranty_type_id"),
                "warranty_type_code":   wt.get("code"),
                "warranty_type_name":   wt.get("name_th"),
            })

        return _ok(items)
    except HTTPException:
        raise
    except Exception as e:
        raise HTTPException(status_code=500, detail=str(e))


@app.get("/repair-items/{repair_item_id}", tags=["Repair Items"])
def get_repair_item(repair_item_id: str):
    """ดึง repair item รายเดียวพร้อม warranty_type + warranty_version"""
    try:
        r = (supabase.table("repair_items")
             .select("id, name_th, warranty_version_id, warranty_type_id, asset_scope_id, "
                     "warranty_types(code, name_th), "
                     "warranty_versions(version_code, name), "
                     "asset_scopes(name_en)")
             .eq("id", repair_item_id).single().execute())
    except Exception:
        raise HTTPException(status_code=404, detail=f"ไม่พบ repair_item id='{repair_item_id}'")
    if not r.data:
        raise HTTPException(status_code=404, detail=f"ไม่พบ repair_item id='{repair_item_id}'")
    return _ok(r.data)



@app.get("/units/{unit_id}/repair-items", tags=["Projects & Units"])
def get_unit_repair_items(unit_id: str):
    """
    ดึงรายการซ่อมทั้งหมดที่ยูนิตนี้สามารถแจ้งได้ (ตาม warranty_version ของยูนิต)
    จัดกลุ่มตาม warranty_type → รายการย่อย (repair_items)
    ในประเภทเดียวกัน ระยะประกัน = เท่ากัน
    """
    try:
        unit = (supabase.table("units")
                .select("id, unit_number, sale_type, warranty_version_id, "
                        "projects!inner(property_types(name_th)), "
                        "warranty_versions(version_code)")
                .eq("id", unit_id).single().execute())
        if not unit.data:
            raise HTTPException(status_code=404, detail=f"ไม่พบยูนิต id='{unit_id}'")

        u = unit.data
        sale_type = (u.get("sale_type") or "").lower()
        brand_name = _SALE_TYPE_TO_BRAND.get(sale_type)
        warranty_version_id = u.get("warranty_version_id")
        if not warranty_version_id:
            raise HTTPException(status_code=400, detail="ยูนิตยังไม่มี warranty_version_id")

        # UNIT scope
        scope = supabase.table("asset_scopes").select("id").eq("name_en", "UNIT").single().execute()
        unit_scope_id = scope.data["id"] if scope.data else None

        # warranty_types ที่ยูนิตนี้มี coverage จริง
        cov_rows = (supabase.table("unit_warranty_coverages")
                    .select("warranty_type_id")
                    .eq("unit_id", unit_id)
                    .execute())
        allowed_wt_ids = {r["warranty_type_id"] for r in (cov_rows.data or [])}

        items = (supabase.table("repair_items")
                 .select("id, name_th, warranty_type_id, "
                         "warranty_types(code, name_th)")
                 .eq("warranty_version_id", warranty_version_id)
                 .eq("asset_scope_id", unit_scope_id)
                 .eq("is_active", True)
                 .order("name_th")
                 .execute())

        by_type: dict = {}
        for r in (items.data or []):
            if r.get("warranty_type_id") not in allowed_wt_ids:
                continue
            wt = r.get("warranty_types") or {}
            wt_id = r.get("warranty_type_id")
            bucket = by_type.setdefault(wt_id, {
                "warranty_type_id":   wt_id,
                "warranty_type_code": wt.get("code"),
                "warranty_type_name": wt.get("name_th"),
                "repair_items": [],
            })
            bucket["repair_items"].append({
                "repair_item_id":   r["id"],
                "repair_item_name": r["name_th"],
            })

        return {
            "success": True,
            "unit_id": unit_id,
            "unit_number": u.get("unit_number"),
            "sale_type": sale_type,
            "brand": brand_name,
            "property_type": ((u.get("projects") or {}).get("property_types") or {}).get("name_th"),
            "warranty_version_id": warranty_version_id,
            "warranty_version_code": (u.get("warranty_versions") or {}).get("version_code"),
            "total_warranty_types": len(by_type),
            "total_repair_items":   sum(len(v["repair_items"]) for v in by_type.values()),
            "data": list(by_type.values()),
        }

    except HTTPException:
        raise
    except Exception as e:
        raise HTTPException(status_code=500, detail=str(e))



# ─── PATCH: Units ─────────────────────────────────────────────

class UnitUpdate(BaseModel):
    transfer_date:    Optional[date]  = None
    move_in_date:     Optional[date]  = None
    lease_start_date: Optional[date]  = None
    lease_end_date:   Optional[date]  = None
    owner_name:       Optional[str]   = None
    owner_contact:    Optional[str]   = None
    house_number:     Optional[str]   = None
    notes:            Optional[str]   = None
    is_active:        Optional[bool]  = None


@app.patch("/units/{unit_id}", tags=["Projects & Units"])
def update_unit(unit_id: str, body: UnitUpdate):
    """
    อัปเดตข้อมูลยูนิต เช่น วันโอน วันเข้าอยู่ ชื่อเจ้าของ

    **หมายเหตุ:** การเปลี่ยน `transfer_date` หรือ `move_in_date` จะ
    ส่งผลต่อวันหมดประกันที่คำนวณจาก `unit_warranty_coverages`
    — ควรเรียก `POST /units/{unit_id}/assign-warranty-version?force=true` ต่อหากต้องการ re-evaluate policy
    """
    payload = {k: (str(v) if isinstance(v, date) else v)
               for k, v in body.model_dump(exclude_none=True).items()}
    if not payload:
        raise HTTPException(status_code=400, detail="ไม่มีฟิลด์ที่ต้องการอัปเดต")

    try:
        result = (
            supabase.table("units")
            .update(payload)
            .eq("id", unit_id)
            .execute()
        )
        if not result.data:
            raise HTTPException(status_code=404, detail=f"ไม่พบยูนิต id='{unit_id}'")
        return _ok(result.data[0])
    except HTTPException:
        raise
    except Exception as e:
        raise HTTPException(status_code=500, detail=str(e))


# ─── Warranty Extensions ──────────────────────────────────────

class WarrantyExtensionCreate(BaseModel):
    unit_id:              str
    warranty_type_id:     Optional[str]  = None          # None = ทุกประเภทในยูนิต
    original_expiry_date: date
    new_expiry_date:      date
    reason:               str
    notes:                Optional[str]  = None
    requested_by_name:    Optional[str]  = None   # ชื่อผู้ขอ (แสดงในอีเมล)
    requested_by_email:   Optional[str]  = None   # อีเมลผู้ขอ (รับแจ้งผล)


class WarrantyExtensionApprove(BaseModel):
    status:      str                                      # approved | rejected
    approved_by: Optional[str] = None
    notes:       Optional[str] = None


@app.get("/warranty-extensions", tags=["Warranty Extensions"])
def get_warranty_extensions(
    unit_id:      Optional[str] = Query(None, description="Unit ID (UUID)"),
    project_code: Optional[str] = Query(None, description="Project ID Code เช่น BUNVI"),
    status:       Optional[str] = Query(None, description="pending | approved | rejected | expired"),
):
    """ดึงรายการขยายประกัน / goodwill ของยูนิต"""
    try:
        q = (
            supabase.table("warranty_extensions")
            .select(
                "*, "
                "units!inner(unit_number, house_number, "
                "  projects!inner(project_code, name_th)), "
                "warranty_types(name_th)"
            )
            .order("created_at", desc=True)
        )
        if unit_id:
            q = q.eq("unit_id", unit_id)
        if status:
            q = q.eq("status", status)

        result = q.execute()

        rows = result.data
        if project_code:
            rows = [r for r in rows
                    if r["units"]["projects"]["project_code"] == project_code.upper()]

        return {"success": True, "total": len(rows), "data": rows}
    except Exception as e:
        raise HTTPException(status_code=500, detail=str(e))


@app.post("/warranty-extensions", status_code=201, tags=["Warranty Extensions"])
def create_warranty_extension(body: WarrantyExtensionCreate):
    """
    สร้างคำขอขยายประกัน

    - สร้างด้วยสถานะ `pending`
    - ระบบจะ **ส่งอีเมลอัตโนมัติ** ไปยังผู้อนุมัติทุกคนใน approver_configs
    - ผู้อนุมัติคลิกลิงก์ในอีเมลได้เลย **ไม่ต้อง login**
    - หากระบุ `requested_by_email` จะได้รับอีเมลแจ้งผลเมื่ออนุมัติ/ปฏิเสธ
    """
    token = secrets.token_urlsafe(32)
    payload = {
        "unit_id":              body.unit_id,
        "warranty_type_id":     body.warranty_type_id,
        "original_expiry_date": str(body.original_expiry_date),
        "new_expiry_date":      str(body.new_expiry_date),
        "reason":               body.reason,
        "notes":                body.notes,
        "status":               "pending",
        "approval_token":       token,
        "requested_by_name":    body.requested_by_name,
        "requested_by_email":   body.requested_by_email,
    }
    try:
        result = supabase.table("warranty_extensions").insert(payload).execute()
        ext_data = result.data[0] if result.data else {}

        # ── ดึงข้อมูลยูนิต+โครงการสำหรับอีเมล ──
        try:
            ui = (supabase.table("units")
                  .select("unit_number, house_number, projects!inner(name_th)")
                  .eq("id", body.unit_id).single().execute())
            ur = ui.data or {}
            unit_display = ur.get("unit_number") or ur.get("house_number") or body.unit_id
            project_name = (ur.get("projects") or {}).get("name_th", "")
        except Exception:
            unit_display, project_name = body.unit_id, ""

        # ── ส่งอีเมลผู้อนุมัติ ──
        approvers = (supabase.table("approver_configs")
                     .select("email, name").eq("is_active", True).execute().data or [])
        if approvers:
            approve_url = f"{API_BASE_URL}/warranty-extensions/approve-action?token={token}&action=approved"
            reject_url  = f"{API_BASE_URL}/warranty-extensions/approve-action?token={token}&action=rejected"
            html = _email_approval_request(
                unit_display=unit_display, project_name=project_name,
                original_expiry=str(body.original_expiry_date),
                new_expiry=str(body.new_expiry_date),
                reason=body.reason,
                requested_by=body.requested_by_name or "ไม่ระบุ",
                approve_url=approve_url, reject_url=reject_url,
            )
            sent = _send_smtp_email(
                to_list=[a["email"] for a in approvers],
                subject=f"[รออนุมัติ] ขยายประกัน ห้อง {unit_display} — {project_name}",
                html=html,
            )
            if sent and ext_data.get("id"):
                supabase.table("warranty_extensions").update(
                    {"notified_at": datetime.now(timezone.utc).isoformat()}
                ).eq("id", ext_data["id"]).execute()

        return {"success": True, "data": ext_data}
    except Exception as e:
        raise HTTPException(status_code=500, detail=str(e))


@app.patch("/warranty-extensions/{extension_id}/approve", tags=["Warranty Extensions"])
def approve_warranty_extension(extension_id: str, body: WarrantyExtensionApprove):
    """
    อนุมัติหรือปฏิเสธคำขอขยายประกัน

    - **approved** — บันทึก `approved_by` + `approved_at` และอัปเดต
      `extended_expiry_date` ใน `unit_warranty_coverages` ให้อัตโนมัติ
    - **rejected** — ปฏิเสธ ไม่มีผลต่อ coverage
    """
    if body.status not in ("approved", "rejected"):
        raise HTTPException(status_code=400, detail="status ต้องเป็น 'approved' หรือ 'rejected'")

    try:
        # ดึงข้อมูล extension
        ext = (
            supabase.table("warranty_extensions")
            .select("*")
            .eq("id", extension_id)
            .single()
            .execute()
        )
        if not ext.data:
            raise HTTPException(status_code=404, detail=f"ไม่พบ extension id='{extension_id}'")

        row = ext.data
        if row["status"] != "pending":
            raise HTTPException(status_code=400,
                detail=f"extension นี้มีสถานะ '{row['status']}' แล้ว ไม่สามารถเปลี่ยนได้")

        now_iso = datetime.now(timezone.utc).isoformat()

        update_payload: dict = {"status": body.status}
        if body.approved_by: update_payload["approved_by"] = body.approved_by
        if body.notes:        update_payload["notes"]       = body.notes
        if body.status == "approved":
            update_payload["approved_at"] = now_iso

        supabase.table("warranty_extensions").update(update_payload).eq("id", extension_id).execute()

        # ถ้า approved → อัปเดต extended_expiry_date ใน coverages
        if body.status == "approved" and row["new_expiry_date"]:
            cov_q = (
                supabase.table("unit_warranty_coverages")
                .update({"extended_expiry_date": row["new_expiry_date"]})
                .eq("unit_id", row["unit_id"])
            )
            if row["warranty_type_id"]:
                cov_q = cov_q.eq("warranty_type_id", row["warranty_type_id"])
            cov_q.execute()

        result = supabase.table("warranty_extensions").select("*").eq("id", extension_id).single().execute()
        return {"success": True, "data": result.data}

    except HTTPException:
        raise
    except Exception as e:
        raise HTTPException(status_code=500, detail=str(e))


# ─── Warranty Policy Rules (ขยาย/แก้ระยะตาม Policy) ─────────

class PolicyRuleUpdate(BaseModel):
    duration_value: Optional[float] = None    # จำนวนเดือน/ปี
    duration_unit:  Optional[str]   = None    # month | year
    notes:          Optional[str]   = None


class PolicyRuleCreate(BaseModel):
    warranty_version_id: str
    warranty_type_id:  str
    duration_value:    float
    duration_unit:     str
    base_date_type_id: Optional[str] = None
    asset_scope_id:    Optional[str] = None
    brand_id:          Optional[str] = None
    property_type_id:  Optional[str] = None
    notes:             Optional[str] = None


@app.get("/warranty-policy-rules", tags=["Policy Rules"])
def get_policy_rules(
    version_id:       Optional[str] = Query(None, description="Warranty Version ID (UUID)"),
    warranty_type_id: Optional[str] = Query(None, description="Warranty Type ID (UUID)"),
):
    """ดึงกฎระยะประกันของแต่ละ warranty type ตาม Warranty Version"""
    try:
        q = (
            supabase.table("warranty_policy_rules")
            .select(
                "id, duration_value, duration_unit, condition_group, notes, "
                "warranty_versions(version_code), "
                "warranty_types(name_th), "
                "product(name_en), "
                "property_types(name_th)"
            )
            .eq("is_active", True)
        )
        if version_id:
            q = q.eq("warranty_version_id", version_id)
        if warranty_type_id:
            q = q.eq("warranty_type_id", warranty_type_id)

        result = q.order("warranty_type_id").execute()
        return _ok(result.data or [])
    except Exception as e:
        raise HTTPException(status_code=500, detail=str(e))


@app.patch("/warranty-policy-rules/{rule_id}", tags=["Policy Rules"])
def update_policy_rule(rule_id: str, body: PolicyRuleUpdate):
    """
    แก้ไขกฎระยะประกัน เช่น ขยายจาก 1 ปีเป็น 2 ปี

    **คำเตือน:** การแก้กฎจะไม่ย้อนหลังกับยูนิตที่มี coverage ที่คำนวณไว้แล้ว
    หากต้องการให้ coverage อัปเดต ต้องรัน recalculate สำหรับยูนิตนั้นๆ แยก
    """
    payload = {k: v for k, v in body.model_dump(exclude_none=True).items()}
    if not payload:
        raise HTTPException(status_code=400, detail="ไม่มีฟิลด์ที่ต้องการอัปเดต")

    if "duration_unit" in payload and payload["duration_unit"] not in ("month", "year"):
        raise HTTPException(status_code=400, detail="duration_unit ต้องเป็น 'month' หรือ 'year'")

    try:
        result = (
            supabase.table("warranty_policy_rules")
            .update(payload)
            .eq("id", rule_id)
            .execute()
        )
        if not result.data:
            raise HTTPException(status_code=404, detail=f"ไม่พบ rule id='{rule_id}'")
        return _ok(result.data[0])
    except HTTPException:
        raise
    except Exception as e:
        raise HTTPException(status_code=500, detail=str(e))


@app.post("/warranty-policy-rules", status_code=201, tags=["Policy Rules"])
def create_policy_rule(body: PolicyRuleCreate):
    """สร้างกฎระยะประกันใหม่ (ผูก warranty_version × warranty_type + duration)"""
    if body.duration_unit not in ("month", "year"):
        raise HTTPException(status_code=400, detail="duration_unit ต้องเป็น 'month' หรือ 'year'")
    payload = body.model_dump(exclude_none=True)
    payload["is_active"] = True
    try:
        result = supabase.table("warranty_policy_rules").insert(payload).execute()
        return _ok(result.data[0] if result.data else None)
    except Exception as e:
        raise HTTPException(status_code=500, detail=str(e))


@app.delete("/warranty-policy-rules/{rule_id}", tags=["Policy Rules"])
def delete_policy_rule(rule_id: str):
    """ลบกฎระยะประกัน (hard delete)"""
    try:
        result = supabase.table("warranty_policy_rules").delete().eq("id", rule_id).execute()
        if not result.data:
            raise HTTPException(status_code=404, detail=f"ไม่พบ rule id='{rule_id}'")
        return {"success": True}
    except HTTPException:
        raise
    except Exception as e:
        raise HTTPException(status_code=500, detail=str(e))


# ─── Warranty Extensions — Email Approve Action ───────────────

@app.get("/warranty-extensions/approve-action",
         tags=["Warranty Extensions"], response_class=HTMLResponse)
def approve_via_link(
    token:  str = Query(..., description="Approval token จากอีเมล"),
    action: str = Query(..., description="approved | rejected"),
):
    """
    Endpoint สำหรับอนุมัติ/ปฏิเสธผ่านลิงก์ในอีเมล — **ไม่ต้อง login**

    - `action=approved` → อนุมัติทันที อัปเดต coverage อัตโนมัติ
    - `action=rejected` → แสดงฟอร์มกรอกเหตุผลก่อนยืนยัน
    """
    try:
        ext = (supabase.table("warranty_extensions")
               .select("*").eq("approval_token", token).single().execute())
    except Exception:
        return HTMLResponse(content=_html_err("ลิงก์ไม่ถูกต้องหรือหมดอายุแล้ว"), status_code=400)

    if not ext.data:
        return HTMLResponse(content=_html_err("ไม่พบคำขอที่เกี่ยวข้องกับลิงก์นี้"), status_code=404)

    row = ext.data
    if row["status"] != "pending":
        label = "อนุมัติแล้ว" if row["status"] == "approved" else "ปฏิเสธแล้ว"
        return HTMLResponse(content=_html_ok(f"ดำเนินการแล้ว", f"คำขอนี้ได้รับการ{label}ไปแล้ว"))

    if action == "approved":
        now_iso = datetime.now(timezone.utc).isoformat()
        supabase.table("warranty_extensions").update(
            {"status": "approved", "approved_at": now_iso}
        ).eq("id", row["id"]).execute()

        if row.get("new_expiry_date"):
            cov_q = (supabase.table("unit_warranty_coverages")
                     .update({"extended_expiry_date": row["new_expiry_date"]})
                     .eq("unit_id", row["unit_id"]))
            if row.get("warranty_type_id"):
                cov_q = cov_q.eq("warranty_type_id", row["warranty_type_id"])
            cov_q.execute()

        if row.get("requested_by_email"):
            _send_smtp_email(
                [row["requested_by_email"]],
                "คำขอขยายประกันได้รับการอนุมัติแล้ว",
                _email_result("approved", row),
            )
        return HTMLResponse(content=_html_ok(
            "อนุมัติเรียบร้อยแล้ว",
            f"วันหมดประกันใหม่: {row.get('new_expiry_date', '-')} — ระบบอัปเดตแล้ว"
        ))

    elif action == "rejected":
        return HTMLResponse(content=_html_reject_form(token))

    return HTMLResponse(content=_html_err("action ไม่ถูกต้อง (ต้องเป็น approved หรือ rejected)"), status_code=400)


@app.post("/warranty-extensions/approve-action",
          tags=["Warranty Extensions"], response_class=HTMLResponse)
async def submit_rejection(request: Request):
    """รับ form submission ปฏิเสธพร้อมเหตุผล (จากหน้า HTML form)"""
    form   = await request.form()
    token  = form.get("token", "")
    reason = form.get("reason", "") or "ไม่ระบุเหตุผล"

    try:
        ext = (supabase.table("warranty_extensions")
               .select("*").eq("approval_token", token).single().execute())
    except Exception:
        return HTMLResponse(content=_html_err("ลิงก์ไม่ถูกต้อง"), status_code=400)

    if not ext.data or ext.data["status"] != "pending":
        return HTMLResponse(content=_html_err("ไม่พบคำขอ หรือดำเนินการไปแล้ว"), status_code=400)

    row = ext.data
    supabase.table("warranty_extensions").update(
        {"status": "rejected", "rejected_reason": reason}
    ).eq("id", row["id"]).execute()

    if row.get("requested_by_email"):
        _send_smtp_email(
            [row["requested_by_email"]],
            "คำขอขยายประกันถูกปฏิเสธ",
            _email_result("rejected", row, reason),
        )
    return HTMLResponse(content=_html_ok(
        "ปฏิเสธคำขอแล้ว",
        f"คำขอขยายประกันถูกปฏิเสธ เหตุผล: {reason}"
    ))


# ─── Approver Configs (หน้า Settings) ────────────────────────

class ApproverConfigCreate(BaseModel):
    name:      str
    email:     str
    role:      str  = "approver"   # approver | cc
    is_active: bool = True


class ApproverConfigUpdate(BaseModel):
    name:      Optional[str]  = None
    email:     Optional[str]  = None
    role:      Optional[str]  = None
    is_active: Optional[bool] = None


@app.get("/approver-configs", tags=["Approvers"])
def get_approver_configs():
    """ดึงรายชื่อผู้อนุมัติทั้งหมด (ใช้ในหน้า Settings)"""
    try:
        result = (supabase.table("approver_configs")
                  .select("*").order("created_at").execute())
        return _ok(result.data or [])
    except Exception as e:
        raise HTTPException(status_code=500, detail=str(e))


@app.post("/approver-configs", status_code=201, tags=["Approvers"])
def create_approver_config(body: ApproverConfigCreate):
    """เพิ่มผู้อนุมัติ — role: `approver` (รับลิงก์อนุมัติ) หรือ `cc` (รับ CC เท่านั้น)"""
    if body.role not in ("approver", "cc"):
        raise HTTPException(status_code=400, detail="role ต้องเป็น 'approver' หรือ 'cc'")
    try:
        result = (supabase.table("approver_configs")
                  .insert(body.model_dump()).execute())
        return _ok(result.data[0])
    except Exception as e:
        raise HTTPException(status_code=500, detail=str(e))


@app.patch("/approver-configs/{config_id}", tags=["Approvers"])
def update_approver_config(config_id: str, body: ApproverConfigUpdate):
    """แก้ไข หรือปิดใช้งาน (`is_active=false`) ผู้อนุมัติ"""
    payload = {k: v for k, v in body.model_dump(exclude_none=True).items()}
    if not payload:
        raise HTTPException(status_code=400, detail="ไม่มีฟิลด์ที่ต้องการอัปเดต")
    try:
        result = (supabase.table("approver_configs")
                  .update(payload).eq("id", config_id).execute())
        if not result.data:
            raise HTTPException(status_code=404, detail=f"ไม่พบ approver id='{config_id}'")
        return _ok(result.data[0])
    except HTTPException:
        raise
    except Exception as e:
        raise HTTPException(status_code=500, detail=str(e))


@app.delete("/approver-configs/{config_id}", tags=["Approvers"])
def delete_approver_config(config_id: str):
    """ลบผู้อนุมัติออกจากระบบ"""
    try:
        result = (supabase.table("approver_configs")
                  .delete().eq("id", config_id).execute())
        if not result.data:
            raise HTTPException(status_code=404, detail=f"ไม่พบ approver id='{config_id}'")
        return {"success": True, "message": "ลบเรียบร้อยแล้ว"}
    except HTTPException:
        raise
    except Exception as e:
        raise HTTPException(status_code=500, detail=str(e))


# ─── Warranty Versions ─────────────────────────────────────────

class WarrantyVersionCreate(BaseModel):
    version_code:     str
    name:             Optional[str]  = None
    description:      Optional[str]  = None
    product_id:       Optional[str]  = None
    property_type_id: Optional[str]  = None
    effective_date:   Optional[date] = None   # วันที่ version นี้มีผล
    status:           str            = "active"


@app.get("/warranty-versions", tags=["Warranty Versions"])
def get_warranty_versions(
    product_id:       Optional[str] = Query(None, description="กรองตาม Product ID (UUID)"),
    property_type_id: Optional[str] = Query(None, description="กรองตาม Property Type ID (UUID)"),
):
    """
    ดึง Warranty Versions ทั้งหมด

    แต่ละ version ระบุ: แบรนด์ (product) + ประเภทอสังหา (property_type) + วันที่มีผล (effective_date)

    **Logic auto-assign:** ยูนิตที่โอน/เข้าอยู่หลัง `effective_date` จะใช้ version ล่าสุดของ product+property_type นั้น
    """
    try:
        q = (supabase.table("warranty_versions")
             .select("id, version_code, name, description, effective_date, status, "
                     "product(id, name_en), property_types(id, name_th)")
             .order("effective_date", desc=True))
        if product_id:
            q = q.eq("product_id", product_id)
        if property_type_id:
            q = q.eq("property_type_id", property_type_id)
        result = q.execute()
        return _ok(result.data or [])
    except Exception as e:
        raise HTTPException(status_code=500, detail=str(e))


class WarrantyVersionUpdate(BaseModel):
    version_code:     Optional[str]  = None
    name:             Optional[str]  = None
    description:      Optional[str]  = None
    product_id:       Optional[str]  = None
    property_type_id: Optional[str]  = None
    effective_date:   Optional[date] = None
    status:           Optional[str]  = None   # active | draft | archived


@app.get("/warranty-versions/{version_id}", tags=["Warranty Versions"])
def get_warranty_version(version_id: str):
    """ดึง Warranty Version รายเดียว"""
    try:
        r = (supabase.table("warranty_versions")
             .select("id, version_code, name, description, effective_date, status, "
                     "product(id, name_en), property_types(id, name_th), "
                     "asset_scopes(id, name_en)")
             .eq("id", version_id).single().execute())
    except Exception:
        raise HTTPException(status_code=404, detail=f"ไม่พบ warranty_version id='{version_id}'")
    if not r.data:
        raise HTTPException(status_code=404, detail=f"ไม่พบ warranty_version id='{version_id}'")
    return _ok(r.data)


@app.patch("/warranty-versions/{version_id}", tags=["Warranty Versions"])
def update_warranty_version(version_id: str, body: WarrantyVersionUpdate):
    """อัปเดต Warranty Version (เฉพาะฟิลด์ที่ส่งมา)"""
    payload = {k: (str(v) if isinstance(v, date) else v)
               for k, v in body.model_dump(exclude_none=True).items()}
    if not payload:
        raise HTTPException(status_code=400, detail="ไม่มีฟิลด์ให้อัปเดต")
    try:
        result = (supabase.table("warranty_versions")
                  .update(payload).eq("id", version_id).execute())
        if not result.data:
            raise HTTPException(status_code=404, detail=f"ไม่พบ warranty_version id='{version_id}'")
        return _ok(result.data[0])
    except HTTPException:
        raise
    except Exception as e:
        raise HTTPException(status_code=500, detail=str(e))


@app.delete("/warranty-versions/{version_id}", tags=["Warranty Versions"])
def delete_warranty_version(version_id: str):
    """Soft-delete Warranty Version (เปลี่ยน status เป็น 'archived')"""
    try:
        result = (supabase.table("warranty_versions")
                  .update({"status": "archived"}).eq("id", version_id).execute())
        if not result.data:
            raise HTTPException(status_code=404, detail=f"ไม่พบ warranty_version id='{version_id}'")
        return _ok(result.data[0])
    except HTTPException:
        raise
    except Exception as e:
        raise HTTPException(status_code=500, detail=str(e))


# ─── Master Data ─────────────────────────────────────────────

@app.get("/warranty-types", tags=["Master Data"])
def list_warranty_types():
    """รายการประเภทการรับประกัน (warranty_types)"""
    try:
        r = (supabase.table("warranty_types")
             .select("id, name_th, name_en, description")
             .order("name_th").execute())
        return _ok(r.data or [])
    except Exception as e:
        raise HTTPException(status_code=500, detail=str(e))


@app.get("/property-types", tags=["Master Data"])
def list_property_types():
    """รายการประเภททรัพย์สิน (property_types เช่น คอนโด/บ้านเดี่ยว/ทาวน์โฮม)"""
    try:
        r = (supabase.table("property_types")
             .select("id, name_th, name_en")
             .order("name_th").execute())
        return _ok(r.data or [])
    except Exception as e:
        raise HTTPException(status_code=500, detail=str(e))


@app.get("/asset-scopes", tags=["Master Data"])
def list_asset_scopes():
    """รายการขอบเขตทรัพย์สิน (asset_scopes เช่น UNIT / COMMON_AREA)"""
    try:
        r = (supabase.table("asset_scopes")
             .select("id, name_en, name_th, description")
             .order("name_en").execute())
        return _ok(r.data or [])
    except Exception as e:
        raise HTTPException(status_code=500, detail=str(e))


@app.post("/warranty-versions", status_code=201, tags=["Warranty Versions"])
def create_warranty_version(body: WarrantyVersionCreate):
    """
    สร้าง Warranty Version ใหม่

    ตัวอย่าง: สร้าง SENA-CONDO-V4.0 มีผลตั้งแต่ 1 มิ.ย. 2568
    → ยูนิตที่โอนหลังวันนั้นจะ auto-assign version นี้ (ผ่าน `/units/{id}/assign-warranty-version`)
    """
    payload = {k: (str(v) if isinstance(v, date) else v)
               for k, v in body.model_dump(exclude_none=True).items()}
    try:
        result = supabase.table("warranty_versions").insert(payload).execute()
        return _ok(result.data[0])
    except Exception as e:
        raise HTTPException(status_code=500, detail=str(e))


# ─── Units — Assign Warranty Version ───────────────────────────

@app.post("/units/{unit_id}/assign-warranty-version", tags=["Projects & Units"])
def assign_warranty_version(
    unit_id: str,
    force:   bool = Query(False, description="True = เปลี่ยนแม้มี warranty_version_id อยู่แล้ว"),
):
    """
    คำนวณและ assign warranty_version_id ที่ถูกต้องให้ยูนิต

    **Logic:**
    - base_date ขึ้นกับ sale_type: `sena`→transfer_date, `livnex`→move_in_date, `rentnex`→lease_start_date
    - ค้นหา version ล่าสุดที่ `effective_date ≤ base_date` และตรงกับ product + property_type
    - ถ้ายูนิตมี warranty_version_id อยู่แล้ว ต้องส่ง `force=true` เพื่อเปลี่ยน
    """
    try:
        unit = (supabase.table("units")
                .select("id, sale_type, warranty_version_id, "
                        "transfer_date, move_in_date, lease_start_date, "
                        "projects!inner(property_type_id)")
                .eq("id", unit_id).single().execute())
        if not unit.data:
            raise HTTPException(status_code=404, detail=f"ไม่พบยูนิต id='{unit_id}'")

        row = unit.data
        if row.get("warranty_version_id") and not force:
            return {"success": True, "message": "ยูนิตมี warranty_version_id อยู่แล้ว (ส่ง force=true เพื่อเปลี่ยน)",
                    "warranty_version_id": row["warranty_version_id"]}

        sale_type  = (row.get("sale_type") or "").lower()
        date_field = _BASE_DATE_FIELD.get(sale_type)
        base_date  = row.get(date_field) if date_field else None
        brand_name = _SALE_TYPE_TO_BRAND.get(sale_type)
        prop_type  = (row.get("projects") or {}).get("property_type_id")

        if not base_date:
            raise HTTPException(status_code=400,
                detail=f"ไม่พบ {date_field or 'base_date'} สำหรับยูนิตนี้ — ต้องตั้งค่าก่อน")
        if not brand_name:
            raise HTTPException(status_code=400, detail=f"sale_type '{sale_type}' ไม่รู้จัก — ต้องเป็น sena / livnex / rentnex")

        # หา product_id จาก brand_name
        product_row = (supabase.table("product")
                       .select("id")
                       .eq("name_en", brand_name)
                       .single().execute())
        product_id = product_row.data["id"] if product_row.data else None

        q = (supabase.table("warranty_versions")
             .select("id, version_code, effective_date")
             .eq("status", "active")
             .lte("effective_date", base_date)
             .order("effective_date", desc=True)
             .limit(1))
        if product_id:
            q = q.eq("product_id", product_id)
        if prop_type:
            q = q.eq("property_type_id", prop_type)

        ver = q.execute()
        if not ver.data:
            raise HTTPException(status_code=404,
                detail="ไม่พบ warranty version ที่ตรงกับเงื่อนไข (product + property_type + effective_date)")

        new_version_id = ver.data[0]["id"]
        supabase.table("units").update({"warranty_version_id": new_version_id}).eq("id", unit_id).execute()

        return {"success": True,
                "warranty_version_id": new_version_id,
                "version_code": ver.data[0]["version_code"],
                "base_date": base_date,
                "base_date_field": date_field}
    except HTTPException:
        raise
    except Exception as e:
        raise HTTPException(status_code=500, detail=str(e))
