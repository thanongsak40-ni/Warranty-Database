-- ============================================================
-- WARRANTY DATABASE  —  SENA / LivNex / RentNex
-- 001_schema.sql
-- PostgreSQL 15+
-- ============================================================
-- Business rules baked into the schema:
--   1. บ้าน ใช้วันโอนกรรมสิทธิ์เป็นวันเริ่มนับประกันเสมอ
--   2. Policy versioning: ยูนิตล็อก policy_version ณ วันโอน
--      ถ้า policy เปลี่ยน → มีผลเฉพาะยูนิตใหม่
--   3. เคสหมดประกัน: รองรับทั้ง extension (ขยายระยะ)
--      และ goodwill (ซ่อมให้ครั้งเดียวไม่ขยาย)
-- ============================================================

BEGIN;

-- ===================  ENUM TYPES  ===========================

CREATE TYPE sale_type_enum        AS ENUM ('sena','livnex','rentnex');
CREATE TYPE policy_status_enum    AS ENUM ('draft','active','archived');
CREATE TYPE duration_unit_enum    AS ENUM ('day','month','year');
CREATE TYPE extension_type_enum   AS ENUM ('extension','goodwill');
CREATE TYPE extension_status_enum AS ENUM ('pending','approved','rejected','expired');

-- ===================  MASTER DATA  ==========================

-- แบรนด์/ผลิตภัณฑ์: SENA, LivNex, RentNex
-- unit_warranty_type_codes    → warranty_type.code[] ที่ใช้ใน UNIT
-- common_warranty_type_codes  → warranty_type.code[] ที่ใช้ใน COMMON_AREA
CREATE TABLE product (
    id                         UUID         PRIMARY KEY DEFAULT gen_random_uuid(),
    name_th                    VARCHAR(100) NOT NULL,
    name_en                    VARCHAR(100),
    unit_warranty_type_codes   TEXT[]       NOT NULL DEFAULT '{}',
    common_warranty_type_codes TEXT[]       NOT NULL DEFAULT '{}',
    is_active                  BOOLEAN      NOT NULL DEFAULT TRUE,
    created_at                 TIMESTAMPTZ  NOT NULL DEFAULT NOW(),
    updated_at                 TIMESTAMPTZ  NOT NULL DEFAULT NOW()
);

-- ประเภทอสังหาริมทรัพย์: บ้าน, คอนโด
CREATE TABLE property_types (
    id          UUID         PRIMARY KEY DEFAULT gen_random_uuid(),
    name_th     VARCHAR(100) NOT NULL,
    name_en     VARCHAR(100),
    is_active   BOOLEAN      NOT NULL DEFAULT TRUE,
    created_at  TIMESTAMPTZ  NOT NULL DEFAULT NOW(),
    updated_at  TIMESTAMPTZ  NOT NULL DEFAULT NOW()
);

-- ขอบเขตทรัพย์สิน: ยูนิต (ห้องชุด/บ้าน), ส่วนกลาง
CREATE TABLE asset_scopes (
    id          UUID         PRIMARY KEY DEFAULT gen_random_uuid(),
    name_en     VARCHAR(30)  NOT NULL UNIQUE,
    name_th     VARCHAR(100) NOT NULL,
    created_at  TIMESTAMPTZ  NOT NULL DEFAULT NOW()
);

-- ประเภทการรับประกัน: โครงสร้าง, สถาปัตย์, ส่วนควบ ฯลฯ
-- in_unit=TRUE        → ใช้ใน UNIT (บ้าน/ห้องชุด)
-- in_common_area=TRUE  → ใช้ใน COMMON_AREA (ส่วนกลาง)
-- STRUCTURE อยู่ทั้ง 2 scope
CREATE TABLE warranty_types (
    id              UUID         PRIMARY KEY DEFAULT gen_random_uuid(),
    code            VARCHAR(50)  NOT NULL UNIQUE,
    name_th         VARCHAR(100) NOT NULL,
    name_en         VARCHAR(100),
    display_order   INT          NOT NULL DEFAULT 0,
    in_unit         BOOLEAN      NOT NULL DEFAULT FALSE,
    in_common_area  BOOLEAN      NOT NULL DEFAULT FALSE,
    is_active       BOOLEAN      NOT NULL DEFAULT TRUE,
    created_at      TIMESTAMPTZ  NOT NULL DEFAULT NOW(),
    updated_at      TIMESTAMPTZ  NOT NULL DEFAULT NOW()
);

