-- ============================================================
-- WARRANTY DATABASE — SENA / LivNex / RentNex
-- 026_db_data_cleanup.sql
--
-- ทำความสะอาด + ปรับข้อมูลให้สอดคล้องกับ API ทั้งหมด:
--
--   Step 1: Refresh warranty_status + days_remaining (ทุก 832 rows)
--   Step 2: Backfill policy_rule_id (86 rows ที่ match unique)
--   Step 3: แก้ sale_type ของ BUNVI units 0706/0905 → 'sena'
--   Step 4: ตรวจ/แก้ projects ที่ไม่มี sale_type
--   Step 5: อัปเดต get_warranty_status RPC ให้ support
--           project_code filter และ house_number filter
-- ============================================================

BEGIN;

-- ─── Step 1: Refresh warranty_status ──────────────────────────
-- คำนวณ days_remaining และ warranty_status ใหม่ทั้งหมด
-- ใช้ CURRENT_DATE ของ Supabase (UTC+7 ใน DB = UTC)
UPDATE unit_warranty_coverages
SET
    days_remaining  = (COALESCE(extended_expiry_date, expiry_date) - CURRENT_DATE)::INT,
    warranty_status = CASE
        WHEN (COALESCE(extended_expiry_date, expiry_date) - CURRENT_DATE) > 90 THEN 'active'
        WHEN (COALESCE(extended_expiry_date, expiry_date) - CURRENT_DATE) BETWEEN 0 AND 90 THEN 'expiring_soon'
        ELSE 'expired'
    END,
    updated_at = NOW()
WHERE expiry_date IS NOT NULL;

-- ─── Step 2: Backfill policy_rule_id (unique match only) ──────
-- Match: unit.policy_version_id + coverage.warranty_type_id
--        + coverage.duration_value + coverage.duration_unit
--        + rule.asset_scope_id = UNIT
-- เงื่อนไข: ต้องได้ 1 rule เท่านั้น (unique)
WITH unit_scope AS (
    SELECT id FROM asset_scopes WHERE name_en = 'UNIT' LIMIT 1
),
unique_rule_match AS (
    SELECT
        c.id AS coverage_id,
        MIN(wr.id::TEXT)::UUID AS rule_id,   -- เลือก rule แรก (กรณีที่ match unique แน่ๆ)
        COUNT(wr.id) AS match_count
    FROM unit_warranty_coverages c
    JOIN units u ON u.id = c.unit_id
    JOIN warranty_policy_rules wr
        ON  wr.policy_version_id = u.policy_version_id
        AND wr.warranty_type_id  = c.warranty_type_id
        AND wr.duration_value    = c.duration_value
        AND wr.duration_unit     = c.duration_unit
        AND wr.asset_scope_id    = (SELECT id FROM unit_scope)
        AND wr.is_active         = TRUE
    WHERE c.policy_rule_id IS NULL
    GROUP BY c.id
    HAVING COUNT(wr.id) = 1  -- เลือกเฉพาะที่ match unique
)
UPDATE unit_warranty_coverages c
SET policy_rule_id = urm.rule_id,
    updated_at     = NOW()
FROM unique_rule_match urm
WHERE c.id = urm.coverage_id;

-- ─── Step 3: แก้ sale_type ของ BUNVI units 0706/0905 ──────────
-- BUNVI = ปีติ สุขุมวิท 101 (SENA product) แต่ units 0706/0905
-- ถูก import มาพร้อม sale_type='livnex' ซึ่งผิด
UPDATE units
SET sale_type  = 'sena',
    updated_at = NOW()
WHERE unit_number IN ('0706', '0905')
  AND project_id = (
    SELECT id FROM projects WHERE project_code = 'BUNVI' LIMIT 1
  )
  AND sale_type = 'livnex';

-- ─── Step 4: แก้ projects ที่ sale_type ยังผิด ────────────────
-- sync sale_type ตาม project_code prefix (ถ้ายังไม่ตรง)
UPDATE projects SET sale_type = 'livnex'
WHERE (project_code ILIKE 'LVNX%' OR project_code ILIKE 'LV-%')
  AND sale_type <> 'livnex';

UPDATE projects SET sale_type = 'rentnex'
WHERE (project_code ILIKE 'RTNX%' OR project_code ILIKE 'RT-%')
  AND sale_type <> 'rentnex';

