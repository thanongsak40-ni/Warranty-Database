-- ============================================================
-- WARRANTY DATABASE  —  SENA / LivNex / RentNex
-- 022_repair_requests.sql
--
-- ตาราง repair_requests สำหรับรับข้อมูลแจ้งซ่อมจาก frontend ภายนอก
-- ============================================================

BEGIN;

CREATE TYPE repair_status_enum AS ENUM (
    'pending',       -- รอดำเนินการ
    'acknowledged',  -- รับเรื่องแล้ว
    'in_progress',   -- อยู่ระหว่างซ่อม
    'completed',     -- ซ่อมเสร็จแล้ว
    'rejected',      -- ปฏิเสธ (ไม่อยู่ในประกัน / ข้อมูลไม่ครบ)
    'cancelled'      -- ยกเลิกโดยผู้แจ้ง
);

CREATE TABLE repair_requests (
    id                  UUID               PRIMARY KEY DEFAULT gen_random_uuid(),
    -- ข้อมูลยูนิต
    unit_id             UUID               NOT NULL REFERENCES units(id),
    -- ข้อมูลหมวดหมู่
    subcategory_id      UUID               NOT NULL REFERENCES subcategories(id),
    symptom_id          UUID               REFERENCES issue_symptoms(id),  -- NULL ได้ถ้าเลือก "อื่น ๆ"
    symptom_other_text  TEXT,              -- กรณีเลือก is_other = TRUE
    -- สถานะ warranty ณ วันแจ้ง (snapshot)
    warranty_status_at_request  VARCHAR(20),  -- 'active' | 'expired' | 'extended'
    warranty_type_at_request    VARCHAR(100), -- ชื่อ warranty_type ที่ครอบคลุม
    -- ข้อมูลจากผู้แจ้ง
    reporter_name       VARCHAR(200),
    reporter_contact    VARCHAR(200),      -- เบอร์โทร / email
    description         TEXT,             -- รายละเอียดเพิ่มเติม
    photo_urls          TEXT[],           -- URLs รูปภาพ
    -- tracking
    status              repair_status_enum NOT NULL DEFAULT 'pending',
    status_note         TEXT,             -- หมายเหตุเมื่อเปลี่ยนสถานะ
    assigned_to         VARCHAR(200),     -- ชื่อช่าง / ทีมที่รับงาน
    scheduled_date      DATE,            -- วันนัดซ่อม
    completed_date      DATE,            -- วันซ่อมเสร็จ
    -- source tracking
    source_system       VARCHAR(100),     -- ชื่อระบบที่ส่งมา เช่น 'livnex-app', 'sena-portal'
    external_ref_id     VARCHAR(200),     -- reference ID จากระบบต้นทาง
    -- metadata
    created_at          TIMESTAMPTZ       NOT NULL DEFAULT NOW(),
    updated_at          TIMESTAMPTZ       NOT NULL DEFAULT NOW()
);

CREATE INDEX idx_repair_requests_unit      ON repair_requests (unit_id);
CREATE INDEX idx_repair_requests_status    ON repair_requests (status);
CREATE INDEX idx_repair_requests_created   ON repair_requests (created_at);
CREATE INDEX idx_repair_requests_subcategory ON repair_requests (subcategory_id);

CREATE TRIGGER trg_repair_requests_updated_at
    BEFORE UPDATE ON repair_requests
    FOR EACH ROW EXECUTE FUNCTION fn_set_updated_at();

-- Audit log trigger
CREATE OR REPLACE FUNCTION fn_audit_repair_requests()
RETURNS TRIGGER AS $$
BEGIN
    IF TG_OP = 'INSERT' THEN
        INSERT INTO audit_log (table_name, record_id, action, new_data)
        VALUES ('repair_requests', NEW.id, 'INSERT', to_jsonb(NEW));
    ELSIF TG_OP = 'UPDATE' THEN
        INSERT INTO audit_log (table_name, record_id, action, old_data, new_data)
        VALUES ('repair_requests', NEW.id, 'UPDATE', to_jsonb(OLD), to_jsonb(NEW));
    END IF;
    RETURN NEW;
END;
$$ LANGUAGE plpgsql;

CREATE TRIGGER trg_audit_repair_requests
    AFTER INSERT OR UPDATE ON repair_requests
    FOR EACH ROW EXECUTE FUNCTION fn_audit_repair_requests();

COMMIT;
