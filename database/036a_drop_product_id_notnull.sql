-- Migration 036a: drop NOT NULL constraint จาก product_id ใน main_categories
ALTER TABLE main_categories
    ALTER COLUMN product_id DROP NOT NULL;
