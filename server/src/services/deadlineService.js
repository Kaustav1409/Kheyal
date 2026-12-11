const { pool } = require('../config/db');
const deadlineRepository = require('../repositories/deadlineRepository');
const userRepository = require('../repositories/userRepository');
const reminderScheduleService = require('./reminderScheduleService');
const prioritizationService = require('./prioritizationService');

function toSchedulingOptions(prefs) {
  if (!prefs) {
    return {};
  }
  return {
    timezone: prefs.timezone,
    quietHoursStart: prefs.quietHoursStart,
    quietHoursEnd: prefs.quietHoursEnd,
  };
}

/**
 * Creates a deadline and schedules its initial reminders inside one transaction.
 * Acquires FOR SHARE on the user row first (matching preferencesService's
 * users -> deadlines -> reminders lock order) so concurrent createDeadline calls
 * do not block each other, while serializing cleanly against a concurrent
 * PATCH /me/preferences (FOR UPDATE on users).
 */
async function createDeadline(userId, data) {
  const client = await pool.connect();
  try {
    await client.query('BEGIN');

    const prefs = await userRepository.shareLockAndGetPreferencesById(userId, client);
    const deadline = await deadlineRepository.create(
      {
        userId,
        title: data.title,
        subject: data.subject,
        dueAt: data.dueAt,
        hasDueTime: data.hasDueTime !== undefined ? data.hasDueTime : true,
        effortHours: data.effortHours,
      },
      client
    );

    const reminders = await reminderScheduleService.scheduleForDeadline(deadline, {
      ...toSchedulingOptions(prefs),
      client,
    });

    await client.query('COMMIT');
    return {
      deadline,
      remindersScheduled: reminders.length,
    };
  } catch (err) {
    try {
      await client.query('ROLLBACK');
    } catch {
      // Ignore rollback errors
    }
    throw err;
  } finally {
    client.release();
  }
}

async function getDeadlines(userId, { status = 'active', subject = null } = {}) {
  return await deadlineRepository.findAllByUser({
    userId,
    status,
    subject,
  });
}

async function getDeadlineById(userId, id) {
  const deadline = await deadlineRepository.findByIdAndUser({ id, userId });
  if (!deadline) {
    const error = new Error('Deadline not found');
    error.status = 404;
    throw error;
  }
  return deadline;
}

/**
 * Updates a deadline and its reminder lifecycle atomically in one transaction.
 *
 * Concurrency & Deadlock-Freedom:
 * Acquires locks in the exact global order: users -> deadlines -> reminders.
 * 1. Acquires FOR SHARE on users(userId) first (non-blocking across concurrent
 *    deadline operations, while strictly serializing against preferencesService's
 *    FOR UPDATE on users(userId) — eliminating both stale reads and Undo
 *    completed->active phantom races with zero lock-order inversion).
 * 2. Updates deadlines(id) (acquiring the exclusive deadline row lock).
 * 3. Cancels/reschedules reminders on the same transaction client and commits.
 */
async function updateDeadline(userId, id, data) {
  const client = await pool.connect();
  try {
    await client.query('BEGIN');

    const prefs = await userRepository.shareLockAndGetPreferencesById(userId, client);

    const updated = await deadlineRepository.update(
      {
        id,
        userId,
        fields: data,
      },
      client
    );
    if (!updated) {
      await client.query('ROLLBACK');
      const error = new Error('Deadline not found');
      error.status = 404;
      throw error;
    }

    const dueChanged = data.dueAt !== undefined || data.hasDueTime !== undefined;

    if (data.status === 'completed') {
      await reminderScheduleService.cancelForDeadline(id, { client });
    } else if (data.status === 'active' || (dueChanged && updated.status === 'active')) {
      await reminderScheduleService.rescheduleForDeadline(updated, {
        ...toSchedulingOptions(prefs),
        preserveDispatchedKinds: data.status === 'active' && !dueChanged,
        client,
      });
    }

    await client.query('COMMIT');
    return updated;
  } catch (err) {
    try {
      await client.query('ROLLBACK');
    } catch {
      // Ignore rollback errors
    }
    throw err;
  } finally {
    client.release();
  }
}

async function deleteDeadline(userId, id) {
  await reminderScheduleService.cancelForDeadline(id);
  const deleted = await deadlineRepository.deleteByIdAndUser({ id, userId });
  if (!deleted) {
    const error = new Error('Deadline not found');
    error.status = 404;
    throw error;
  }
  return { id: deleted.id, message: 'Deadline deleted successfully' };
}

async function getRankedNext(userId, options = {}) {
  const activeDeadlines = await deadlineRepository.findAllByUser({
    userId,
    status: 'active',
  });

  let bufferHours = options.bufferHours;
  if (bufferHours === undefined) {
    const prefs = await userRepository.findPreferencesById(userId);
    bufferHours =
      prefs && prefs.startByBufferHours !== undefined
        ? prefs.startByBufferHours
        : prioritizationService.DEFAULT_BUFFER_HOURS;
  }

  return prioritizationService.rankDeadlines(activeDeadlines, {
    ...options,
    bufferHours,
  });
}

module.exports = {
  createDeadline,
  getDeadlines,
  getDeadlineById,
  updateDeadline,
  deleteDeadline,
  getRankedNext,
};
