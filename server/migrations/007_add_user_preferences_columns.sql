-- Migration: 007_add_user_preferences_columns
-- Description: Add user preference columns (start_by_buffer_hours, quiet_hours_start, quiet_hours_end, onboarding_completed)
-- Note: display_name was already added in 006_add_user_display_name.sql; timezone already exists from 001_create_users.sql.
-- Rollback:
--   ALTER TABLE users
--     DROP COLUMN IF EXISTS onboarding_completed,
--     DROP COLUMN IF EXISTS quiet_hours_end,
--     DROP COLUMN IF EXISTS quiet_hours_start,
--     DROP COLUMN IF EXISTS start_by_buffer_hours;

ALTER TABLE users
  ADD COLUMN IF NOT EXISTS start_by_buffer_hours NUMERIC(4,2) NOT NULL DEFAULT 2.0
    CONSTRAINT chk_users_start_by_buffer_hours CHECK (start_by_buffer_hours >= 0 AND start_by_buffer_hours <= 24),
  ADD COLUMN IF NOT EXISTS quiet_hours_start TIME NOT NULL DEFAULT '23:00',
  ADD COLUMN IF NOT EXISTS quiet_hours_end TIME NOT NULL DEFAULT '07:00',
  ADD COLUMN IF NOT EXISTS onboarding_completed BOOLEAN NOT NULL DEFAULT FALSE;
