const express = require('express');
const router = express.Router();

const authRoutes = require('./authRoutes');
const appRoutes = require('./appRoutes');
const deployRoutes = require('./deployRoutes');
const monitorRoutes = require('./monitorRoutes');
const alertRoutes = require('./alertRoutes');

router.use('/auth', authRoutes);
router.use('/apps', appRoutes);
router.use('/deploy', deployRoutes);
router.use('/monitor', monitorRoutes);
router.use('/alerts', alertRoutes);

module.exports = router;
