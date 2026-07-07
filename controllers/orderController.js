const OrderModel = require('../models/orderModel')

/**
 * CREATE ORDER
 */
exports.createOrder = async (req, res) => {
  try {
    const userId = req.user.user_id

    // Must match frontend request body: { plan_id: 1 }
    const { plan_id } = req.body

    console.log('CREATE ORDER BODY:', req.body)
    console.log('PLAN ID:', plan_id)
    console.log('ORDER MODEL USER ID:', userId)
    console.log('ORDER MODEL PLAN ID:', plan_id)

    if (!plan_id || Number(plan_id) <= 0) {
      return res.status(400).json({
        success: false,
        message: 'Invalid plan ID'
      })
    }

    const order = await OrderModel.createOrder(userId, Number(plan_id))

    return res.status(201).json({
      success: true,
      message: 'Order created successfully',
      data: order
    })
  } catch (error) {
    console.error('Create Order Error:', error)

    return res.status(500).json({
      success: false,
      message: error.message || 'Failed to create order'
    })
  }
}

/**
 * MY ORDERS
 */
exports.getOrders = async (req, res) => {
  try {
    const userId = req.user.user_id

    const orders = await OrderModel.getOrders(userId)

    return res.json({
      success: true,
      data: orders
    })
  } catch (err) {
    console.error(err)

    return res.status(500).json({
      success: false,
      message: 'Unable to fetch orders'
    })
  }
}

/**
 * ORDER DETAILS
 */
exports.getOrderDetails = async (req, res) => {
  try {
    const userId = req.user.user_id

    const orderId = req.params.id

    const order = await OrderModel.getOrderDetails(orderId, userId)

    if (!order) {
      return res.status(404).json({
        success: false,
        message: 'Order not found'
      })
    }

    return res.json({
      success: true,
      data: order
    })
  } catch (err) {
    console.error(err)

    return res.status(500).json({
      success: false,
      message: 'Unable to fetch order details'
    })
  }
}
