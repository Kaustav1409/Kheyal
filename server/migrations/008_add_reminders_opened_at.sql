-- Migration: 008_add_reminders_opened_at
-- Description: Add opened_at timestamp and feed index on reminders for Notification Centre
-- Rollback:
--   DROP INDEX IF EXISTS idx_reminders_deadline_send_at;
--   ALTER TABLE reminders DROP COLUMN IF EXISTS opened_at;

ALTER TABLE reminders
  ADD COLUMN IF NOT EXISTS opened_at TIMESTAMPTZ NULL;

CREATE INDEX IF NOT EXISTS idx_reminders_deadline_send_at
  ON reminders(deadline_id, send_at DESC);
