-- ═══════════════════════════════════════════════════════════════════════════
-- 046: รวม Policy Version ส่วนกลาง 3 ตัว (SENA/LivNex/RentNex) → 1 ตัว
--      เพราะส่วนกลางไม่แยกตาม product
-- ═══════════════════════════════════════════════════════════════════════════

BEGIN;

-- ── 1) ลบ rules + PV ของ LivNex/RentNex ส่วนกลาง (เก็บไว้เฉพาะ SENA แล้ว rename) ──
DELETE FROM warranty_policy_rules
WHERE policy_version_id IN (
  SELECT id FROM warranty_policy_versions
  WHERE version_code IN ('LIVNEX_COMMON_V1', 'RENTNEX_COMMON_V1')
);

DELETE FROM warranty_policy_versions
WHERE version_code IN ('LIVNEX_COMMON_V1', 'RENTNEX_COMMON_V1');

-- ── 2) ปรับ SENA_COMMON_V1 → COMMON_V1 (PV กลาง ไม่ผูก product) ──────
UPDATE warranty_policy_versions
SET version_code = 'COMMON_V1',
    name         = 'นโยบายรับประกันส่วนกลาง V1.0',
    description  = 'ระยะประกันส่วนกลาง (ใช้ร่วมทุก product)',
    product_id   = NULL,
    updated_at   = NOW()
WHERE version_code = 'SENA_COMMON_V1';

-- ── 3) ตรวจสอบ ─────────────────────────────────────────────────────
DO $$
DECLARE n INT;
BEGIN
  SELECT COUNT(*) INTO n
  FROM warranty_policy_versions
  WHERE asset_scope_id = (SELECT id FROM asset_scopes WHERE name_en='COMMON_AREA');
  IF n <> 1 THEN RAISE EXCEPTION 'Expected 1 common PV, got %', n; END IF;
  RAISE NOTICE 'COMMON PV count: %', n;
END $$;

COMMIT;
