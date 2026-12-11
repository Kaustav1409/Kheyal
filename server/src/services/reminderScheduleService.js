const reminderRepository = require('../repositories/reminderRepository');
const { getZonedWallClockParts, zonedWallClockToUtc } = require('./parsingService');

const DEFAULT_TIMEZONE = 'Asia/Kolkata';
const DEFAULT_QUIET_HOURS_START = '23:00';
const DEFAULT_QUIET_HOURS_END = '07:00';

/**
 * Parses an HH:MM (or HH:MM:SS) 24-hour time string into { hour, minute, totalMinutes }.
 * Returns null if invalid.
 */
function parseTimeHHMM(value) {
  if (!value || typeof value !== 'string') return null;
  const match = value.match(/^([01]\d|2[0-3]):([0-5]\d)(?::[0-5]\d)?$/);
  if (!match) return null;
  const hour = parseInt(match[1], 10);
  const minute = parseInt(match[2], 10);
  return { hour, minute, totalMinutes: hour * 60 + minute };
}

/**
 * Shifts a Gregorian calendar date (year, month 1..12, day 1..31) by deltaDays
 * using pure UTC calendar arithmetic (immune to DST 23h/25h days).
 */
function addCalendarDays({ year, month, day }, deltaDays) {
  const shifted = new Date(Date.UTC(year, month - 1, day + deltaDays));
  return {
    year: shifted.getUTCFullYear(),
    month: shifted.getUTCMonth() + 1,
    day: shifted.getUTCDate(),
  };
}

/**
 * Enforces DST-safe quiet hours in the user's IANA timezone.
 *
 * Rules (M3.1 §8):
 * - Half-open local wall-clock interval [quietHoursStart, quietHoursEnd).
 * - Equal start and end times (start === end) explicitly disable quiet hours (no-op).
 * - Overnight intervals (start > end, e.g. 23:00 -> 07:00) hold reminders in
 *   [start, 24:00) until next day's quietHoursEnd, and in [00:00, end) until same day's quietHoursEnd.
 * - Same-day intervals (start < end) hold reminders in [start, end) until same day's quietHoursEnd.
 * - Never moves a reminder earlier.
 * - Uses DST-safe zonedWallClockToUtc (spring-forward gaps advance post-transition;
 *   fall-back resolves deterministically).
 *
 * @returns {Date} adjusted UTC Date
 */
function applyQuietHours(
  sendAt,
  {
    timezone = DEFAULT_TIMEZONE,
    quietHoursStart = DEFAULT_QUIET_HOURS_START,
    quietHoursEnd = DEFAULT_QUIET_HOURS_END,
  } = {}
) {
  const start = parseTimeHHMM(quietHoursStart);
  const end = parseTimeHHMM(quietHoursEnd);

  // Equal start/end explicitly disables quiet hours; invalid values fall back to no-op.
  if (!start || !end || start.totalMinutes === end.totalMinutes) {
    return sendAt;
  }

  const localParts = getZonedWallClockParts(sendAt, timezone);
  const localMinutes = localParts.hour * 60 + localParts.minute;

  let inQuietHours = false;
  let targetDate = {
    year: localParts.year,
    month: localParts.month,
    day: localParts.day,
  };

  if (start.totalMinutes > end.totalMinutes) {
    // Overnight quiet hours (e.g. 23:00 -> 07:00)
    if (localMinutes >= start.totalMinutes) {
      inQuietHours = true;
      targetDate = addCalendarDays(targetDate, 1);
    } else if (localMinutes < end.totalMinutes) {
      inQuietHours = true;
    }
  } else {
    // Same-day quiet hours (e.g. 13:00 -> 15:00)
    if (localMinutes >= start.totalMinutes && localMinutes < end.totalMinutes) {
      inQuietHours = true;
    }
  }

  if (!inQuietHours) {
    return sendAt;
  }

  const heldSendAt = zonedWallClockToUtc(
    {
      year: targetDate.year,
      month: targetDate.month,
      day: targetDate.day,
      hour: end.hour,
      minute: end.minute,
      second: 0,
    },
    timezone
  );

  // Safety guarantee: never move a reminder earlier than its original sendAt.
  if (heldSendAt.getTime() < sendAt.getTime()) {
    return sendAt;
  }

  return heldSendAt;
}

