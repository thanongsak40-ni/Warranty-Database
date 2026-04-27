-- ============================================================
-- 008_migrate_to_uuid.sql
-- Migration: เปลี่ยน ID ทุก Table จาก SERIAL/INT เป็น UUID
-- ⚠️  Script นี้จะ DROP ทุกตาราง แล้วสร้างใหม่
--    รันตามลำดับ: 008 → 001 → 002 → 003 → 006 → 007
-- ============================================================

BEGIN;

-- ─── Drop functions (old INT signatures) ──────────────────
DROP FUNCTION IF EXISTS get_warranty_status(INT, VARCHAR) CASCADE;
DROP FUNCTION IF EXISTS fn_apply_extension(INT) CASCADE;
DROP FUNCTION IF EXISTS fn_check_warranty_coverage(INT, INT, DATE) CASCADE;
DROP FUNCTION IF EXISTS fn_generate_unit_coverages(INT) CASCADE;
DROP FUNCTION IF EXISTS fn_evaluate_condition_group(INT, INT, INT, INT) CASCADE;
DROP FUNCTION IF EXISTS fn_resolve_base_date(INT, VARCHAR) CASCADE;
DROP FUNCTION IF EXISTS fn_compute_expiry_date(DATE, NUMERIC, duration_unit_enum) CASCADE;
DROP FUNCTION IF EXISTS fn_validate_unit_dates() CASCADE;
DROP FUNCTION IF EXISTS fn_set_updated_at() CASCADE;

-- ─── Drop views ───────────────────────────────────────────
DROP VIEW IF EXISTS v_expiring_soon CASCADE;
DROP VIEW IF EXISTS v_unit_warranty_status CASCADE;

-- ─── Drop tables (most dependent first) ───────────────────
DROP TABLE IF EXISTS audit_log CASCADE;
DROP TABLE IF EXISTS warranty_extensions CASCADE;
DROP TABLE IF EXISTS unit_warranty_coverages CASCADE;
DROP TABLE IF EXISTS units CASCADE;
DROP TABLE IF EXISTS projects CASCADE;
DROP TABLE IF EXISTS warranty_policy_conditions CASCADE;
DROP TABLE IF EXISTS warranty_policy_rules CASCADE;
DROP TABLE IF EXISTS issue_symptoms CASCADE;
DROP TABLE IF EXISTS subcategories CASCADE;
DROP TABLE IF EXISTS main_categories CASCADE;
DROP TABLE IF EXISTS warranty_policy_versions CASCADE;
DROP TABLE IF EXISTS base_date_types CASCADE;
DROP TABLE IF EXISTS warranty_types CASCADE;
DROP TABLE IF EXISTS asset_scopes CASCADE;
DROP TABLE IF EXISTS property_types CASCADE;
DROP TABLE IF EXISTS product CASCADE;

-- ─── Drop ENUM types ──────────────────────────────────────
DROP TYPE IF EXISTS extension_status_enum CASCADE;
DROP TYPE IF EXISTS extension_type_enum CASCADE;
DROP TYPE IF EXISTS duration_unit_enum CASCADE;
DROP TYPE IF EXISTS policy_status_enum CASCADE;
DROP TYPE IF EXISTS sale_type_enum CASCADE;

COMMIT;
