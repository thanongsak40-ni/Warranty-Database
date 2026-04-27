-- Migration 034: ลบ extension_type ออกจาก warranty_extensions
-- เหตุผล: ระบบไม่ได้ทำ goodwill / ซ่อมหลังหมดประกัน มีแค่การขยายวันหมดประกันอย่างเดียว

ALTER TABLE warranty_extensions
    DROP COLUMN IF EXISTS extension_type;
