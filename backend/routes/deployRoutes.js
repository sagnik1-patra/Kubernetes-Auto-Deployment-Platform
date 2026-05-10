const express = require('express');
const router = express.Router();
const deployController = require('../controllers/deployController');
const { protect } = require('../middleware/auth');

router.use(protect);

router.get('/', deployController.getDeployments);
router.get('/:id', deployController.getDeployment);
router.post('/trigger/:appId', deployController.triggerDeploy);
router.post('/rollback/:deploymentId', deployController.rollback);

module.exports = router;
