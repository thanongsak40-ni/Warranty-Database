-- ============================================================
-- 040_rpc_use_subcategory_direct.sql
-- แก้ RPC ให้ใช้ subcategories.warranty_type_id + policy_version_id
-- ตรงๆ (logic ปัจจุบัน) แทนการ JOIN ผ่าน warranty_policy_rules
--
-- ปัญหาเดิม: function JOIN ผ่าน warranty_policy_rules.subcategory_id
-- ทำให้หา warranty_type ไม่ได้สำหรับ subcategory ที่ไม่มี rule
--
-- Logic ใหม่:
--   subcategories.warranty_type_id  ← กำหนด warranty_type ของหมวดย่อย
--   subcategories.policy_version_id ← กำหนด version
--   warranty_policy_rules            ← ใช้สำหรับ duration/sla (optional JOIN)
-- ============================================================

-- ─── 1. get_warranty_status_by_subcategory ─────────────────────
CREATE OR REPLACE FUNCTION get_warranty_status_by_subcategory(
    p_subcategory_id UUID,
    p_project_id     UUID    DEFAULT NULL,
    p_unit_number    VARCHAR DEFAULT NULL,
    p_house_number   VARCHAR DEFAULT NULL
)
RETURNS JSON
LANGUAGE plpgsql STABLE SECURITY DEFINER AS $$
DECLARE
    v_result        JSON;
    v_scope_name    VARCHAR;
    v_wt_id         UUID;
    v_pv_id         UUID;
BEGIN
    -- ตรวจ scope + ดึง warranty_type_id / policy_version_id จาก subcategory
    SELECT s.name_en, sc.warranty_type_id, sc.policy_version_id
    INTO   v_scope_name, v_wt_id, v_pv_id
    FROM   subcategories sc
    JOIN   main_categories mc ON mc.id = sc.main_category_id
    JOIN   asset_scopes    s  ON s.id  = mc.asset_scope_id
    WHERE  sc.id = p_subcategory_id;

    -- COMMON_AREA → ใช้ /common-area endpoint แทน
    IF v_scope_name = 'COMMON_AREA' THEN
        RETURN '[]'::JSON;
    END IF;

    -- ยังไม่ได้ผูก warranty_type → return []
    IF v_wt_id IS NULL THEN
        RETURN '[]'::JSON;
    END IF;

    SELECT COALESCE(json_agg(row_json ORDER BY project_code, unit_number), '[]'::JSON)
    INTO v_result
    FROM (
        SELECT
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
                'warranty_type_code',   wt.code,
                'policy_version',       pv.version_code,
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
        JOIN projects p                    ON p.id = u.project_id
        JOIN subcategories sc              ON sc.id = p_subcategory_id
        JOIN warranty_types wt             ON wt.id = sc.warranty_type_id
        JOIN warranty_policy_versions pv   ON pv.id = sc.policy_version_id
        LEFT JOIN unit_warranty_coverages c
               ON c.unit_id = u.id
              AND c.warranty_type_id = sc.warranty_type_id
        LEFT JOIN base_date_types bdt      ON bdt.id = c.base_date_type_id
        WHERE u.is_active = TRUE
          -- ยูนิตต้องผูก policy_version เดียวกับ subcategory
          AND u.policy_version_id = sc.policy_version_id
          AND (p_project_id   IS NULL OR p.id           = p_project_id)
          AND (p_unit_number  IS NULL OR u.unit_number  = p_unit_number
                                     OR u.house_number  = p_unit_number)
          AND (p_house_number IS NULL OR u.house_number = p_house_number)
    ) sub;

    RETURN v_result;
END;
$$;

GRANT EXECUTE ON FUNCTION get_warranty_status_by_subcategory(UUID, UUID, VARCHAR, VARCHAR) TO anon;
GRANT EXECUTE ON FUNCTION get_warranty_status_by_subcategory(UUID, UUID, VARCHAR, VARCHAR) TO authenticated;


