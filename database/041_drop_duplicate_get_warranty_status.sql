-- ============================================================
-- 041_drop_duplicate_get_warranty_status.sql
--
-- ปัญหา: มี function overload ของ get_warranty_status ซ้อนกัน 2 signature
--        (p_project_id uuid, p_unit_number text)
--        (p_project_id uuid, p_unit_number character varying)
-- ทำให้ PostgREST เรียกไม่ได้: PGRST203 "Could not choose the best candidate"
--
-- แก้: drop overload แบบ text ทิ้ง ให้เหลือเฉพาะ varchar ตามที่ migration
-- 038_add_base_date_type_to_response.sql ตั้งใจไว้
-- ============================================================

DROP FUNCTION IF EXISTS public.get_warranty_status(p_project_id uuid, p_unit_number text);

-- verify: ต้องเหลือ signature เดียว (varchar)
DO $$
DECLARE v_count INT;
BEGIN
    SELECT COUNT(*) INTO v_count
    FROM pg_proc p
    JOIN pg_namespace n ON n.oid = p.pronamespace
    WHERE n.nspname = 'public' AND p.proname = 'get_warranty_status';

    IF v_count <> 1 THEN
        RAISE EXCEPTION 'Expected exactly 1 get_warranty_status signature, found %', v_count;
    END IF;
END $$;
