const reminderRepository = require('../repositories/reminderRepository');
const { formatNotification } = require('../jobs/reminderWorker');

async function getRemindersFeed(userId, { limit = 50, unreadOnly = false } = {}) {
  const { rows, unreadCount } = await reminderRepository.findFeedByUser(userId, {
    limit,
    unreadOnly,
  });

  const reminders = rows.map((row) => {
    const copy = formatNotification(
      { kind: row.kind, deadline_id: row.deadlineId },
      {
        id: row.deadlineId,
        title: row.deadlineTitle,
        effort_hours: row.deadlineEffortHours,
      }
    );

    return {
      id: row.id,
      deadlineId: row.deadlineId,
      kind: row.kind,
      status: row.status,
      sendAt: row.sendAt,
      sentAt: row.sentAt,
      openedAt: row.openedAt,
      title: copy.title,
      body: copy.body,
      deadline: {
        id: row.deadlineId,
        title: row.deadlineTitle,
        subject: row.deadlineSubject || null,
        dueAt: row.deadlineDueAt,
        hasDueTime: row.deadlineHasDueTime,
        status: row.deadlineStatus,
      },
    };
  });

  return {
    reminders,
    unreadCount,
  };
}

async function markReminderOpened(userId, reminderId) {
  const updated = await reminderRepository.markOpenedByIdAndUser({
    id: reminderId,
    userId,
  });
  if (!updated) {
    const error = new Error('Reminder not found');
    error.status = 404;
    throw error;
  }
  return updated;
}

module.exports = {
  getRemindersFeed,
  markReminderOpened,
};
