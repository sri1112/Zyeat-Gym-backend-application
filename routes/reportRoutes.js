const express = require('express')
const router = express.Router()

const auth = require('../middleware/authMiddleware')
const reportController = require('../controllers/reportController')

/**
 * Dashboard Summary
 */
router.get('/dashboard', auth, reportController.getDashboardSummary)

/**
 * Revenue Report
 */
router.get('/revenue', auth, reportController.getRevenueReport)

/**
 * Subscription Report
 */
router.get('/subscriptions', auth, reportController.getSubscriptionReport)

/**
 * Today's Deliveries
 */
router.get('/today-deliveries', auth, reportController.getTodayDeliveries)

/**
 * Missed Meals Report
 */
router.get('/missed-meals', auth, reportController.getMissedMeals)

module.exports = router