-- ประเภทวันเริ่มนับประกัน
CREATE TABLE base_date_types (
    id          UUID         PRIMARY KEY DEFAULT gen_random_uuid(),
    name_en     VARCHAR(40)  NOT NULL UNIQUE,
    name_th     VARCHAR(100) NOT NULL,
    description TEXT,
    created_at  TIMESTAMPTZ  NOT NULL DEFAULT NOW()
);

-- ===================  CATEGORY HIERARCHY  ===================
-- หมวดหมู่หลัก → หมวดหมู่ย่อย → อาการ/ปัญหา
-- ลำดับชั้นนี้แสดงบนหน้าแอปเมื่อลูกบ้านแจ้งซ่อม
-- categories แยกตาม property_type (บ้าน/คอนโด) และ asset_scope (ยูนิต/ส่วนกลาง)

CREATE TABLE main_categories (
    id               UUID         PRIMARY KEY DEFAULT gen_random_uuid(),
    product_id       UUID         NOT NULL REFERENCES product(id),
    property_type_id UUID         NOT NULL REFERENCES property_types(id),
    asset_scope_id   UUID         NOT NULL REFERENCES asset_scopes(id),
    name_th          VARCHAR(200) NOT NULL,
    display_order    INT          NOT NULL DEFAULT 0,
    icon_url         VARCHAR(500),
    is_active        BOOLEAN      NOT NULL DEFAULT TRUE,
    created_at       TIMESTAMPTZ  NOT NULL DEFAULT NOW(),
    updated_at       TIMESTAMPTZ  NOT NULL DEFAULT NOW(),
    UNIQUE (product_id, property_type_id, asset_scope_id, name_th)
);

CREATE TABLE subcategories (
    id               UUID         PRIMARY KEY DEFAULT gen_random_uuid(),
    main_category_id UUID         NOT NULL REFERENCES main_categories(id),
    name_th          VARCHAR(200) NOT NULL,
    display_order    INT          NOT NULL DEFAULT 0,
    is_active        BOOLEAN      NOT NULL DEFAULT TRUE,
    created_at       TIMESTAMPTZ  NOT NULL DEFAULT NOW(),
    updated_at       TIMESTAMPTZ  NOT NULL DEFAULT NOW(),
    UNIQUE (main_category_id, name_th)
);

CREATE TABLE issue_symptoms (
    id              UUID         PRIMARY KEY DEFAULT gen_random_uuid(),
    subcategory_id  UUID         NOT NULL REFERENCES subcategories(id),
    name_th         VARCHAR(300) NOT NULL,
    is_other        BOOLEAN      NOT NULL DEFAULT FALSE,  -- "อื่น ๆ โปรดระบุในรายละเอียด"
    display_order   INT          NOT NULL DEFAULT 0,
    is_active       BOOLEAN      NOT NULL DEFAULT TRUE,
    created_at      TIMESTAMPTZ  NOT NULL DEFAULT NOW(),
    updated_at      TIMESTAMPTZ  NOT NULL DEFAULT NOW(),
    UNIQUE (subcategory_id, name_th)
);

-- ===================  POLICY VERSIONING  ====================
-- ทุกครั้งที่กฎประกันเปลี่ยน → สร้าง version ใหม่
-- ยูนิตที่โอนแล้วยังคงใช้ version เดิม (ล็อกไว้)

CREATE TABLE warranty_policy_versions (
    id              UUID                PRIMARY KEY DEFAULT gen_random_uuid(),
    version_code    VARCHAR(20)         NOT NULL UNIQUE,   -- e.g. "V3.2"
    name            VARCHAR(200),
    description     TEXT,
    effective_date  DATE                NOT NULL,
    status          policy_status_enum  NOT NULL DEFAULT 'draft',
    approved_by     VARCHAR(100),
    approved_at     TIMESTAMPTZ,
    created_by      VARCHAR(100),
    created_at      TIMESTAMPTZ         NOT NULL DEFAULT NOW(),
    updated_at      TIMESTAMPTZ         NOT NULL DEFAULT NOW()
);

