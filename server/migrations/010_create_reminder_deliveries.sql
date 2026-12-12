-- Migration: 010_create_reminder_deliveries
-- Description: Per-destination reminder delivery tracking for independent web-push and FCM retries with lease recovery
-- Rollback:
--   DROP TABLE IF EXISTS reminder_deliveries;

CREATE TABLE IF NOT EXISTS reminder_deliveries (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  reminder_id UUID NOT NULL REFERENCES reminders(id) ON DELETE CASCADE,
  channel VARCHAR(16) NOT NULL CHECK (channel IN ('web', 'fcm')),
  destination_id UUID NOT NULL,
  status VARCHAR(20) NOT NULL DEFAULT 'pending'
    CHECK (status IN ('pending', 'processing', 'delivered', 'failed', 'cancelled')),
  attempts INTEGER NOT NULL DEFAULT 0 CHECK (attempts >= 0),
  next_attempt_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  lease_expires_at TIMESTAMPTZ NULL,
  claimed_at TIMESTAMPTZ NULL,
  delivered_at TIMESTAMPTZ NULL,
  last_error_code VARCHAR(120) NULL,
  last_error_message TEXT NULL,
  created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  CONSTRAINT uq_reminder_deliveries_destination UNIQUE (reminder_id, channel, destination_id)
);

-- Claim due pending deliveries efficiently
CREATE INDEX IF NOT EXISTS idx_reminder_deliveries_due_pending
  ON reminder_deliveries (next_attempt_at ASC, id ASC)
  WHERE status = 'pending';

-- Recover expired processing leases after worker crashes
CREATE INDEX IF NOT EXISTS idx_reminder_deliveries_expired_lease
  ON reminder_deliveries (lease_expires_at ASC)
  WHERE status = 'processing' AND lease_expires_at IS NOT NULL;

-- Lookup deliveries belonging to a reminder
CREATE INDEX IF NOT EXISTS idx_reminder_deliveries_reminder_id
  ON reminder_deliveries (reminder_id);

-- Fast destination-based cancellation on unregister, prune, or account reassignment
CREATE INDEX IF NOT EXISTS idx_reminder_deliveries_destination
  ON reminder_deliveries (channel, destination_id)
  WHERE status IN ('pending', 'processing');
