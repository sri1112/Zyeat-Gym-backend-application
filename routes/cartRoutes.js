const express = require('express')
const router = express.Router()

const cartController = require('../controllers/cartController')
const auth = require('../middleware/authMiddleware')

router.post('/create', auth, cartController.createCart)

router.get('/', auth, cartController.getCart)

router.post('/add-product', auth, cartController.addProduct)

router.put('/update-product', auth, cartController.updateProduct)

router.delete('/remove-product/:mappingId', auth, cartController.removeProduct)

router.delete('/clear', auth, cartController.clearCart)

module.exports = router
