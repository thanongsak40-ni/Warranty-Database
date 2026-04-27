-- ============================================================
-- Migration 035: Approval System Upgrade
-- 1. warranty_policy_versions — เพิ่ม product_id + property_type_id
-- 2. units — เพิ่ม product_id (direct column), populate จาก sale_type
-- 3. approver_configs — ตาราง config ผู้อนุมัติ (หน้า Settings)
-- 4. warranty_extensions — เพิ่ม approval_token + requested_by
-- ============================================================

-- ── 1. warranty_policy_versions ─────────────────────────────
-- เพิ่ม product_id และ property_type_id เพื่อแยก version ต่อแบรนด์+ประเภทอสังหา
ALTER TABLE warranty_policy_versions
    ADD COLUMN IF NOT EXISTS product_id       UUID REFERENCES product(id),
    ADD COLUMN IF NOT EXISTS property_type_id UUID REFERENCES property_types(id);

-- ── 2. units — เพิ่ม product_id ──────────────────────────────
ALTER TABLE units
    ADD COLUMN IF NOT EXISTS product_id UUID REFERENCES product(id);

-- Populate product_id จาก sale_type (cast ENUM→TEXT ก่อน compare)
UPDATE units u
SET product_id = p.id
FROM product p
WHERE LOWER(p.name_en) = LOWER(u.sale_type::TEXT)
  AND u.product_id IS NULL;

-- ── 3. approver_configs ──────────────────────────────────────
-- รายชื่อผู้อนุมัติ — config ได้จากหน้า Settings
CREATE TABLE IF NOT EXISTS approver_configs (
    id         UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    name       TEXT NOT NULL,
    email      TEXT NOT NULL,
    role       TEXT NOT NULL DEFAULT 'approver',  -- approver | cc
    is_active  BOOLEAN NOT NULL DEFAULT true,
    created_at TIMESTAMPTZ DEFAULT now(),
    updated_at TIMESTAMPTZ DEFAULT now()
);

-- ── 4. warranty_extensions — เพิ่ม approval flow columns ─────
ALTER TABLE warranty_extensions
    ADD COLUMN IF NOT EXISTS approval_token     TEXT UNIQUE,
    ADD COLUMN IF NOT EXISTS notified_at        TIMESTAMPTZ,
    ADD COLUMN IF NOT EXISTS rejected_reason    TEXT,
    ADD COLUMN IF NOT EXISTS requested_by_name  TEXT,
    ADD COLUMN IF NOT EXISTS requested_by_email TEXT;