COMMENT ON TABLE warranty_policy_versions IS
  'แต่ละ version คือชุดกฎประกันทั้งหมดที่ใช้ ณ ช่วงเวลาหนึ่ง '
  '→ ยูนิตล็อก version ตอนโอน; policy ใหม่ใช้เฉพาะยูนิตใหม่';

-- กฎการรับประกัน (1 แถว = 1 อาการ ภายใต้บริบท brand/property/scope)
CREATE TABLE warranty_policy_rules (
    id                  UUID               PRIMARY KEY DEFAULT gen_random_uuid(),
    policy_version_id   UUID               NOT NULL REFERENCES warranty_policy_versions(id),
    brand_id            UUID               NOT NULL REFERENCES product(id),
    property_type_id    UUID               NOT NULL REFERENCES property_types(id),
    asset_scope_id      UUID               NOT NULL REFERENCES asset_scopes(id),
    issue_symptom_id    UUID               NOT NULL REFERENCES issue_symptoms(id),
    warranty_type_id    UUID               NOT NULL REFERENCES warranty_types(id),
    duration_value      NUMERIC(5,1)       NOT NULL,
    duration_unit       duration_unit_enum NOT NULL DEFAULT 'year',
    base_date_type_id   UUID               NOT NULL REFERENCES base_date_types(id),
    condition_group     VARCHAR(50),       -- NULL = ไม่มีเงื่อนไข / 'within_1yr_reg' / 'after_1yr_reg'
    is_urgent           BOOLEAN            NOT NULL DEFAULT FALSE,
    sla_days            INT,
    notes               TEXT,
    is_active           BOOLEAN            NOT NULL DEFAULT TRUE,
    created_at          TIMESTAMPTZ        NOT NULL DEFAULT NOW(),
    updated_at          TIMESTAMPTZ        NOT NULL DEFAULT NOW(),

    -- ป้องกันกฎซ้ำ: version+brand+property+scope+symptom+condition ต้อง unique
    UNIQUE (policy_version_id, brand_id, property_type_id,
            asset_scope_id, issue_symptom_id, condition_group)
);

COMMENT ON COLUMN warranty_policy_rules.condition_group IS
  'ใช้สำหรับกฎที่มีเงื่อนไข เช่น SENA คอนโด แบ่ง 2 ชุด '
  'ตามระยะห่างระหว่างวันโอนกับวันจดทะเบียนอาคารชุด';

-- เงื่อนไขพิเศษ (ตัดสินว่ายูนิตใดใช้ condition_group ไหน)
CREATE TABLE warranty_policy_conditions (
    id                  UUID         PRIMARY KEY DEFAULT gen_random_uuid(),
    policy_version_id   UUID         NOT NULL REFERENCES warranty_policy_versions(id),
    brand_id            UUID         NOT NULL REFERENCES product(id),
    property_type_id    UUID         NOT NULL REFERENCES property_types(id),
    condition_group     VARCHAR(50)  NOT NULL,    -- ตรงกับ warranty_policy_rules.condition_group
    condition_label     VARCHAR(200) NOT NULL,    -- คำอธิบายเงื่อนไข (แสดงใน UI)
    condition_expression JSONB       NOT NULL,    -- ตรรกะประเมินผล
    evaluation_order    INT          NOT NULL DEFAULT 0,
    notes               TEXT,
    created_at          TIMESTAMPTZ  NOT NULL DEFAULT NOW(),

    UNIQUE (policy_version_id, brand_id, property_type_id, condition_group)
);

COMMENT ON TABLE warranty_policy_conditions IS
  'ตัวอย่าง condition_expression สำหรับ SENA คอนโด: '
  '{"field_a": "transfer_date", "field_b": "building_registration_date", '
  '"operator": "<=", "interval": "1 year"}';

-- ===================  PROJECTS & UNITS  =====================

