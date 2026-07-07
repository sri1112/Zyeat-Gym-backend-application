const express = require('express')

const router = express.Router()

const auth = require('../middleware/authMiddleware')

const subscriptionController = require('../controllers/subscriptionController')

router.get('/', auth, subscriptionController.getSubscriptions)

router.get('/active', auth, subscriptionController.getActiveSubscription)

router.get('/today', auth, subscriptionController.getTodayMeals)

router.get('/upcoming', auth, subscriptionController.getUpcomingMeals)

router.get('/history', auth, subscriptionController.getMealHistory)

router.patch('/consume', auth, subscriptionController.consumeMeal)

router.patch('/skip', auth, subscriptionController.skipMeal)

module.exports = router
