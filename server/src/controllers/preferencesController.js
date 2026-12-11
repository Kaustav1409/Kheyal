const preferencesService = require('../services/preferencesService');

async function getPreferences(req, res, next) {
  try {
    const preferences = await preferencesService.getPreferences(req.user.id);
    return res.status(200).json(preferences);
  } catch (err) {
    next(err);
  }
}

async function updatePreferences(req, res, next) {
  try {
    const updated = await preferencesService.updatePreferences(req.user.id, req.body);
    return res.status(200).json(updated);
  } catch (err) {
    next(err);
  }
}

module.exports = {
  getPreferences,
  updatePreferences,
};
