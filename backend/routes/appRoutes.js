const express = require('express');
const router = express.Router();
const appController = require('../controllers/appController');
const { protect } = require('../middleware/auth');

router.use(protect);

router.route('/')
  .post(appController.createApp)
  .get(appController.getApps);

router.route('/:id')
  .get(appController.getApp)
  .put(appController.updateApp)
  .delete(appController.deleteApp);

module.exports = router;
