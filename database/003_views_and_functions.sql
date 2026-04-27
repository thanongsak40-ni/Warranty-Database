-- ============================================================
-- WARRANTY DATABASE  —  SENA / LivNex / RentNex
-- 003_views_and_functions.sql
-- Views สำหรับดูข้อมูล + Functions สำหรับคำนวณประกัน
-- ============================================================

BEGIN;

-- =========================================================
-- VIEW: v_unit_warranty_status
-- สถานะประกันปัจจุบันของทุกยูนิต (ใช้ dashboard)
-- =========================================================
CREATE OR REPLACE VIEW v_unit_warranty_status AS
SELECT
    u.id                    AS unit_id,
    p.project_code,
    p.name_th               AS project_name,
    u.unit_number,
    u.house_number,
    u.sale_type::TEXT,
    b.name_th               AS brand,
    pt.name_th              AS property_type,
    wt.name_th              AS warranty_type,
    c.base_date,
    c.expiry_date,
    COALESCE(c.extended_expiry_date, c.expiry_date) AS effective_expiry,
    CASE
        WHEN COALESCE(c.extended_expiry_date, c.expiry_date) >= CURRENT_DATE
            THEN 'active'
        ELSE 'expired'
    END                     AS warranty_status,
    COALESCE(c.extended_expiry_date, c.expiry_date) - CURRENT_DATE
                            AS days_remaining,
    u.owner_name,
    u.owner_contact,
    u.transfer_date,
    u.move_in_date,
    u.lease_start_date
FROM units u
JOIN projects              p  ON p.id  = u.project_id
JOIN product               b  ON LOWER(b.name_en) = u.sale_type::TEXT
JOIN property_types       pt  ON pt.id = p.property_type_id
JOIN unit_warranty_coverages c ON c.unit_id = u.id
JOIN warranty_types       wt  ON wt.id = c.warranty_type_id;

-- =========================================================
-- VIEW: v_expiring_soon
-- ยูนิตที่ประกันจะหมดภายใน 90 วัน (แจ้งเตือน)
-- =========================================================
CREATE OR REPLACE VIEW v_expiring_soon AS
SELECT *
FROM v_unit_warranty_status
WHERE warranty_status = 'active'
  AND days_remaining BETWEEN 0 AND 90
ORDER BY days_remaining ASC;

-- =========================================================
-- FUNCTION: fn_compute_expiry_date
-- คำนวณวันหมดประกันจากวันเริ่ม + ระยะเวลา
-- =========================================================
CREATE OR REPLACE FUNCTION fn_compute_expiry_date(
    p_base_date     DATE,
    p_duration      NUMERIC,
    p_unit          duration_unit_enum
) RETURNS DATE
LANGUAGE plpgsql IMMUTABLE AS $$
BEGIN
    RETURN CASE p_unit
        WHEN 'year'  THEN p_base_date + (p_duration || ' years')::INTERVAL
        WHEN 'month' THEN p_base_date + (p_duration || ' months')::INTERVAL
        WHEN 'day'   THEN p_base_date + (p_duration || ' days')::INTERVAL
    END;
END;
$$;

-- =========================================================
-- FUNCTION: fn_resolve_base_date
-- หาวันเริ่มนับประกันตาม product:
--   SENA    → transfer_date
--   LivNex  → move_in_date
--   RentNex → lease_start_date (fallback: move_in_date)
-- =========================================================
CREATE OR REPLACE FUNCTION fn_resolve_base_date(
    p_unit_id             UUID,
    p_base_date_type_name VARCHAR
) RETURNS DATE
LANGUAGE plpgsql STABLE AS $$
DECLARE
    v_unit      units%ROWTYPE;
    v_proj      projects%ROWTYPE;
    v_prod_name VARCHAR;