/**
 * Calculates reminder dispatch schedules based on PRD §8 & M3.1 quiet-hours rules:
 * - Explicit time: 48h, 24h, 6h before dueAt.
 * - Date-only: Night before (22:30 local) and morning of (07:00 local) in user's IANA timezone.
 * - Undated: No reminders.
 * - Quiet hours: Held until quietHoursEnd local; skipped if adjusted time >= dueAt.
 * - Filters out offsets already in the past and deduplicates identical sendAt timestamps.
 */
function calculateReminders(
  deadline,
  {
    now = new Date(),
    timezone = DEFAULT_TIMEZONE,
    quietHoursStart = DEFAULT_QUIET_HOURS_START,
    quietHoursEnd = DEFAULT_QUIET_HOURS_END,
    excludeKinds = null,
  } = {}
) {
  if (!deadline || !deadline.dueAt) {
    return [];
  }

  const dueDate = new Date(deadline.dueAt);
  const dueTime = dueDate.getTime();
  const nowTime = now.getTime();
  const candidates = [];

  if (deadline.hasDueTime) {
    // Case 1: Deadline with explicit date and time (48h, 24h, 6h before)
    const offsets = [
      { kind: '48h', ms: 48 * 60 * 60 * 1000 },
      { kind: '24h', ms: 24 * 60 * 60 * 1000 },
      { kind: '6h', ms: 6 * 60 * 60 * 1000 },
    ];

    for (const offset of offsets) {
      candidates.push({
        kind: offset.kind,
        rawSendAt: new Date(dueTime - offset.ms),
      });
    }
  } else {
    // Case 2: Date-only deadline (due date at 23:59 local in user's IANA timezone)
    const dueParts = getZonedWallClockParts(dueDate, timezone);
    const prevDay = addCalendarDays(dueParts, -1);

    const nightBefore = zonedWallClockToUtc(
      {
        year: prevDay.year,
        month: prevDay.month,
        day: prevDay.day,
        hour: 22,
        minute: 30,
        second: 0,
      },
      timezone
    );
    candidates.push({ kind: 'night_before', rawSendAt: nightBefore });

    const morningOf = zonedWallClockToUtc(
      {
        year: dueParts.year,
        month: dueParts.month,
        day: dueParts.day,
        hour: 7,
        minute: 0,
        second: 0,
      },
      timezone
    );
    candidates.push({ kind: 'morning_of', rawSendAt: morningOf });
  }

  const reminders = [];
  const seenSendTimes = new Set();

  for (const candidate of candidates) {
    // Skip reminder kinds already sent or currently processing
    if (excludeKinds && excludeKinds.has(candidate.kind)) {
      continue;
    }

    // Skip raw offsets that are already in the past before quiet-hours adjustment
    if (candidate.rawSendAt.getTime() <= nowTime) {
      continue;
    }

    const adjustedSendAt = applyQuietHours(candidate.rawSendAt, {
      timezone,
      quietHoursStart,
      quietHoursEnd,
    });

    const adjustedMs = adjustedSendAt.getTime();

    // Skip if adjusted time falls in the past or at/after the deadline itself
    if (adjustedMs <= nowTime || adjustedMs >= dueTime) {
      continue;
    }

    // Avoid duplicate notifications landing on the exact same instant
    if (seenSendTimes.has(adjustedMs)) {
      continue;
    }
    seenSendTimes.add(adjustedMs);

    reminders.push({
      deadlineId: deadline.id,
      kind: candidate.kind,
      sendAt: adjustedSendAt,
      status: 'pending',
    });
  }

  return reminders;
}

async function scheduleForDeadline(deadline, options = {}) {
  const { client = null, ...calcOptions } = options;
  const remindersToCreate = calculateReminders(deadline, calcOptions);
  if (remindersToCreate.length === 0) {
    return [];
  }
  return await reminderRepository.createMany(remindersToCreate, client);
}