-- ─── Step 5: อัปเดต get_warranty_status RPC ──────────────────
-- เพิ่ม support สำหรับ:
--   p_project_code  — filter ด้วย project_code แทน UUID
--   p_house_number  — filter ด้วย house_number
--   expiring_soon_days — แสดง warranty_status ที่ถูกต้อง (expiring_soon ≤90 วัน)
-- ก่อนหน้านี้: รับแค่ p_project_id + p_unit_number

CREATE OR REPLACE FUNCTION get_warranty_status(
    p_project_id    UUID    DEFAULT NULL,
    p_unit_number   VARCHAR DEFAULT NULL,
    p_project_code  VARCHAR DEFAULT NULL,
    p_house_number  VARCHAR DEFAULT NULL
)
RETURNS JSON
LANGUAGE plpgsql STABLE SECURITY DEFINER AS $$
DECLARE
    v_result     JSON;
    v_project_id UUID := p_project_id;
BEGIN
    -- Resolve project_code → project_id
    IF p_project_code IS NOT NULL AND v_project_id IS NULL THEN
        SELECT id INTO v_project_id
        FROM projects
        WHERE UPPER(project_code) = UPPER(p_project_code)
        LIMIT 1;
    END IF;

    SELECT COALESCE(json_agg(row_json ORDER BY project_code, unit_number, sort_order), '[]'::JSON)
    INTO v_result
    FROM (
        SELECT json_build_object(
            'project_code',   p.project_code,
            'name_en',        p.name_en,
            'name_th',        p.name_th,
            'unit_number',    u.unit_number,
            'house_number',   u.house_number,
            'sale_type',      u.sale_type::TEXT,
            'property_type',  pt.name_th,
            'transfer_date',  u.transfer_date,
            'move_in_date',   u.move_in_date,
            'base_date',      c.base_date,
            'owner_name',     u.owner_name,
            'owner_contact',  u.owner_contact,
            'warranty_type',  wt.name_th,
            'warranty_status',
                CASE
                    WHEN (COALESCE(c.extended_expiry_date, c.expiry_date) - CURRENT_DATE) > 90
                        THEN 'active'
                    WHEN (COALESCE(c.extended_expiry_date, c.expiry_date) - CURRENT_DATE) BETWEEN 0 AND 90
                        THEN 'expiring_soon'
                    ELSE 'expired'
                END,
            'expiry_date',    COALESCE(c.extended_expiry_date, c.expiry_date),
            'days_remaining', (COALESCE(c.extended_expiry_date, c.expiry_date) - CURRENT_DATE)
        )                      AS row_json,
        p.project_code,
        u.unit_number,
        wt.display_order       AS sort_order
        FROM units u
        JOIN projects p                ON p.id  = u.project_id
        JOIN property_types pt         ON pt.id = p.property_type_id
        JOIN unit_warranty_coverages c ON c.unit_id = u.id
        JOIN warranty_types wt         ON wt.id = c.warranty_type_id
        WHERE u.is_active = TRUE
          AND (v_project_id  IS NULL OR p.id = v_project_id)
          AND (p_unit_number IS NULL OR u.unit_number  = p_unit_number
                                    OR u.house_number  = p_unit_number)
          AND (p_house_number IS NULL OR u.house_number = p_house_number)
    ) sub;

    RETURN v_result;
END;
$$;

GRANT EXECUTE ON FUNCTION get_warranty_status(UUID, VARCHAR, VARCHAR, VARCHAR) TO anon;
GRANT EXECUTE ON FUNCTION get_warranty_status(UUID, VARCHAR, VARCHAR, VARCHAR) TO authenticated;

-- ─── Step 6: อัปเดต get_warranty_status_by_subcategory ────────
-- เพิ่ม: ถ้า subcategory อยู่ใน COMMON_AREA scope → return [] พร้อม note
-- ปรับ: เพิ่ม expiring_soon status

CREATE OR REPLACE FUNCTION get_warranty_status_by_subcategory(
    p_subcategory_id  UUID,
    p_project_id      UUID    DEFAULT NULL,
    p_unit_number     VARCHAR DEFAULT NULL,
    p_house_number    VARCHAR DEFAULT NULL
)
RETURNS JSON
LANGUAGE plpgsql STABLE SECURITY DEFINER AS $$
DECLARE
    v_result     JSON;
    v_scope_name VARCHAR;
