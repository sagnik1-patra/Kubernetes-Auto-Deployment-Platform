const express = require('express');
const router = express.Router();
const alertController = require('../controllers/alertController');
const { protect, adminOnly } = require('../middleware/auth');

router.use(protect);

router.post('/', alertController.configureAlert);
router.get('/', alertController.getAlerts);
router.put('/:id/resolve', alertController.resolveAlert);

module.exports = router;
