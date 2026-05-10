const express = require('express');
const router = express.Router();
const monitorController = require('../controllers/monitorController');
const { protect } = require('../middleware/auth');

router.use(protect);

router.get('/summary', monitorController.getDashboardSummary);
router.get('/cluster-metrics', monitorController.getClusterMetrics);
router.get('/nodes', monitorController.getNodes);
router.get('/namespaces/:namespace/pods', monitorController.getPods);
router.get('/namespaces/:namespace/services', monitorController.getServices);
router.get('/app/:appId/metrics', monitorController.getAppMetrics);
router.get('/app/:appId/logs', monitorController.getLogs);

module.exports = router;