BEGIN
    SELECT * INTO v_unit FROM units WHERE id = p_unit_id;
    SELECT * INTO v_proj FROM projects WHERE id = v_unit.project_id;
    v_prod_name := CASE v_unit.sale_type
        WHEN 'sena'    THEN 'SENA'
        WHEN 'livnex'  THEN 'LivNex'
        WHEN 'rentnex' THEN 'RentNex'
    END;

    IF v_prod_name = 'SENA' THEN
        -- SENA: ใช้ transfer_date เสมอ
        RETURN v_unit.transfer_date;

    ELSIF v_prod_name = 'LivNex' THEN
        -- LivNex: ใช้ move_in_date (ยกเว้น REGISTRATION DATE)
        IF p_base_date_type_name = 'REGISTRATION_DATE' THEN
            RETURN v_proj.building_registration_date;
        END IF;
        RETURN v_unit.move_in_date;

    ELSIF v_prod_name = 'RentNex' THEN
        -- RentNex: ใช้ lease_start_date เป็นหลัก (ยกเว้น REGISTRATION_DATE)
        IF p_base_date_type_name = 'REGISTRATION_DATE' THEN
            RETURN v_proj.building_registration_date;
        END IF;
        RETURN COALESCE(v_unit.lease_start_date, v_unit.move_in_date);
    END IF;

    -- Fallback
    RETURN COALESCE(v_unit.transfer_date, v_unit.move_in_date, v_unit.lease_start_date);
END;
$$;

-- =========================================================
-- FUNCTION: fn_evaluate_condition_group
-- ประเมินว่ายูนิตเข้าเงื่อนไข condition_group ใด
-- (ใช้สำหรับ SENA คอนโดที่มี 2 ชุดกฎ)
-- =========================================================
CREATE OR REPLACE FUNCTION fn_evaluate_condition_group(
    p_unit_id           UUID,
    p_policy_version_id UUID,
    p_brand_id          UUID,
    p_property_type_id  UUID
) RETURNS VARCHAR
LANGUAGE plpgsql STABLE AS $$
DECLARE
    v_cond  warranty_policy_conditions%ROWTYPE;
    v_unit  units%ROWTYPE;
    v_proj  projects%ROWTYPE;
    v_diff  INTERVAL;
BEGIN
    SELECT * INTO v_unit FROM units WHERE id = p_unit_id;
    SELECT * INTO v_proj FROM projects WHERE id = v_unit.project_id;

    -- ถ้าไม่มีเงื่อนไขสำหรับ brand/property นี้ → NULL (ใช้กฎปกติ)
    FOR v_cond IN
        SELECT *
        FROM warranty_policy_conditions
        WHERE policy_version_id = p_policy_version_id
          AND brand_id          = p_brand_id
          AND property_type_id  = p_property_type_id
        ORDER BY evaluation_order
    LOOP
        -- ตัวอย่าง: {"field_a":"transfer_date","field_b":"building_registration_date","operator":"<=","interval":"1 year"}
        IF v_cond.condition_expression->>'field_a' = 'transfer_date'
           AND v_cond.condition_expression->>'field_b' = 'building_registration_date'
        THEN
            IF v_proj.building_registration_date IS NULL OR v_unit.transfer_date IS NULL THEN
                CONTINUE;
            END IF;
            v_diff := v_unit.transfer_date - v_proj.building_registration_date;
            CASE v_cond.condition_expression->>'operator'
                WHEN '<=' THEN
                    IF v_diff <= (v_cond.condition_expression->>'interval')::INTERVAL THEN
                        RETURN v_cond.condition_group;
                    END IF;
                WHEN '>' THEN
                    IF v_diff > (v_cond.condition_expression->>'interval')::INTERVAL THEN
                        RETURN v_cond.condition_group;
                    END IF;
                ELSE NULL;
            END CASE;
        END IF;
    END LOOP;

    RETURN NULL;  -- ไม่มีเงื่อนไข → กฎปกติ (condition_group IS NULL)
END;
$$;

-- =========================================================
-- FUNCTION: fn_generate_unit_coverages
-- สร้าง/อัปเดต unit_warranty_coverages สำหรับยูนิตที่กำหนด
-- เรียกเมื่อโอนยูนิตใหม่ หรือ recalculate
-- =========================================================
CREATE OR REPLACE FUNCTION fn_generate_unit_coverages(p_unit_id UUID)
RETURNS VOID
LANGUAGE plpgsql AS $$
DECLARE
    v_unit      units%ROWTYPE;
    v_proj      projects%ROWTYPE;
    v_brand_id  UUID;
    v_cg        VARCHAR;
    v_rule      RECORD;
    v_base      DATE;
    v_expiry    DATE;
    v_bdt_name  VARCHAR;
