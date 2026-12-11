-- Additive migration: persist user's full display name on registration
-- Reversible via: ALTER TABLE users DROP COLUMN IF EXISTS display_name;
ALTER TABLE users
ADD COLUMN IF NOT EXISTS display_name VARCHAR(120) NULL;
