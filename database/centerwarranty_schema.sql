-- ============================================================
-- centerwarranty — Full Schema
-- สร้างทุก Table, ENUM, Index, View ให้ตรงกับ Data Dictionary
-- ============================================================

-- ─── ENUMs ────────────────────────────────────────────────────
CREATE TYPE duration_unit_enum     AS ENUM ('year', 'month', 'day');
CREATE TYPE policy_status_enum     AS ENUM ('draft', 'active', 'expired', 'archived');
CREATE TYPE sale_type_enum         AS ENUM ('sena', 'resale', 'lease');
CREATE TYPE extension_status_enum  AS ENUM ('pending', 'approved', 'rejected');
CREATE TYPE extension_type_enum    AS ENUM ('delay', 'defect', 'goodwill', 'other');

-- ─── PART 1: Master Data ─────────────────────────────────────

CREATE TABLE product (
    id          UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    name_th     VARCHAR NOT NULL,
    name_en     VARCHAR,
    unit_warranty_type_codes    TEXT[] NOT NULL DEFAULT '{}',
    common_warranty_type_codes  TEXT[] NOT NULL DEFAULT '{}',
    is_active   BOOLEAN NOT NULL DEFAULT true,
    created_at  TIMESTAMPTZ NOT NULL DEFAULT now(),
    updated_at  TIMESTAMPTZ NOT NULL DEFAULT now()
);

CREATE TABLE property_types (
    id          UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    name_th     VARCHAR NOT NULL,
    name_en     VARCHAR,
    is_active   BOOLEAN NOT NULL DEFAULT true,
    created_at  TIMESTAMPTZ NOT NULL DEFAULT now(),
    updated_at  TIMESTAMPTZ NOT NULL DEFAULT now()
);

CREATE TABLE asset_scopes (
    id          UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    name_en     VARCHAR NOT NULL,
    name_th     VARCHAR NOT NULL,
    created_at  TIMESTAMPTZ NOT NULL DEFAULT now()
);

CREATE TABLE warranty_types (
    id              UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    code            VARCHAR NOT NULL UNIQUE,
    name_th         VARCHAR NOT NULL,
    name_en         VARCHAR,
    display_order   INTEGER NOT NULL DEFAULT 0,
    in_unit         BOOLEAN NOT NULL DEFAULT false,
    in_common_area  BOOLEAN NOT NULL DEFAULT false,
    is_active       BOOLEAN NOT NULL DEFAULT true,
    created_at      TIMESTAMPTZ NOT NULL DEFAULT now(),
    updated_at      TIMESTAMPTZ NOT NULL DEFAULT now()
);

CREATE TABLE base_date_types (
    id          UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    name_en     VARCHAR NOT NULL,
    name_th     VARCHAR NOT NULL,
    description TEXT,
    created_at  TIMESTAMPTZ NOT NULL DEFAULT now()
);

-- ─── PART 2: Category & Symptom ──────────────────────────────

-- main_categories แยกตาม product (SENA/LivNex/RentNex) × property_type (บ้าน/คอนโด) × asset_scope
-- ได้ 6 กลุ่มหลัก: SENA-บ้าน, SENA-คอนโด, LivNex-บ้าน, LivNex-คอนโด, RentNex-บ้าน, RentNex-คอนโด
CREATE TABLE main_categories (
    id                UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    product_id        UUID NOT NULL REFERENCES product(id),
    property_type_id  UUID NOT NULL REFERENCES property_types(id),
    asset_scope_id    UUID NOT NULL REFERENCES asset_scopes(id),
    name_th           VARCHAR NOT NULL,
    display_order     INTEGER NOT NULL DEFAULT 0,
    icon_url          VARCHAR,
    is_active         BOOLEAN NOT NULL DEFAULT true,
    created_at        TIMESTAMPTZ NOT NULL DEFAULT now(),
    updated_at        TIMESTAMPTZ NOT NULL DEFAULT now(),
    UNIQUE (product_id, property_type_id, asset_scope_id, name_th)
);

