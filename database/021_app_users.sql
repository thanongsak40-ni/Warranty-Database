-- 021a: Add attachment_url to unit_warranty_coverages
ALTER TABLE unit_warranty_coverages
  ADD COLUMN IF NOT EXISTS attachment_url TEXT DEFAULT NULL;

-- 021b: App Users table for simple login
CREATE TABLE IF NOT EXISTS app_users (
  id           UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  username     TEXT NOT NULL UNIQUE,
  password_hash TEXT NOT NULL,
  display_name TEXT NOT NULL,
  role         TEXT NOT NULL DEFAULT 'viewer' CHECK (role IN ('admin','manager','viewer')),
  is_active    BOOLEAN NOT NULL DEFAULT TRUE,
  last_login   TIMESTAMPTZ,
  created_at   TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  updated_at   TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

-- Default admin (password = Admin@1234 → sha256 hash will be set by Python script)
-- This just creates the table; run 021_seed_users.py to add users
