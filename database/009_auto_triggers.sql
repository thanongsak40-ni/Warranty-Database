-- ============================================================
--  009_auto_triggers.sql
--  Auto-compute days_remaining + warranty_status
--
--  warranty_status values:
--    'active'         — ยังไม่หมดประกัน และเหลือ > 90 วัน
--    'expiring_soon'  — เหลือ 0-90 วัน
--    'expired'        — หมดประกันแล้ว (days_remaining < 0)
--
--  Update flow:
--    1. Trigger BEFORE INSERT/UPDATE → set ทันทีเมื่อมีการเขียนข้อมูล
--    2. fn_refresh_coverage_status() → เรียกทุกวัน (pg_cron)
--       เพื่ออัพเดท days_remaining ที่ลดลงตามเวลา
-- ============================================================

BEGIN;

-- ─────────────────────────────────────────────────────────────
--  Step 1: เพิ่ม columns (ถ้ายังไม่มี)
-- ─────────────────────────────────────────────────────────────
ALTER TABLE unit_warranty_coverages
    ADD COLUMN IF NOT EXISTS days_remaining  INT,
    ADD COLUMN IF NOT EXISTS warranty_status VARCHAR(20);

-- ─────────────────────────────────────────────────────────────
--  Step 2: Helper function (คำนวณ status จาก effective_expiry)
-- ─────────────────────────────────────────────────────────────
CREATE OR REPLACE FUNCTION fn_coverage_status_from_date(p_expiry DATE)
RETURNS VARCHAR(20) LANGUAGE sql IMMUTABLE AS $$
    SELECT CASE
        WHEN p_expiry < CURRENT_DATE                              THEN 'expired'
        WHEN p_expiry <= CURRENT_DATE + INTERVAL '90 days'       THEN 'expiring_soon'
        ELSE                                                           'active'
    END;
$$;

-- ─────────────────────────────────────────────────────────────
--  Step 3: Trigger function — set ทันทีเมื่อ INSERT/UPDATE
-- ─────────────────────────────────────────────────────────────
CREATE OR REPLACE FUNCTION fn_compute_coverage_status()
RETURNS TRIGGER LANGUAGE plpgsql AS $$
DECLARE
    v_effective DATE;
BEGIN
    v_effective := COALESCE(NEW.extended_expiry_date, NEW.expiry_date);
    NEW.days_remaining  := (v_effective - CURRENT_DATE)::INT;
    NEW.warranty_status := fn_coverage_status_from_date(v_effective);
    RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS trg_compute_coverage_status ON unit_warranty_coverages;
CREATE TRIGGER trg_compute_coverage_status
BEFORE INSERT OR UPDATE OF expiry_date, extended_expiry_date
ON unit_warranty_coverages
FOR EACH ROW
EXECUTE FUNCTION fn_compute_coverage_status();

-- ─────────────────────────────────────────────────────────────
--  Step 4: Daily refresh function
--  เรียกทุกวันตอนเที่ยงคืนเพื่ออัพเดท days_remaining ที่ลดลง
--  ตั้ง pg_cron: SELECT cron.schedule('0 0 * * *', 'SELECT fn_refresh_coverage_status()');
-- ─────────────────────────────────────────────────────────────
CREATE OR REPLACE FUNCTION fn_refresh_coverage_status()
RETURNS void LANGUAGE plpgsql AS $$
DECLARE
    v_updated INT;
BEGIN
    UPDATE unit_warranty_coverages
    SET
        days_remaining  = (COALESCE(extended_expiry_date, expiry_date) - CURRENT_DATE)::INT,
        warranty_status = fn_coverage_status_from_date(COALESCE(extended_expiry_date, expiry_date)),
        updated_at      = NOW()
    WHERE
        -- อัพเดทเฉพาะแถวที่ค่าไม่ตรงกับปัจจุบัน (ลด I/O)
        days_remaining IS DISTINCT FROM (COALESCE(extended_expiry_date, expiry_date) - CURRENT_DATE)::INT
     OR warranty_status IS DISTINCT FROM fn_coverage_status_from_date(COALESCE(extended_expiry_date, expiry_date));

    GET DIAGNOSTICS v_updated = ROW_COUNT;
    RAISE NOTICE 'fn_refresh_coverage_status: updated % rows at %', v_updated, NOW();
END;
$$;

-- ─────────────────────────────────────────────────────────────
--  Step 5: Populate existing rows ทันที
-- ─────────────────────────────────────────────────────────────
UPDATE unit_warranty_coverages
SET
    days_remaining  = (COALESCE(extended_expiry_date, expiry_date) - CURRENT_DATE)::INT,
    warranty_status = fn_coverage_status_from_date(COALESCE(extended_expiry_date, expiry_date)),
    updated_at      = NOW();

-- ─────────────────────────────────────────────────────────────
--  Step 6: Indexes เพื่อ query เร็ว
-- ─────────────────────────────────────────────────────────────
CREATE INDEX IF NOT EXISTS idx_coverages_days_remaining
    ON unit_warranty_coverages (days_remaining);

CREATE INDEX IF NOT EXISTS idx_coverages_warranty_status
    ON unit_warranty_coverages (warranty_status);

-- ─────────────────────────────────────────────────────────────
--  Permissions
-- ─────────────────────────────────────────────────────────────
GRANT EXECUTE ON FUNCTION fn_coverage_status_from_date(DATE)   TO authenticated;
GRANT EXECUTE ON FUNCTION fn_compute_coverage_status()         TO authenticated;
GRANT EXECUTE ON FUNCTION fn_refresh_coverage_status()         TO authenticated;

COMMIT;
