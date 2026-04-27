-- ============================================================
-- Migration 030: Mockup Common Area Warranty for BUNVI
-- โครงการ: ปีติ สุขุมวิท 101 (BUNVI)
-- วันจดทะเบียนอาคารชุด (base_date): 2022-03-15
-- ============================================================

DO $$
DECLARE
    v_project_id     UUID := '001c5012-a869-4599-b519-56cbafec0cf8';
    v_base_date      DATE := '2022-03-15';  -- วันจดทะเบียนอาคารชุด BUNVI

    -- warranty_type IDs (COMMON_AREA)
    v_structure      UUID := '5d3d9fa9-089a-4bc1-a03b-5b04df1310cb';  -- STRUCTURE
    v_arch_deco      UUID := '3cfde1e5-66f0-487b-a10e-1b81e1927ecf';  -- ARCHITECTURE_DECO
    v_equip_fix      UUID := '941a1e62-2fbf-45ca-b280-c135b32adc51';  -- EQUIPMENT_FIXTURE
    v_common_equip   UUID := '728a7b67-b486-4615-a04e-aeb225e046e6';  -- COMMON_EQUIPMENT
BEGIN
    -- ตรวจว่ายังไม่มีข้อมูลก่อน insert
    IF EXISTS (
        SELECT 1 FROM project_common_area_coverages
        WHERE project_id = v_project_id
    ) THEN
        RAISE NOTICE '⚠️  BUNVI CA coverages มีอยู่แล้ว ข้ามการ insert';
        RETURN;
    END IF;

    INSERT INTO project_common_area_coverages
        (project_id, warranty_type_id, base_date,
         duration_value, duration_unit, expiry_date, extended_expiry_date, notes)
    VALUES
    -- ─── STRUCTURE (โครงสร้างอาคาร) ─────────────────────────
    -- ประกัน 10 ปี ตาม พ.ร.บ. ควบคุมอาคาร
    (v_project_id, v_structure,    v_base_date, 10, 'year',
        v_base_date + INTERVAL '10 year', NULL,
        'โครงสร้างอาคาร — เสา คาน พื้น ผนังรับน้ำหนัก ฐานราก เสาเข็ม'),

    -- ─── ARCHITECTURE_DECO (สถาปัตยกรรมและตกแต่ง) ───────────
    -- ประกัน 2 ปี
    (v_project_id, v_arch_deco,    v_base_date,  2, 'year',
        v_base_date + INTERVAL '2 year', NULL,
        'ประตู หน้าต่าง ผนัง ฝ้าเพดาน วัสดุปูพื้น วัสดุปูหลังคา ราวระเบียง'),

    -- ─── EQUIPMENT_FIXTURE (อุปกรณ์และส่วนควบ) ──────────────
    -- ประกัน 2 ปี
    (v_project_id, v_equip_fix,    v_base_date,  2, 'year',
        v_base_date + INTERVAL '2 year', NULL,
        'ชุดสุขภัณฑ์ ก๊อกน้ำ อ่างล้างหน้า ชักโครก สายชำระ ฝักบัว วาล์วน้ำ'),

    -- ─── COMMON_EQUIPMENT (อุปกรณ์ส่วนกลาง) ─────────────────
    -- ประกัน 1 ปี (ลิฟท์, ระบบดับเพลิง มีสัญญาบำรุงรักษาแยก)
    (v_project_id, v_common_equip, v_base_date,  1, 'year',
        v_base_date + INTERVAL '1 year', NULL,
        'ลิฟท์โดยสาร ระบบดับเพลิงและป้องกันอัคคีภัย ระบบไฟฟ้าส่วนกลาง');

    RAISE NOTICE '✅ BUNVI CA coverages inserted: 4 rows';
    RAISE NOTICE '   base_date    = %', v_base_date;
    RAISE NOTICE '   STRUCTURE    = % (expiry: %)', v_base_date + INTERVAL '10 year', v_base_date + INTERVAL '10 year';
    RAISE NOTICE '   ARCH_DECO    = % (expiry: %)', v_base_date + INTERVAL '2 year',  v_base_date + INTERVAL '2 year';
    RAISE NOTICE '   EQUIP_FIX    = % (expiry: %)', v_base_date + INTERVAL '2 year',  v_base_date + INTERVAL '2 year';
    RAISE NOTICE '   COMMON_EQUIP = % (expiry: %)', v_base_date + INTERVAL '1 year',  v_base_date + INTERVAL '1 year';
END $$;