CREATE TABLE projects (
    id                          UUID         PRIMARY KEY DEFAULT gen_random_uuid(),
    property_type_id            UUID         NOT NULL REFERENCES property_types(id),
    project_code                VARCHAR(50)  NOT NULL UNIQUE,
    name_th                     VARCHAR(300) NOT NULL,
    name_en                     VARCHAR(300),
    building_registration_date  DATE,        -- วันจดทะเบียนอาคารชุด (คอนโดเท่านั้น)
    address                     TEXT,
    is_active                   BOOLEAN      NOT NULL DEFAULT TRUE,
    created_at                  TIMESTAMPTZ  NOT NULL DEFAULT NOW(),
    updated_at                  TIMESTAMPTZ  NOT NULL DEFAULT NOW()
);

CREATE TABLE units (
    id                  UUID             PRIMARY KEY DEFAULT gen_random_uuid(),
    project_id          UUID             NOT NULL REFERENCES projects(id),
    unit_number         VARCHAR(50)      NOT NULL,
    house_number        VARCHAR(50),             -- เลขที่บ้าน / เลขห้องตามทะเบียนบ้าน
    sale_type           sale_type_enum   NOT NULL DEFAULT 'sena',
    policy_version_id   UUID             NOT NULL REFERENCES warranty_policy_versions(id),
    -- วันสำคัญ
    transfer_date       DATE,            -- วันโอนกรรมสิทธิ์ (ใช้เสมอสำหรับบ้าน)
    move_in_date        DATE,            -- วันเข้าอยู่
    lease_start_date    DATE,            -- วันเริ่มสัญญาเช่า (RentNex)
    lease_end_date      DATE,
    -- ข้อมูลเจ้าของ/ผู้เช่า
    owner_name          VARCHAR(200),
    owner_contact       VARCHAR(200),
    notes               TEXT,
    is_active           BOOLEAN          NOT NULL DEFAULT TRUE,
    created_at          TIMESTAMPTZ      NOT NULL DEFAULT NOW(),
    updated_at          TIMESTAMPTZ      NOT NULL DEFAULT NOW(),

    UNIQUE (project_id, unit_number)
);

COMMENT ON COLUMN units.policy_version_id IS
  'ล็อก ณ วันโอน — ถ้า policy เปลี่ยนภายหลัง ยูนิตนี้ยังคงใช้ version เดิม';

-- ===================  WARRANTY COVERAGE  ====================
-- สิทธิประกันจริงต่อยูนิต (คำนวณจาก policy + วันสำคัญ)

CREATE TABLE unit_warranty_coverages (
    id                      UUID             PRIMARY KEY DEFAULT gen_random_uuid(),
    unit_id                 UUID             NOT NULL REFERENCES units(id),
    warranty_type_id        UUID             NOT NULL REFERENCES warranty_types(id),
    policy_rule_id          UUID             REFERENCES warranty_policy_rules(id),
    base_date               DATE             NOT NULL,
    base_date_type_id       UUID             NOT NULL REFERENCES base_date_types(id),
    duration_value          NUMERIC(5,1)     NOT NULL,
    duration_unit           duration_unit_enum NOT NULL,
    expiry_date             DATE             NOT NULL,  -- วันหมดประกัน (คำนวณ)
    extended_expiry_date    DATE,                       -- วันหมดหลังขยาย (ถ้ามี)
    condition_matched       VARCHAR(50),                -- condition_group ที่ตรง
    notes                   TEXT,
    -- ── Auto-computed columns (updated by trigger + daily fn_refresh_coverage_status) ──
    days_remaining          INT,            -- จำนวนวันที่เหลือ (ลบ = หมดแล้ว)
    warranty_status         VARCHAR(20),    -- 'active' | 'expiring_soon' (≤90วัน) | 'expired'
    computed_at             TIMESTAMPTZ      NOT NULL DEFAULT NOW(),
    created_at              TIMESTAMPTZ      NOT NULL DEFAULT NOW(),
    updated_at              TIMESTAMPTZ      NOT NULL DEFAULT NOW(),

    UNIQUE (unit_id, warranty_type_id)
);

-- ===================  EXTENSIONS & GOODWILL  ================