-- subcategories ผูกกับ policy_version ก่อน แล้วจึงผูก warranty_type
-- ขั้นตอน: เลือก policy_version → กำหนด warranty_type ของ subcategory นี้
CREATE TABLE subcategories (
    id                    UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    main_category_id      UUID NOT NULL REFERENCES main_categories(id),
    warranty_version_id     UUID NOT NULL REFERENCES warranty_versions(id),
    warranty_type_id      UUID NOT NULL REFERENCES warranty_types(id),
    name_th               VARCHAR NOT NULL,
    display_order         INTEGER NOT NULL DEFAULT 0,
    is_active             BOOLEAN NOT NULL DEFAULT true,
    created_at            TIMESTAMPTZ NOT NULL DEFAULT now(),
    updated_at            TIMESTAMPTZ NOT NULL DEFAULT now(),
    UNIQUE (main_category_id, warranty_version_id, name_th)
);

CREATE TABLE issue_symptoms (
    id              UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    subcategory_id  UUID NOT NULL REFERENCES subcategories(id),
    name_th         VARCHAR NOT NULL,
    is_other        BOOLEAN NOT NULL DEFAULT false,
    display_order   INTEGER NOT NULL DEFAULT 0,
    is_active       BOOLEAN NOT NULL DEFAULT true,
    created_at      TIMESTAMPTZ NOT NULL DEFAULT now(),
    updated_at      TIMESTAMPTZ NOT NULL DEFAULT now()
);

-- ─── PART 3: Policy & Rules ───────────────────────────────────

CREATE TABLE warranty_versions (
    id              UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    version_code    VARCHAR NOT NULL UNIQUE,
    name            VARCHAR,
    description     TEXT,
    effective_date  DATE NOT NULL,
    status          policy_status_enum NOT NULL DEFAULT 'draft',
    approved_by     VARCHAR,
    approved_at     TIMESTAMPTZ,
    created_by      VARCHAR,
    created_at      TIMESTAMPTZ NOT NULL DEFAULT now(),
    updated_at      TIMESTAMPTZ NOT NULL DEFAULT now()
);

CREATE TABLE warranty_policy_rules (
    id                  UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    warranty_version_id   UUID NOT NULL REFERENCES warranty_versions(id),
    brand_id            UUID NOT NULL,
    property_type_id    UUID NOT NULL REFERENCES property_types(id),
    asset_scope_id      UUID NOT NULL REFERENCES asset_scopes(id),
    issue_symptom_id    UUID REFERENCES issue_symptoms(id),
    subcategory_id      UUID REFERENCES subcategories(id),
    warranty_type_id    UUID NOT NULL REFERENCES warranty_types(id),
    duration_value      NUMERIC NOT NULL,
    duration_unit       duration_unit_enum NOT NULL DEFAULT 'year',
    base_date_type_id   UUID NOT NULL REFERENCES base_date_types(id),
    condition_group     VARCHAR,
    is_urgent           BOOLEAN NOT NULL DEFAULT false,
    sla_days            INTEGER,
    notes               TEXT,
    is_active           BOOLEAN NOT NULL DEFAULT true,
    created_at          TIMESTAMPTZ NOT NULL DEFAULT now(),
    updated_at          TIMESTAMPTZ NOT NULL DEFAULT now()
);

CREATE TABLE warranty_policy_conditions (
    id                      UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    warranty_version_id       UUID NOT NULL REFERENCES warranty_versions(id),
    brand_id                UUID NOT NULL,
    property_type_id        UUID NOT NULL REFERENCES property_types(id),
    condition_group         VARCHAR NOT NULL,
    condition_label         VARCHAR NOT NULL,
    condition_expression    JSONB NOT NULL,
    evaluation_order        INTEGER NOT NULL DEFAULT 0,
    notes                   TEXT,
    created_at              TIMESTAMPTZ NOT NULL DEFAULT now()
);

-- ─── PART 4: Project & Unit ───────────────────────────────────

