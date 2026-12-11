-- Migration: 009_create_device_push_tokens
-- Description: Preparatory storage for mobile FCM/APNs device push tokens (delivery implemented in M3.4)
-- Rollback:
--   DROP TABLE IF EXISTS device_push_tokens;

CREATE TABLE IF NOT EXISTS device_push_tokens (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  user_id UUID NOT NULL REFERENCES users(id) ON DELETE CASCADE,
  platform VARCHAR(16) NOT NULL CHECK (platform IN ('android', 'ios')),
  fcm_token TEXT NOT NULL UNIQUE,
  device_name VARCHAR(120) NULL,
  created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  last_seen_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE INDEX IF NOT EXISTS idx_device_push_tokens_user_id
  ON device_push_tokens(user_id);