async function cancelForDeadline(deadlineId, { client = null } = {}) {
  return await reminderRepository.cancelPendingByDeadlineId(deadlineId, client);
}

async function rescheduleForDeadline(deadline, options = {}) {
  const { client = null, preserveDispatchedKinds = false, ...calcOptions } = options;
  // Cancel previous pending reminders first
  await cancelForDeadline(deadline.id, { client });

  // When reactivating (Undo) without changing dueAt/hasDueTime, exclude kinds
  // already sent or processing (queried strictly AFTER cancellation).
  let excludeKinds = calcOptions.excludeKinds || null;
  if (preserveDispatchedKinds && client) {
    const dispatched = await reminderRepository.findDispatchedKindsByDeadlineIds(
      [deadline.id],
      client
    );
    if (dispatched.length > 0) {
      excludeKinds = new Set([
        ...(excludeKinds || []),
        ...dispatched.map((r) => r.kind),
      ]);
    }
  }

  // Schedule new reminders for upcoming offsets
  return await scheduleForDeadline(deadline, {
    ...calcOptions,
    excludeKinds,
    client,
  });
}

/**
 * Atomically reschedules all eligible pending reminders for a user inside an
 * active transaction after a timezone or quiet-hours preference change.
 *
 * Mandatory concurrency order (caller already holds FOR UPDATE lock on user row):
 * 1. Lock eligible active future dated deadlines in deterministic id ASC order.
 * 2. Cancel all pending reminders for those deadlines FIRST.
 * 3. Query sent/processing kinds in a fresh SQL statement AFTER cancellation.
 * 4. Recalculate reminders excluding sent/processing kinds.
 * 5. Bulk-insert replacement pending reminders.
 */
async function reschedulePendingForUser(
  userId,
  { timezone, quietHoursStart, quietHoursEnd },
  { client, now = new Date() }
) {
  const activeDeadlines = await reminderRepository.lockActiveFutureDeadlinesForUser(
    userId,
    client
  );
  if (activeDeadlines.length === 0) {
    return { cancelledCount: 0, scheduledCount: 0 };
  }

  const deadlineIds = activeDeadlines.map((d) => d.id);

  // Step 3 (mandatory order): cancel eligible pending reminders first
  const cancelled = await reminderRepository.cancelPendingByDeadlineIds(
    deadlineIds,
    client
  );

  // Step 4 (mandatory order): query sent/processing kinds in a fresh statement AFTER cancellation
  const dispatchedRows = await reminderRepository.findDispatchedKindsByDeadlineIds(
    deadlineIds,
    client
  );

  const dispatchedByDeadline = new Map();
  for (const row of dispatchedRows) {
    if (!dispatchedByDeadline.has(row.deadlineId)) {
      dispatchedByDeadline.set(row.deadlineId, new Set());
    }
    dispatchedByDeadline.get(row.deadlineId).add(row.kind);
  }

  // Step 5: recalculate replacement schedules excluding sent/processing kinds
  const toInsert = [];
  for (const deadline of activeDeadlines) {
    const excludeKinds = dispatchedByDeadline.get(deadline.id) || null;
    const recalculated = calculateReminders(deadline, {
      now,
      timezone,
      quietHoursStart,
      quietHoursEnd,
      excludeKinds,
    });
    toInsert.push(...recalculated);
  }

  // Step 6: insert replacement pending reminders in the same transaction
  const created = await reminderRepository.createMany(toInsert, client);

  return {
    cancelledCount: cancelled.length,
    scheduledCount: created.length,
  };
}

module.exports = {
  calculateReminders,
  applyQuietHours,
  parseTimeHHMM,
  scheduleForDeadline,
  cancelForDeadline,
  rescheduleForDeadline,
  reschedulePendingForUser,
  DEFAULT_TIMEZONE,
  DEFAULT_QUIET_HOURS_START,
  DEFAULT_QUIET_HOURS_END,
};