BEGIN
    -- ตรวจสอบว่า subcategory นี้เป็น UNIT หรือ COMMON_AREA scope
    SELECT s.name_en INTO v_scope_name
    FROM subcategories sc
    JOIN main_categories mc ON mc.id = sc.main_category_id
    JOIN asset_scopes s     ON s.id  = mc.asset_scope_id
    WHERE sc.id = p_subcategory_id;

    -- ถ้าเป็น COMMON_AREA → return empty array (ใช้ /common-area endpoints แทน)
    IF v_scope_name = 'COMMON_AREA' THEN
        RETURN '[]'::JSON;
    END IF;

    SELECT COALESCE(json_agg(row_json ORDER BY project_code, unit_number), '[]'::JSON)
    INTO v_result
    FROM (
        SELECT DISTINCT ON (u.id)
            json_build_object(
                'project_code',         p.project_code,
                'project_name_th',      p.name_th,
                'unit_number',          u.unit_number,
                'house_number',         u.house_number,
                'owner_name',           u.owner_name,
                'owner_contact',        u.owner_contact,
                'subcategory_id',       sc.id,
                'subcategory_name',     sc.name_th,
                'warranty_type',        wt.name_th,
                'warranty_status',      CASE
                    WHEN (COALESCE(c.extended_expiry_date, c.expiry_date) - CURRENT_DATE) > 90 THEN 'active'
                    WHEN (COALESCE(c.extended_expiry_date, c.expiry_date) - CURRENT_DATE) BETWEEN 0 AND 90 THEN 'expiring_soon'
                    ELSE 'expired'
                END,
                'base_date',            c.base_date,
                'base_date_type',       bdt.name_th,
                'expiry_date',          COALESCE(c.extended_expiry_date, c.expiry_date),
                'extended_expiry_date', c.extended_expiry_date,
                'days_remaining',       (COALESCE(c.extended_expiry_date, c.expiry_date) - CURRENT_DATE),
                'duration_value',       c.duration_value,
                'duration_unit',        c.duration_unit::TEXT
            ) AS row_json,
            p.project_code,
            u.unit_number
        FROM units u
        JOIN projects p ON p.id = u.project_id
        JOIN unit_warranty_coverages c ON c.unit_id = u.id
        JOIN warranty_types wt ON wt.id = c.warranty_type_id
        JOIN base_date_types bdt ON bdt.id = c.base_date_type_id
        JOIN warranty_policy_rules wr
            ON  wr.warranty_type_id   = c.warranty_type_id
            AND wr.policy_version_id  = u.policy_version_id
            AND wr.subcategory_id     = p_subcategory_id
            AND wr.is_active          = TRUE
        JOIN subcategories sc ON sc.id = wr.subcategory_id
        WHERE u.is_active = TRUE
          AND (p_project_id   IS NULL OR p.id           = p_project_id)
          AND (p_unit_number  IS NULL OR u.unit_number  = p_unit_number
                                     OR u.house_number  = p_unit_number)
          AND (p_house_number IS NULL OR u.house_number = p_house_number)
        ORDER BY
            u.id,
            COALESCE(c.extended_expiry_date, c.expiry_date) DESC NULLS LAST
    ) sub;

    RETURN v_result;
END;
$$;

GRANT EXECUTE ON FUNCTION get_warranty_status_by_subcategory(UUID, UUID, VARCHAR, VARCHAR) TO anon;
GRANT EXECUTE ON FUNCTION get_warranty_status_by_subcategory(UUID, UUID, VARCHAR, VARCHAR) TO authenticated;

-- ─── Step 7: อัปเดต get_warranty_duration_by_subcategory ─────
-- เพิ่ม expiring_soon status

CREATE OR REPLACE FUNCTION get_warranty_duration_by_subcategory(
    p_subcategory_id  UUID,
    p_project_id      UUID    DEFAULT NULL,
    p_unit_number     VARCHAR DEFAULT NULL,
    p_house_number    VARCHAR DEFAULT NULL
)
RETURNS JSON
LANGUAGE plpgsql STABLE SECURITY DEFINER AS $$
DECLARE
    v_result     JSON;
    v_scope_name VARCHAR;
