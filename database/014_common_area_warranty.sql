-- ============================================================
-- WARRANTY DATABASE  —  SENA / LivNex / RentNex
-- 014_common_area_warranty.sql
-- สถานะประกันส่วนกลาง (Common Area Warranty)
-- ============================================================

BEGIN;

-- ── 1. Add sale_type column to projects ──────────────────────
ALTER TABLE projects
    ADD COLUMN IF NOT EXISTS sale_type sale_type_enum NOT NULL DEFAULT 'sena';

-- Derive sale_type from project_code prefix
UPDATE projects SET sale_type = 'livnex'  WHERE project_code ILIKE 'LVNX%' OR project_code ILIKE 'LV-%';
UPDATE projects SET sale_type = 'rentnex' WHERE project_code ILIKE 'RTNX%' OR project_code ILIKE 'RT-%';

-- ── 2. Common Area Coverage table ────────────────────────────
CREATE TABLE IF NOT EXISTS project_common_area_coverages (
    id                      UUID               PRIMARY KEY DEFAULT gen_random_uuid(),
    project_id              UUID               NOT NULL REFERENCES projects(id),
    warranty_type_id        UUID               NOT NULL REFERENCES warranty_types(id),
    base_date               DATE               NOT NULL,
    duration_value          NUMERIC(5,1)       NOT NULL,
    duration_unit           duration_unit_enum NOT NULL DEFAULT 'year',
    expiry_date             DATE               NOT NULL,   -- คำนวณไว้แล้ว
    extended_expiry_date    DATE,                          -- ถ้าขยายระยะ
    notes                   TEXT,
    created_at              TIMESTAMPTZ        NOT NULL DEFAULT NOW(),
    updated_at              TIMESTAMPTZ        NOT NULL DEFAULT NOW(),

    UNIQUE (project_id, warranty_type_id)
);

-- Auto-update updated_at
CREATE OR REPLACE TRIGGER trg_project_common_area_coverages_updated_at
    BEFORE UPDATE ON project_common_area_coverages
    FOR EACH ROW EXECUTE FUNCTION fn_set_updated_at();

-- ── 3. View: v_common_area_warranty_status ───────────────────
CREATE OR REPLACE VIEW v_common_area_warranty_status AS
SELECT
    c.id,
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
    COALESCE(c.extended_expiry_date, c.expiry_date)                    AS effective_expiry,
    CASE
        WHEN COALESCE(c.extended_expiry_date, c.expiry_date) >= CURRENT_DATE THEN 'active'
        ELSE 'expired'
    END                                                                 AS warranty_status,
    COALESCE(c.extended_expiry_date, c.expiry_date) - CURRENT_DATE     AS days_remaining,
    c.notes
FROM  project_common_area_coverages c
JOIN  projects       p    ON p.id            = c.project_id
JOIN  product        prod ON LOWER(prod.name_en) = p.sale_type::TEXT
JOIN  property_types pt   ON pt.id           = p.property_type_id
JOIN  warranty_types wt   ON wt.id           = c.warranty_type_id;

COMMIT;
