-- Migration 032b: Drop overloaded get_warranty_status function (4-param version)
-- เหตุผล: มี 2 versions ที่ conflict กัน ลบ version เก่า (4 params) ออก

DROP FUNCTION IF EXISTS get_warranty_status(UUID, VARCHAR, VARCHAR, VARCHAR);