-- ─── 2. get_warranty_duration_by_subcategory ───────────────────
CREATE OR REPLACE FUNCTION get_warranty_duration_by_subcategory(
    p_subcategory_id UUID,
    p_project_id     UUID    DEFAULT NULL,
    p_unit_number    VARCHAR DEFAULT NULL,
    p_house_number   VARCHAR DEFAULT NULL
)
RETURNS JSON
LANGUAGE plpgsql STABLE SECURITY DEFINER AS $$
DECLARE
    v_result     JSON;
    v_scope_name VARCHAR;
    v_wt_id      UUID;
    v_pv_id      UUID;
BEGIN
    SELECT s.name_en, sc.warranty_type_id, sc.policy_version_id
    INTO   v_scope_name, v_wt_id, v_pv_id
    FROM   subcategories sc
    JOIN   main_categories mc ON mc.id = sc.main_category_id
    JOIN   asset_scopes    s  ON s.id  = mc.asset_scope_id
    WHERE  sc.id = p_subcategory_id;

    IF v_scope_name = 'COMMON_AREA' THEN
        RETURN '[]'::JSON;
    END IF;

    IF v_wt_id IS NULL OR v_pv_id IS NULL THEN
        RETURN '[]'::JSON;
    END IF;

    SELECT COALESCE(json_agg(row_json ORDER BY project_code, unit_number), '[]'::JSON)
    INTO v_result
    FROM (
        SELECT DISTINCT ON (u.id)
            json_build_object(
                'project_code',       p.project_code,
                'project_name_th',    p.name_th,
                'unit_number',        u.unit_number,
                'house_number',       u.house_number,
                'owner_name',         u.owner_name,
                'subcategory_id',     sc.id,
                'subcategory_name',   sc.name_th,
                'warranty_type',      wt.name_th,
                'warranty_type_code', wt.code,
                'duration_value',     wr.duration_value,
                'duration_unit',      wr.duration_unit::TEXT,
                'base_date_type',     bdt.name_th,
                'policy_version',     pv.version_code,
                'condition_group',    wr.condition_group,
                'sla_days',           wr.sla_days,
                'notes',              wr.notes
            ) AS row_json,
            p.project_code,
            u.unit_number
        FROM units u
        JOIN projects p                  ON p.id = u.project_id
        JOIN subcategories sc            ON sc.id = p_subcategory_id
        JOIN warranty_types wt           ON wt.id = sc.warranty_type_id
        JOIN warranty_policy_versions pv ON pv.id = sc.policy_version_id
        -- LEFT JOIN rules: ถ้าไม่มี rule ก็ยังแสดง subcategory ได้ (duration = null)
        LEFT JOIN warranty_policy_rules wr
               ON wr.policy_version_id = sc.policy_version_id
              AND wr.subcategory_id    = sc.id
              AND wr.warranty_type_id  = sc.warranty_type_id
              AND wr.is_active         = TRUE
        LEFT JOIN base_date_types bdt    ON bdt.id = wr.base_date_type_id
        WHERE u.is_active = TRUE
          AND u.policy_version_id = sc.policy_version_id
          AND (p_project_id   IS NULL OR p.id           = p_project_id)
          AND (p_unit_number  IS NULL OR u.unit_number  = p_unit_number
                                     OR u.house_number  = p_unit_number)
          AND (p_house_number IS NULL OR u.house_number = p_house_number)
        ORDER BY
            u.id,
            COALESCE(
                CASE wr.duration_unit
                    WHEN 'year'  THEN wr.duration_value * 365
                    WHEN 'month' THEN wr.duration_value * 30
                    ELSE wr.duration_value
                END, 0
            ) DESC
    ) sub;

    RETURN v_result;
END;
$$;

GRANT EXECUTE ON FUNCTION get_warranty_duration_by_subcategory(UUID, UUID, VARCHAR, VARCHAR) TO anon;
GRANT EXECUTE ON FUNCTION get_warranty_duration_by_subcategory(UUID, UUID, VARCHAR, VARCHAR) TO authenticated;