CREATE TABLE warranty_extensions (
    id                      UUID                   PRIMARY KEY DEFAULT gen_random_uuid(),
    unit_id                 UUID                   NOT NULL REFERENCES units(id),
    warranty_type_id        UUID                   REFERENCES warranty_types(id),  -- NULL = ทุกประเภท
    extension_type          extension_type_enum    NOT NULL,
    original_expiry_date    DATE                   NOT NULL,
    new_expiry_date         DATE,                  -- extension → วันใหม่ / goodwill → NULL
    reason                  TEXT                   NOT NULL,
    status                  extension_status_enum  NOT NULL DEFAULT 'pending',
    approved_by             VARCHAR(100),
    approved_at             TIMESTAMPTZ,
    notes                   TEXT,
    created_at              TIMESTAMPTZ            NOT NULL DEFAULT NOW(),
    updated_at              TIMESTAMPTZ            NOT NULL DEFAULT NOW()
);

COMMENT ON TABLE warranty_extensions IS
  'extension = ขยายระยะประกัน (มี new_expiry_date); '
  'goodwill = อนุมัติซ่อมครั้งเดียวแม้หมดประกัน (new_expiry_date = NULL)';

-- ===================  AUDIT LOG  ============================

CREATE TABLE audit_log (
    id          UUID         PRIMARY KEY DEFAULT gen_random_uuid(),
    table_name  VARCHAR(60)  NOT NULL,
    record_id   UUID         NOT NULL,
    action      VARCHAR(10)  NOT NULL,  -- INSERT / UPDATE / DELETE
    old_data    JSONB,
    new_data    JSONB,
    changed_by  VARCHAR(100),
    changed_at  TIMESTAMPTZ  NOT NULL DEFAULT NOW()
);

-- ===================  INDEXES  ==============================

-- Policy rules: ค้นหากฎตาม brand/property/version
CREATE INDEX idx_policy_rules_lookup
    ON warranty_policy_rules (policy_version_id, brand_id, property_type_id, asset_scope_id);

CREATE INDEX idx_policy_rules_symptom
    ON warranty_policy_rules (issue_symptom_id);

-- Category hierarchy: ค้นหาตาม property_type + asset_scope
CREATE INDEX idx_main_categories_product_type_scope
    ON main_categories (product_id, property_type_id, asset_scope_id);

-- Category hierarchy: ค้นหาย่อยจากหลัก
CREATE INDEX idx_subcategories_main
    ON subcategories (main_category_id);

CREATE INDEX idx_symptoms_subcategory
    ON issue_symptoms (subcategory_id);

-- Units: ค้นหายูนิตตามโครงการ
CREATE INDEX idx_units_project
    ON units (project_id);

CREATE INDEX idx_units_policy_version
    ON units (policy_version_id);

-- Coverage: ค้นหาประกันตามยูนิตและวันหมดอายุ
CREATE INDEX idx_coverages_unit
    ON unit_warranty_coverages (unit_id);

CREATE INDEX idx_coverages_expiry
    ON unit_warranty_coverages (expiry_date);

-- Extensions: ค้นหาการขยายประกัน
CREATE INDEX idx_extensions_unit
    ON warranty_extensions (unit_id);

-- Audit log: ค้นหาประวัติตามตารางและเวลา
CREATE INDEX idx_audit_table_record
    ON audit_log (table_name, record_id);

CREATE INDEX idx_audit_changed_at
    ON audit_log (changed_at);

-- ===================  TRIGGERS  =============================

-- Auto-update updated_at on any row change
CREATE OR REPLACE FUNCTION fn_set_updated_at()
RETURNS TRIGGER AS $$
BEGIN
    NEW.updated_at = NOW();
    RETURN NEW;
END;
$$ LANGUAGE plpgsql;

DO $$
DECLARE
    t TEXT;
BEGIN
    FOR t IN
        SELECT unnest(ARRAY[
            'product','property_types','warranty_types',
            'main_categories','subcategories','issue_symptoms',
            'warranty_policy_versions','warranty_policy_rules',
            'projects','units','unit_warranty_coverages',
            'warranty_extensions'
        ])
    LOOP
        EXECUTE format(
            'CREATE TRIGGER trg_%s_updated_at
             BEFORE UPDATE ON %I
             FOR EACH ROW EXECUTE FUNCTION fn_set_updated_at()',
            t, t
        );
    END LOOP;
END;
$$;

COMMIT;
