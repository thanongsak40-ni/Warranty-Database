-- ============================================================
-- grant_warranty01.sql
-- รัน script นี้ด้วย PostgreSQL superuser/admin
-- เพื่อให้ warranty01 มีสิทธิ์สร้างและจัดการ schema
--
-- Usage (รันบน DB server หรือผ่าน psql):
--   psql -h 172.22.24.10 -U postgres -d centerwarranty -f grant_warranty01.sql
-- ============================================================

-- Grant CREATE บน schema public
GRANT CREATE ON SCHEMA public TO warranty01;
GRANT USAGE  ON SCHEMA public TO warranty01;

-- Grant สิทธิ์ทั้งหมดบน objects ที่มีอยู่แล้ว
GRANT ALL PRIVILEGES ON ALL TABLES    IN SCHEMA public TO warranty01;
GRANT ALL PRIVILEGES ON ALL SEQUENCES IN SCHEMA public TO warranty01;
GRANT ALL PRIVILEGES ON ALL FUNCTIONS IN SCHEMA public TO warranty01;

-- Grant default privileges สำหรับ objects ที่สร้างใหม่ในอนาคต
ALTER DEFAULT PRIVILEGES IN SCHEMA public
    GRANT ALL ON TABLES    TO warranty01;
ALTER DEFAULT PRIVILEGES IN SCHEMA public
    GRANT ALL ON SEQUENCES TO warranty01;
ALTER DEFAULT PRIVILEGES IN SCHEMA public
    GRANT ALL ON FUNCTIONS TO warranty01;
