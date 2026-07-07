const express = require('express')
const router = express.Router()

const orderController = require('../controllers/orderController')
const auth = require('../middleware/authMiddleware')

// Create Order
router.post('/create', auth, orderController.createOrder)

// My Orders
router.get('/', auth, orderController.getOrders)

// Order Details
router.get('/:id', auth, orderController.getOrderDetails)

module.exports = router