BEGIN
    -- ตรวจ scope
    SELECT s.name_en INTO v_scope_name
    FROM subcategories sc
    JOIN main_categories mc ON mc.id = sc.main_category_id
    JOIN asset_scopes s     ON s.id  = mc.asset_scope_id
    WHERE sc.id = p_subcategory_id;

    IF v_scope_name = 'COMMON_AREA' THEN
        RETURN '[]'::JSON;
    END IF;

    SELECT COALESCE(json_agg(row_json ORDER BY project_code, unit_number), '[]'::JSON)
    INTO v_result
    FROM (
        SELECT DISTINCT ON (u.id)
            json_build_object(
                'project_code',     p.project_code,
                'project_name_th',  p.name_th,
                'unit_number',      u.unit_number,
                'house_number',     u.house_number,
                'owner_name',       u.owner_name,
                'subcategory_id',   sc.id,
                'subcategory_name', sc.name_th,
                'warranty_type',    wt.name_th,
                'duration_value',   wr.duration_value,
                'duration_unit',    wr.duration_unit::TEXT,
                'base_date_type',   bdt.name_th,
                'policy_version',   pv.version_code,
                'condition_group',  wr.condition_group,
                'sla_days',         wr.sla_days,
                'notes',            wr.notes
            ) AS row_json,
            p.project_code,
            u.unit_number
        FROM units u
        JOIN projects p                   ON p.id = u.project_id
        JOIN warranty_policy_rules wr
            ON  wr.policy_version_id = u.policy_version_id
            AND wr.subcategory_id    = p_subcategory_id
            AND wr.is_active         = TRUE
        JOIN warranty_types wt             ON wt.id  = wr.warranty_type_id
        JOIN warranty_policy_versions pv   ON pv.id  = wr.policy_version_id
        JOIN base_date_types bdt           ON bdt.id = wr.base_date_type_id
        JOIN subcategories sc              ON sc.id  = wr.subcategory_id
        WHERE u.is_active = TRUE
          AND (p_project_id   IS NULL OR p.id           = p_project_id)
          AND (p_unit_number  IS NULL OR u.unit_number  = p_unit_number
                                     OR u.house_number  = p_unit_number)
          AND (p_house_number IS NULL OR u.house_number = p_house_number)
        ORDER BY
            u.id,
            CASE wr.duration_unit
                WHEN 'year'  THEN wr.duration_value * 365
                WHEN 'month' THEN wr.duration_value * 30
                ELSE wr.duration_value
            END DESC
    ) sub;

    RETURN v_result;
END;
$$;

GRANT EXECUTE ON FUNCTION get_warranty_duration_by_subcategory(UUID, UUID, VARCHAR, VARCHAR) TO anon;
GRANT EXECUTE ON FUNCTION get_warranty_duration_by_subcategory(UUID, UUID, VARCHAR, VARCHAR) TO authenticated;

-- ─── Step 8: อัปเดต v_common_area_warranty_status view ───────
-- เพิ่ม expiring_soon + subcategory context (warranty_type_id)
DROP VIEW IF EXISTS v_common_area_warranty_status;
CREATE VIEW v_common_area_warranty_status AS
SELECT
    c.id,
    c.warranty_type_id,
    p.id                                                                AS project_id,
    p.project_code,
    p.name_th                                                           AS project_name,
    p.sale_type::TEXT,
    prod.name_th                                                        AS brand,
    pt.name_th                                                          AS property_type,
    wt.name_th                                                          AS warranty_type,
    wt.code                                                             AS warranty_type_code,
    c.base_date,
    c.expiry_date,
    c.extended_expiry_date,
    COALESCE(c.extended_expiry_date, c.expiry_date)                    AS effective_expiry,
    CASE
        WHEN (COALESCE(c.extended_expiry_date, c.expiry_date) - CURRENT_DATE) > 90  THEN 'active'
        WHEN (COALESCE(c.extended_expiry_date, c.expiry_date) - CURRENT_DATE) BETWEEN 0 AND 90 THEN 'expiring_soon'
        ELSE 'expired'
    END                                                                 AS warranty_status,
    (COALESCE(c.extended_expiry_date, c.expiry_date) - CURRENT_DATE)  AS days_remaining,
    c.duration_value,
    c.duration_unit::TEXT                                               AS duration_unit,
    c.notes
FROM  project_common_area_coverages c
JOIN  projects       p    ON p.id            = c.project_id
JOIN  product        prod ON LOWER(prod.name_en) = p.sale_type::TEXT
JOIN  property_types pt   ON pt.id           = p.property_type_id
JOIN  warranty_types wt   ON wt.id           = c.warranty_type_id;

COMMIT;
