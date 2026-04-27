-- ============================================================
-- centerwarranty_grant.sql
-- ให้ DBA (root) รันไฟล์นี้ก่อน 1 ครั้งเท่านั้น
-- เพื่อให้ warranty01 มีสิทธิ์สร้าง table และใช้งานได้
-- ============================================================

-- 1. ให้สิทธิ์ CREATE บน public schema
GRANT CREATE ON SCHEMA public TO warranty01;

-- 2. ให้สิทธิ์ USAGE บน public schema
GRANT USAGE ON SCHEMA public TO warranty01;

-- 3. ให้สิทธิ์ทุก table ที่มีอยู่และที่จะสร้างในอนาคต
GRANT ALL PRIVILEGES ON ALL TABLES IN SCHEMA public TO warranty01;
ALTER DEFAULT PRIVILEGES IN SCHEMA public GRANT ALL ON TABLES TO warranty01;

-- 4. ให้สิทธิ์ SEQUENCE (ถ้ามี)
GRANT ALL PRIVILEGES ON ALL SEQUENCES IN SCHEMA public TO warranty01;
ALTER DEFAULT PRIVILEGES IN SCHEMA public GRANT ALL ON SEQUENCES TO warranty01;

-- 5. ให้สิทธิ์ FUNCTION
GRANT ALL PRIVILEGES ON ALL FUNCTIONS IN SCHEMA public TO warranty01;
ALTER DEFAULT PRIVILEGES IN SCHEMA public GRANT ALL ON FUNCTIONS TO warranty01;

-- verify
SELECT has_schema_privilege('warranty01', 'public', 'CREATE') AS can_create;
