-- ═══════════════════════════════════════════════════════════════════════════
-- 043:
--   1. Add asset_scope_id to warranty_policy_versions (default UNIT)
--   2. Drop display_order from repair_items, warranty_types
--   3. Rewrite RPCs/queries that referenced display_order
-- ═══════════════════════════════════════════════════════════════════════════

BEGIN;

-- ── 1. warranty_policy_versions.asset_scope_id ──────────────────────────────
ALTER TABLE warranty_policy_versions
    ADD COLUMN IF NOT EXISTS asset_scope_id UUID REFERENCES asset_scopes(id);

-- Backfill: default all existing rows to UNIT
UPDATE warranty_policy_versions
SET    asset_scope_id = (SELECT id FROM asset_scopes WHERE name_en = 'UNIT')
WHERE  asset_scope_id IS NULL;

ALTER TABLE warranty_policy_versions
    ALTER COLUMN asset_scope_id SET NOT NULL;

-- ── 2. Drop display_order ───────────────────────────────────────────────────
ALTER TABLE repair_items    DROP COLUMN IF EXISTS display_order;
ALTER TABLE warranty_types  DROP COLUMN IF EXISTS display_order;

-- ── 3. Rewrite get_warranty_status (sort by warranty_types.code instead) ────
CREATE OR REPLACE FUNCTION public.get_warranty_status(
    p_project_id uuid DEFAULT NULL::uuid,
    p_unit_number character varying DEFAULT NULL::character varying
)
RETURNS json
LANGUAGE plpgsql
STABLE SECURITY DEFINER
AS $function$
DECLARE
    v_result JSON;
BEGIN
    SELECT COALESCE(json_agg(row_json ORDER BY project_code, unit_number, sort_order), '[]'::JSON)
    INTO v_result
    FROM (
        SELECT json_build_object(
            'project_code',        p.project_code,
            'name_en',             p.name_en,
            'name_th',             p.name_th,
            'unit_number',         u.unit_number,
            'sale_type',           u.sale_type::TEXT,
            'property_type',       pt.name_th,
            'transfer_date',       u.transfer_date,
            'move_in_date',        u.move_in_date,
            'base_date',           c.base_date,
            'base_date_type',      bdt.name_th,
            'base_date_type_en',   bdt.name_en,
            'owner_name',          u.owner_name,
            'owner_contact',       u.owner_contact,
            'warranty_type',       wt.name_th,
            'expiry_date',                c.expiry_date,
            'extended_expiry_date',       c.extended_expiry_date,
            'effective_expiry',           COALESCE(c.extended_expiry_date, c.expiry_date),
            'warranty_status',
                CASE
                    WHEN (COALESCE(c.extended_expiry_date, c.expiry_date) - CURRENT_DATE) > 90  THEN 'active'
                    WHEN (COALESCE(c.extended_expiry_date, c.expiry_date) - CURRENT_DATE) BETWEEN 0 AND 90 THEN 'expiring_soon'
                    ELSE 'expired'
                END,
            'days_remaining', (COALESCE(c.extended_expiry_date, c.expiry_date) - CURRENT_DATE)
        )                      AS row_json,
        p.project_code,
        u.unit_number,
        wt.code                AS sort_order
        FROM units u
        JOIN projects p                ON p.id  = u.project_id
        JOIN property_types pt         ON pt.id = p.property_type_id
        JOIN unit_warranty_coverages c ON c.unit_id = u.id
        JOIN warranty_types wt         ON wt.id = c.warranty_type_id
        LEFT JOIN base_date_types bdt  ON bdt.id = c.base_date_type_id
        WHERE u.is_active = TRUE
          AND (p_project_id  IS NULL OR p.id = p_project_id)
          AND (p_unit_number IS NULL OR u.unit_number = p_unit_number)
    ) sub;

    RETURN v_result;
END;
$function$;

-- ── 4. Verify ──────────────────────────────────────────────────────────────
DO $$
DECLARE
    v_policy_without_scope INT;
    v_repair_has_order     INT;
    v_wt_has_order         INT;
BEGIN
    SELECT COUNT(*) INTO v_policy_without_scope
    FROM warranty_policy_versions WHERE asset_scope_id IS NULL;

    SELECT COUNT(*) INTO v_repair_has_order
    FROM information_schema.columns
    WHERE table_schema='public' AND table_name='repair_items' AND column_name='display_order';

    SELECT COUNT(*) INTO v_wt_has_order
    FROM information_schema.columns
    WHERE table_schema='public' AND table_name='warranty_types' AND column_name='display_order';

    RAISE NOTICE 'policy_versions without scope: %, repair_items.display_order: %, warranty_types.display_order: %',
                 v_policy_without_scope, v_repair_has_order, v_wt_has_order;

    IF v_policy_without_scope > 0 OR v_repair_has_order > 0 OR v_wt_has_order > 0 THEN
        RAISE EXCEPTION 'verification failed';
    END IF;
END $$;

COMMIT;
