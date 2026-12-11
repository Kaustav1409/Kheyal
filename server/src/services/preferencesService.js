const { pool } = require('../config/db');
const userRepository = require('../repositories/userRepository');
const reminderScheduleService = require('./reminderScheduleService');

async function getPreferences(userId) {
  const preferences = await userRepository.findPreferencesById(userId);
  if (!preferences) {
    const error = new Error('User not found');
    error.status = 404;
    throw error;
  }
  return preferences;
}

async function updatePreferences(userId, fields) {
  const client = await pool.connect();
  try {
    await client.query('BEGIN');

    // Step 1: Lock the user's row FOR UPDATE and read previous preferences
    const previous = await userRepository.lockAndGetPreferencesById(userId, client);
    if (!previous) {
      await client.query('ROLLBACK');
      const error = new Error('User not found');
      error.status = 404;
      throw error;
    }

    // Step 2: Update preferences inside the same transaction
    const updated = await userRepository.updatePreferences(userId, fields, client);

    const scheduleChanged =
      previous.timezone !== updated.timezone ||
      previous.quietHoursStart !== updated.quietHoursStart ||
      previous.quietHoursEnd !== updated.quietHoursEnd;

    // Steps 3-6: Only reschedule when a scheduling preference actually changed
    if (scheduleChanged) {
      await reminderScheduleService.reschedulePendingForUser(
        userId,
        {
          timezone: updated.timezone,
          quietHoursStart: updated.quietHoursStart,
          quietHoursEnd: updated.quietHoursEnd,
        },
        { client }
      );
    }

    // Step 7: Commit atomically
    await client.query('COMMIT');
    return updated;
  } catch (err) {
    try {
      await client.query('ROLLBACK');
    } catch {
      // Ignore rollback errors if connection already closed
    }
    throw err;
  } finally {
    client.release();
  }
}

module.exports = {
  getPreferences,
  updatePreferences,
};