CREATE TABLE projects (
    id                          UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    product_id                  UUID NOT NULL REFERENCES product(id),
    property_type_id            UUID NOT NULL REFERENCES property_types(id),
    project_code                VARCHAR NOT NULL UNIQUE,
    name_th                     VARCHAR NOT NULL,
    name_en                     VARCHAR,
    building_registration_date  DATE,
    address                     TEXT,
    is_active                   BOOLEAN NOT NULL DEFAULT true,
    created_at                  TIMESTAMPTZ NOT NULL DEFAULT now(),
    updated_at                  TIMESTAMPTZ NOT NULL DEFAULT now()
);

CREATE TABLE units (
    id                  UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    project_id          UUID NOT NULL REFERENCES projects(id),
    unit_number         VARCHAR NOT NULL,
    house_number        VARCHAR,
    sale_type           sale_type_enum NOT NULL DEFAULT 'sena',
    warranty_version_id   UUID NOT NULL REFERENCES warranty_versions(id),
    transfer_date       DATE,
    move_in_date        DATE,
    lease_start_date    DATE,
    lease_end_date      DATE,
    owner_name          VARCHAR,
    owner_contact       VARCHAR,
    notes               TEXT,
    is_active           BOOLEAN NOT NULL DEFAULT true,
    created_at          TIMESTAMPTZ NOT NULL DEFAULT now(),
    updated_at          TIMESTAMPTZ NOT NULL DEFAULT now(),
    UNIQUE (project_id, unit_number)
);

-- ─── PART 5: Coverage & Extension ────────────────────────────

CREATE TABLE unit_warranty_coverages (
    id                    UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    unit_id               UUID NOT NULL REFERENCES units(id) ON DELETE CASCADE,
    warranty_type_id      UUID NOT NULL REFERENCES warranty_types(id),
    policy_rule_id        UUID REFERENCES warranty_policy_rules(id),
    base_date             DATE NOT NULL,
    base_date_type_id     UUID NOT NULL REFERENCES base_date_types(id),
    duration_value        NUMERIC NOT NULL,
    duration_unit         duration_unit_enum NOT NULL,
    expiry_date           DATE NOT NULL,
    extended_expiry_date  DATE,
    condition_matched     VARCHAR,
    days_remaining        INTEGER,
    warranty_status       VARCHAR,
    notes                 TEXT,
    computed_at           TIMESTAMPTZ NOT NULL DEFAULT now(),
    created_at            TIMESTAMPTZ NOT NULL DEFAULT now(),
    updated_at            TIMESTAMPTZ NOT NULL DEFAULT now(),
    UNIQUE (unit_id, warranty_type_id)
);

CREATE TABLE project_common_area_coverages (
    id                    UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    project_id            UUID NOT NULL REFERENCES projects(id) ON DELETE CASCADE,
    warranty_type_id      UUID NOT NULL REFERENCES warranty_types(id),
    base_date             DATE NOT NULL,
    duration_value        NUMERIC NOT NULL,
    duration_unit         duration_unit_enum NOT NULL DEFAULT 'year',
    expiry_date           DATE NOT NULL,
    extended_expiry_date  DATE,
    notes                 TEXT,
    created_at            TIMESTAMPTZ NOT NULL DEFAULT now(),
    updated_at            TIMESTAMPTZ NOT NULL DEFAULT now(),
    UNIQUE (project_id, warranty_type_id)
);

CREATE TABLE warranty_extensions (
    id                    UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    unit_id               UUID NOT NULL REFERENCES units(id) ON DELETE CASCADE,
    warranty_type_id      UUID REFERENCES warranty_types(id),
    extension_type        extension_type_enum NOT NULL,
    original_expiry_date  DATE NOT NULL,
    new_expiry_date       DATE,
    reason                TEXT NOT NULL,
    status                extension_status_enum NOT NULL DEFAULT 'pending',
    approved_by           VARCHAR,
    approved_at           TIMESTAMPTZ,
    notes                 TEXT,
    created_at            TIMESTAMPTZ NOT NULL DEFAULT now(),
    updated_at            TIMESTAMPTZ NOT NULL DEFAULT now()
);

-- ─── PART 6: System ───────────────────────────────────────────

