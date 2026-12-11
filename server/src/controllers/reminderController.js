const reminderFeedService = require('../services/reminderFeedService');

async function list(req, res, next) {
  try {
    const { limit, unreadOnly } = req.query;
    const feed = await reminderFeedService.getRemindersFeed(req.user.id, {
      limit,
      unreadOnly,
    });
    return res.status(200).json(feed);
  } catch (err) {
    next(err);
  }
}

async function markOpened(req, res, next) {
  try {
    const reminder = await reminderFeedService.markReminderOpened(req.user.id, req.params.id);
    return res.status(200).json({ reminder });
  } catch (err) {
    next(err);
  }
}

module.exports = {
  list,
  markOpened,
};
