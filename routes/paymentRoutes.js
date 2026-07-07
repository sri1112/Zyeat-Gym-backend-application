const express = require('express')
const router = express.Router()

const paymentController = require('../controllers/paymentController')
const auth = require('../middleware/authMiddleware')

// Create Payment
router.post('/create', auth, paymentController.createPayment)

// Payment Success
router.post('/success', auth, paymentController.paymentSuccess)

// Payment Failed
router.post('/failure', auth, paymentController.paymentFailed)

// My Payments
router.get('/', auth, paymentController.getPayments)

// Payment Details
router.get('/:id', auth, paymentController.getPaymentById)

module.exports = router