CREATE TABLE audit_log (
    id          UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    table_name  VARCHAR NOT NULL,
    record_id   UUID NOT NULL,
    action      VARCHAR NOT NULL,
    old_data    JSONB,
    new_data    JSONB,
    changed_by  VARCHAR,
    changed_at  TIMESTAMPTZ NOT NULL DEFAULT now()
);

-- ─── Indexes ──────────────────────────────────────────────────

CREATE INDEX idx_units_project_id          ON units(project_id);
CREATE INDEX idx_uwc_unit_id               ON unit_warranty_coverages(unit_id);
CREATE INDEX idx_uwc_expiry                ON unit_warranty_coverages(expiry_date);
CREATE INDEX idx_uwc_status                ON unit_warranty_coverages(warranty_status);
CREATE INDEX idx_pcac_project_id           ON project_common_area_coverages(project_id);
CREATE INDEX idx_we_unit_id                ON warranty_extensions(unit_id);
CREATE INDEX idx_main_cat_product          ON main_categories(product_id);
CREATE INDEX idx_main_cat_product_proptype ON main_categories(product_id, property_type_id, asset_scope_id);
CREATE INDEX idx_sub_main_cat              ON subcategories(main_category_id);
CREATE INDEX idx_sub_warranty_version        ON subcategories(warranty_version_id);
CREATE INDEX idx_sub_warranty_type         ON subcategories(warranty_type_id);
CREATE INDEX idx_symptoms_subcategory      ON issue_symptoms(subcategory_id);
CREATE INDEX idx_projects_product          ON projects(product_id);
CREATE INDEX idx_rules_warranty_version      ON warranty_policy_rules(warranty_version_id);
CREATE INDEX idx_audit_log_table_record    ON audit_log(table_name, record_id);
CREATE INDEX idx_audit_log_changed_at      ON audit_log(changed_at);

-- ─── Views ────────────────────────────────────────────────────

CREATE VIEW v_unit_warranty_coverages AS
SELECT
    c.id, c.unit_id, c.warranty_type_id,
    c.base_date, c.expiry_date, c.extended_expiry_date,
    COALESCE(c.extended_expiry_date, c.expiry_date)                     AS effective_expiry,
    CASE
        WHEN (COALESCE(c.extended_expiry_date, c.expiry_date) - CURRENT_DATE) > 90  THEN 'active'
        WHEN (COALESCE(c.extended_expiry_date, c.expiry_date) - CURRENT_DATE) BETWEEN 0 AND 90 THEN 'expiring_soon'
        ELSE 'expired'
    END                                                                  AS warranty_status,
    (COALESCE(c.extended_expiry_date, c.expiry_date) - CURRENT_DATE)   AS days_remaining,
    c.notes, c.created_at, c.updated_at
FROM unit_warranty_coverages c;

CREATE VIEW v_common_area_warranty_status AS
SELECT
    c.id, c.warranty_type_id,
    p.id                                                                 AS project_id,
    p.project_code,
    p.name_th                                                            AS project_name,
    pt.name_th                                                           AS property_type,
    wt.name_th                                                           AS warranty_type,
    wt.code                                                              AS warranty_type_code,
    c.base_date, c.expiry_date, c.extended_expiry_date,
    COALESCE(c.extended_expiry_date, c.expiry_date)                     AS effective_expiry,
    CASE
        WHEN (COALESCE(c.extended_expiry_date, c.expiry_date) - CURRENT_DATE) > 90  THEN 'active'
        WHEN (COALESCE(c.extended_expiry_date, c.expiry_date) - CURRENT_DATE) BETWEEN 0 AND 90 THEN 'expiring_soon'
        ELSE 'expired'
    END                                                                  AS warranty_status,
    (COALESCE(c.extended_expiry_date, c.expiry_date) - CURRENT_DATE)   AS days_remaining,
    c.duration_value,
    c.duration_unit::TEXT                                                AS duration_unit
FROM project_common_area_coverages c
JOIN projects       p   ON p.id  = c.project_id
JOIN property_types pt  ON pt.id = p.property_type_id
JOIN warranty_types wt  ON wt.id = c.warranty_type_id;
