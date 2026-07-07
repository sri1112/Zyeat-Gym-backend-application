const PaymentModel = require('../models/paymentModel')

/**
 * CREATE PAYMENT
 */
exports.createPayment = async (req, res) => {
  try {
    const userId = req.user.user_id

    const { order_id, payment_gateway, payment_method } = req.body

    if (!order_id || !payment_gateway || !payment_method) {
      return res.status(400).json({
        success: false,
        message: 'order_id, payment_gateway and payment_method are required'
      })
    }

    const payment = await PaymentModel.createPayment(
      order_id,
      payment_gateway,
      payment_method,
      userId
    )

    return res.status(201).json({
      success: true,
      message: 'Payment initiated successfully',
      data: payment
    })
  } catch (err) {
    console.error('Create Payment Error:', err)

    return res.status(400).json({
      success: false,
      message: err.message || 'Failed to create payment'
    })
  }
}

/**
 * PAYMENT SUCCESS
 */
exports.paymentSuccess = async (req, res) => {
  try {
    const { payment_id, transaction_id, payment_gateway } = req.body

    if (!payment_id || !transaction_id || !payment_gateway) {
      return res.status(400).json({
        success: false,
        message: 'Missing required fields'
      })
    }

    const result = await PaymentModel.paymentSuccess(
      payment_id,
      transaction_id,
      payment_gateway
    )

    return res.json({
      success: true,
      message: 'Payment completed and subscription activated successfully',

      data: {
        order_id: result.order_id,
        subscription_id: result.subscription_id
      }
    })
  } catch (error) {
    console.error('Payment Success Error:', error)

    return res.status(500).json({
      success: false,
      message: error.message || 'Payment processing failed'
    })
  }
}

/**
 * PAYMENT FAILED
 */
exports.paymentFailed = async (req, res) => {
  try {
    const userId = req.user.user_id

    const { payment_id, transaction_id } = req.body

    if (!payment_id || !transaction_id) {
      return res.status(400).json({
        success: false,
        message: 'payment_id and transaction_id are required'
      })
    }

    await PaymentModel.paymentFailed(payment_id, transaction_id, userId)

    return res.json({
      success: true,
      message: 'Payment marked as failed'
    })
  } catch (err) {
    console.error('Payment Failed Error:', err)

    return res.status(400).json({
      success: false,
      message: err.message || 'Failed to update payment'
    })
  }
}

/**
 * MY PAYMENTS
 */
exports.getPayments = async (req, res) => {
  try {
    const userId = req.user.user_id

    const payments = await PaymentModel.getPayments(userId)

    return res.json({
      success: true,
      data: payments
    })
  } catch (err) {
    console.error('Get Payments Error:', err)

    return res.status(500).json({
      success: false,
      message: err.message || 'Unable to fetch payments'
    })
  }
}

/**
 * PAYMENT DETAILS
 */
exports.getPaymentById = async (req, res) => {
  try {
    const userId = req.user.user_id

    const payment = await PaymentModel.getPaymentById(req.params.id, userId)

    if (!payment) {
      return res.status(404).json({
        success: false,
        message: 'Payment not found'
      })
    }

    return res.json({
      success: true,
      data: payment
    })
  } catch (err) {
    console.error('Get Payment Error:', err)

    return res.status(500).json({
      success: false,
      message: err.message || 'Unable to fetch payment'
    })
  }
}
