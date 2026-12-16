-- Migration: 011_create_password_reset_otps
-- Description: Secure 6-digit password recovery OTPs with attempt limits, single-use locking, and 256-bit reset-token handoff
-- Rollback:
--   DROP TABLE IF EXISTS password_reset_otps;

CREATE TABLE IF NOT EXISTS password_reset_otps (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  user_id UUID NOT NULL REFERENCES users(id) ON DELETE CASCADE,
  otp_salt VARCHAR(32) NOT NULL,
  otp_hash VARCHAR(64) NOT NULL,
  attempts INTEGER NOT NULL DEFAULT 0 CHECK (attempts >= 0),
  max_attempts INTEGER NOT NULL DEFAULT 5 CHECK (max_attempts > 0),
  expires_at TIMESTAMPTZ NOT NULL,
  used_at TIMESTAMPTZ NULL,
  reset_token_hash VARCHAR(64) NULL UNIQUE,
  reset_token_expires_at TIMESTAMPTZ NULL,
  reset_completed_at TIMESTAMPTZ NULL,
  created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  CONSTRAINT chk_password_reset_otps_attempts_lte_max CHECK (attempts <= max_attempts),
  CONSTRAINT chk_password_reset_otps_expiry_after_created CHECK (expires_at > created_at),
  CONSTRAINT chk_password_reset_otps_reset_token_pair CHECK (
    (reset_token_hash IS NULL AND reset_token_expires_at IS NULL)
    OR (reset_token_hash IS NOT NULL AND reset_token_expires_at IS NOT NULL)
  )
);

-- Fast lookup & invalidation of active (unconsumed) OTPs per user
CREATE INDEX IF NOT EXISTS idx_password_reset_otps_user_active
  ON password_reset_otps (user_id, created_at DESC)
  WHERE used_at IS NULL;

-- Fast lookup of active reset-token handoff records
CREATE INDEX IF NOT EXISTS idx_password_reset_otps_reset_token_active
  ON password_reset_otps (reset_token_hash)
  WHERE reset_token_hash IS NOT NULL AND reset_completed_at IS NULL;

-- Efficient cleanup of expired OTP and reset records
CREATE INDEX IF NOT EXISTS idx_password_reset_otps_expires_at
  ON password_reset_otps (expires_at);