BEGIN
    SELECT * INTO v_unit FROM units WHERE id = p_unit_id;
    SELECT * INTO v_proj FROM projects WHERE id = v_unit.project_id;
    SELECT id INTO v_brand_id FROM product WHERE LOWER(name_en) = v_unit.sale_type::TEXT;

    -- ประเมิน condition group
    v_cg := fn_evaluate_condition_group(
        p_unit_id, v_unit.policy_version_id, v_brand_id, v_proj.property_type_id
    );

    -- ลบ coverage เดิม (recalculate)
    DELETE FROM unit_warranty_coverages WHERE unit_id = p_unit_id;

    -- หากฎที่ตรงกับ brand/property/scope/condition ของยูนิต
    -- แล้ว group by warranty_type เอาค่า MAX duration
    FOR v_rule IN
        SELECT DISTINCT ON (r.warranty_type_id)
               r.id            AS rule_id,
               r.warranty_type_id,
               r.duration_value,
               r.duration_unit,
               r.base_date_type_id,
               bdt.name_en     AS bdt_name,
               r.condition_group
        FROM warranty_policy_rules r
        JOIN base_date_types bdt ON bdt.id = r.base_date_type_id
        JOIN asset_scopes asc2   ON asc2.id = r.asset_scope_id
        WHERE r.policy_version_id = v_unit.policy_version_id
          AND r.brand_id          = v_brand_id
          AND r.property_type_id  = v_proj.property_type_id
          AND asc2.name_en        = 'UNIT'
          AND r.is_active         = TRUE
          AND (r.condition_group IS NOT DISTINCT FROM v_cg)
        ORDER BY r.warranty_type_id, r.duration_value DESC
    LOOP
        v_base   := fn_resolve_base_date(p_unit_id, v_rule.bdt_name);
        v_expiry := fn_compute_expiry_date(v_base, v_rule.duration_value, v_rule.duration_unit);

        INSERT INTO unit_warranty_coverages
            (unit_id, warranty_type_id, policy_rule_id,
             base_date, base_date_type_id, duration_value, duration_unit,
             expiry_date, condition_matched)
        VALUES
            (p_unit_id, v_rule.warranty_type_id, v_rule.rule_id,
             v_base, v_rule.base_date_type_id, v_rule.duration_value, v_rule.duration_unit,
             v_expiry, v_rule.condition_group);
    END LOOP;
END;
$$;

-- =========================================================
-- FUNCTION: fn_check_warranty_coverage
-- ตรวจสอบว่าอาการนี้ยังอยู่ในประกันหรือไม่ ณ วันที่ระบุ
-- Return: TEXT  ('in_warranty' | 'out_of_warranty' | 'extended' | 'goodwill')
-- =========================================================
CREATE OR REPLACE FUNCTION fn_check_warranty_coverage(
    p_unit_id        UUID,
    p_symptom_id     UUID,
    p_check_date     DATE DEFAULT CURRENT_DATE
) RETURNS TEXT
LANGUAGE plpgsql STABLE AS $$
DECLARE
    v_wt_id     UUID;
    v_coverage  unit_warranty_coverages%ROWTYPE;
    v_ext       warranty_extensions%ROWTYPE;
BEGIN
    -- หา warranty_type จาก policy rule ของยูนิตนี้
    SELECT r.warranty_type_id INTO v_wt_id
    FROM warranty_policy_rules r
    JOIN units u ON u.policy_version_id = r.policy_version_id
    JOIN projects p ON p.id = u.project_id
                   AND p.property_type_id = r.property_type_id
    JOIN product b ON b.id = r.brand_id
                  AND LOWER(b.name_en) = u.sale_type::TEXT
    WHERE u.id = p_unit_id
      AND r.issue_symptom_id = p_symptom_id
      AND r.is_active = TRUE
    LIMIT 1;

    IF v_wt_id IS NULL THEN
        RETURN 'out_of_warranty';
    END IF;

    -- ดึง coverage
    SELECT * INTO v_coverage
    FROM unit_warranty_coverages
    WHERE unit_id = p_unit_id
      AND warranty_type_id = v_wt_id;

    IF NOT FOUND THEN
        RETURN 'out_of_warranty';
    END IF;

    -- ตรวจ extended_expiry_date ก่อน
    IF v_coverage.extended_expiry_date IS NOT NULL
       AND p_check_date <= v_coverage.extended_expiry_date THEN
        RETURN 'extended';
    END IF;

    -- ตรวจ expiry_date ปกติ
    IF p_check_date <= v_coverage.expiry_date THEN
        RETURN 'in_warranty';
    END IF;

    -- ตรวจ goodwill ที่ approved
    SELECT * INTO v_ext
    FROM warranty_extensions
    WHERE unit_id = p_unit_id
      AND (warranty_type_id = v_wt_id OR warranty_type_id IS NULL)
      AND extension_type = 'goodwill'
      AND status = 'approved'
    ORDER BY approved_at DESC
    LIMIT 1;

    IF FOUND THEN
        RETURN 'goodwill';
    END IF;

    RETURN 'out_of_warranty';
