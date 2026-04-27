-- =========================================================
-- 016: Fix Coverage Functions for SENA Condo Condition Logic
-- =========================================================
-- Bug 1: fn_resolve_base_date always returned transfer_date for SENA,
--        ignoring REGISTRATION_DATE → now returns building_registration_date
--        when base_date_type = REGISTRATION_DATE
--
-- Bug 2: fn_generate_unit_coverages excluded NULL-condition rules
--        (e.g. โครงสร้าง 5yr) when condition_group was evaluated.
--        Fixed to include NULL-condition rules alongside matched group.
-- =========================================================

-- ─────────────────────────────────────────────────────────
-- FIX 0: fn_evaluate_condition_group
-- Bug: v_diff declared as INTERVAL but assigned DATE-DATE (INTEGER days)
--      causes microsecond-scale comparison → always within_1yr_reg
-- Fix: use direct date arithmetic: transfer_date <= reg_date + interval
-- ─────────────────────────────────────────────────────────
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
        -- รองรับเงื่อนไข: transfer_date vs building_registration_date + interval
        IF v_cond.condition_expression->>'field_a' = 'transfer_date'
           AND v_cond.condition_expression->>'field_b' = 'building_registration_date'
        THEN
            IF v_proj.building_registration_date IS NULL OR v_unit.transfer_date IS NULL THEN
                CONTINUE;
            END IF;

            -- ใช้ date arithmetic โดยตรง (หลีกเลี่ยงปัญหา INTEGER→INTERVAL cast)
            CASE v_cond.condition_expression->>'operator'
                WHEN '<=' THEN
                    IF v_unit.transfer_date <=
                       v_proj.building_registration_date
                       + (v_cond.condition_expression->>'interval')::INTERVAL
                    THEN
                        RETURN v_cond.condition_group;
                    END IF;
                WHEN '>' THEN
                    IF v_unit.transfer_date >
                       v_proj.building_registration_date
                       + (v_cond.condition_expression->>'interval')::INTERVAL
                    THEN
                        RETURN v_cond.condition_group;
                    END IF;
                ELSE NULL;
            END CASE;
        END IF;
    END LOOP;

    RETURN NULL;  -- ไม่มีเงื่อนไข → กฎปกติ (condition_group IS NULL)
END;
$$;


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

    -- SENA: ใช้ base_date_type_id จากกฎ (รองรับ REGISTRATION_DATE สำหรับ Condo condition)
    IF v_prod_name = 'SENA' THEN
        IF p_base_date_type_name = 'REGISTRATION_DATE' THEN
            RETURN v_proj.building_registration_date;
        END IF;
        RETURN v_unit.transfer_date;

    ELSIF v_prod_name = 'LivNex' THEN
        IF p_base_date_type_name = 'REGISTRATION_DATE' THEN
            RETURN v_proj.building_registration_date;
        END IF;
        RETURN v_unit.move_in_date;

    ELSIF v_prod_name = 'RentNex' THEN
        IF p_base_date_type_name = 'REGISTRATION_DATE' THEN
            RETURN v_proj.building_registration_date;
        END IF;
        RETURN COALESCE(v_unit.lease_start_date, v_unit.move_in_date);
    END IF;

    -- Fallback
    RETURN COALESCE(v_unit.transfer_date, v_unit.move_in_date, v_unit.lease_start_date);
END;
$$;

-- ─────────────────────────────────────────────────────────
-- FIX 2: fn_generate_unit_coverages
-- ─────────────────────────────────────────────────────────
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
BEGIN
    SELECT * INTO v_unit FROM units WHERE id = p_unit_id;
    SELECT * INTO v_proj FROM projects WHERE id = v_unit.project_id;
    SELECT id INTO v_brand_id FROM product WHERE LOWER(name_en) = v_unit.sale_type::TEXT;

    -- ประเมิน condition group (สำหรับ SENA คอนโด = within/after 1yr_reg)
    v_cg := fn_evaluate_condition_group(
        p_unit_id, v_unit.policy_version_id, v_brand_id, v_proj.property_type_id
    );

    -- ลบ coverage เดิม (recalculate)
    DELETE FROM unit_warranty_coverages WHERE unit_id = p_unit_id;

    -- หากฎที่ตรงกับ brand/property/scope ของยูนิต
    -- รวมกฎที่มี condition_group = v_cg และกฎ universal (condition_group IS NULL)
    -- เลือก rule ที่ duration สูงสุดต่อ warranty_type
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
          -- รวมกฎ condition ที่ตรง + กฎ universal (NULL)
          AND (
              r.condition_group = v_cg
              OR r.condition_group IS NULL
          )
        ORDER BY r.warranty_type_id, r.duration_value DESC
    LOOP
        v_base   := fn_resolve_base_date(p_unit_id, v_rule.bdt_name);
        IF v_base IS NULL THEN
            CONTINUE;
        END IF;
        v_expiry := fn_compute_expiry_date(v_base, v_rule.duration_value, v_rule.duration_unit);

        INSERT INTO unit_warranty_coverages
            (unit_id, warranty_type_id, policy_rule_id,
             base_date, base_date_type_id, duration_value, duration_unit,
             expiry_date, condition_matched)
        VALUES
            (p_unit_id, v_rule.warranty_type_id, v_rule.rule_id,
             v_base, v_rule.base_date_type_id, v_rule.duration_value, v_rule.duration_unit,
             v_expiry, v_cg)
        ON CONFLICT (unit_id, warranty_type_id) DO UPDATE
            SET base_date         = EXCLUDED.base_date,
                base_date_type_id = EXCLUDED.base_date_type_id,
                duration_value    = EXCLUDED.duration_value,
                duration_unit     = EXCLUDED.duration_unit,
                expiry_date       = EXCLUDED.expiry_date,
                condition_matched = EXCLUDED.condition_matched,
                policy_rule_id    = EXCLUDED.policy_rule_id,
                updated_at        = NOW();
    END LOOP;
END;
$$;

-- ─────────────────────────────────────────────────────────
-- Recalculate all existing SENA condo units
-- (บ้าน SENA ก็ run ได้ เพราะ fn_evaluate_condition_group จะคืน NULL
--  และ WHERE clause ยังถูกต้องสำหรับ NULL condition)
-- ─────────────────────────────────────────────────────────
DO $$
DECLARE
    r RECORD;
    cnt INT := 0;
BEGIN
    FOR r IN
        SELECT u.id
        FROM units u
        JOIN projects p ON p.id = u.project_id
        WHERE u.sale_type = 'sena'
          AND u.transfer_date IS NOT NULL
    LOOP
        PERFORM fn_generate_unit_coverages(r.id);
        cnt := cnt + 1;
    END LOOP;
    RAISE NOTICE 'fn_generate_unit_coverages recalculated for % SENA units', cnt;
END;
$$;