END;
$$;

-- =========================================================
-- FUNCTION: fn_apply_extension
-- บันทึกการขยายประกัน / goodwill แล้วอัปเดต coverage
-- =========================================================
CREATE OR REPLACE FUNCTION fn_apply_extension(
    p_extension_id UUID
) RETURNS VOID
LANGUAGE plpgsql AS $$
DECLARE
    v_ext warranty_extensions%ROWTYPE;
BEGIN
    SELECT * INTO v_ext
    FROM warranty_extensions WHERE id = p_extension_id;

    IF v_ext.status <> 'approved' THEN
        RAISE EXCEPTION 'Extension % is not approved (status=%)', p_extension_id, v_ext.status;
    END IF;

    -- ถ้าเป็น extension → อัปเดต extended_expiry_date ใน coverage
    IF v_ext.extension_type = 'extension' AND v_ext.new_expiry_date IS NOT NULL THEN
        UPDATE unit_warranty_coverages
        SET extended_expiry_date = v_ext.new_expiry_date,
            updated_at = NOW()
        WHERE unit_id = v_ext.unit_id
          AND (warranty_type_id = v_ext.warranty_type_id
               OR v_ext.warranty_type_id IS NULL);
    END IF;
    -- goodwill ไม่ต้องอัปเดต coverage — แค่ approved record ก็เพียงพอ
END;
$$;

-- =========================================================
-- FUNCTION + TRIGGER: fn_validate_unit_dates
-- บังคับ business rules: date fields ต้องตรงตาม product
--   SENA    → มีแค่ transfer_date
--   LivNex  → มีแค่ move_in_date
--   RentNex → มี move_in_date, lease_start_date, lease_end_date
-- =========================================================
CREATE OR REPLACE FUNCTION fn_validate_unit_dates()
RETURNS TRIGGER AS $$
DECLARE
    v_prod_name VARCHAR;
BEGIN
    v_prod_name := CASE NEW.sale_type
        WHEN 'sena'    THEN 'SENA'
        WHEN 'livnex'  THEN 'LivNex'
        WHEN 'rentnex' THEN 'RentNex'
    END;

    IF v_prod_name = 'SENA' THEN
        IF NEW.move_in_date IS NOT NULL THEN
            RAISE EXCEPTION 'SENA: move_in_date ต้องเป็น NULL';
        END IF;
        IF NEW.lease_start_date IS NOT NULL OR NEW.lease_end_date IS NOT NULL THEN
            RAISE EXCEPTION 'SENA: lease_start_date / lease_end_date ต้องเป็น NULL';
        END IF;
    ELSIF v_prod_name = 'LivNex' THEN
        IF NEW.transfer_date IS NOT NULL THEN
            RAISE EXCEPTION 'LivNex: transfer_date ต้องเป็น NULL';
        END IF;
        IF NEW.lease_start_date IS NOT NULL OR NEW.lease_end_date IS NOT NULL THEN
            RAISE EXCEPTION 'LivNex: lease_start_date / lease_end_date ต้องเป็น NULL';
        END IF;
    ELSIF v_prod_name = 'RentNex' THEN
        IF NEW.transfer_date IS NOT NULL THEN
            RAISE EXCEPTION 'RentNex: transfer_date ต้องเป็น NULL';
        END IF;
    END IF;
    RETURN NEW;
END;
$$ LANGUAGE plpgsql;

DROP TRIGGER IF EXISTS trg_validate_unit_dates ON units;
CREATE TRIGGER trg_validate_unit_dates
BEFORE INSERT OR UPDATE ON units
FOR EACH ROW EXECUTE FUNCTION fn_validate_unit_dates();

COMMIT;
