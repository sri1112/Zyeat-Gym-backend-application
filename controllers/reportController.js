const ReportModel = require('../models/reportModel')

/**
 * Dashboard Summary
 */
exports.getDashboardSummary = async (req, res) => {
  try {
    const data = await ReportModel.getDashboardSummary()

    return res.json({
      success: true,
      data
    })
  } catch (err) {
    console.error('Dashboard Report Error:', err)

    return res.status(500).json({
      success: false,
      message: err.message
    })
  }
}

/**
 * Revenue Report
 */
exports.getRevenueReport = async (req, res) => {
  try {
    const { from, to } = req.query

    if (!from || !to) {
      return res.status(400).json({
        success: false,
        message: 'from and to dates are required'
      })
    }

    const data = await ReportModel.getRevenueReport(from, to)

    return res.json({
      success: true,
      data
    })
  } catch (err) {
    console.error('Revenue Report Error:', err)

    return res.status(500).json({
      success: false,
      message: err.message
    })
  }
}

/**
 * Subscription Report
 */
exports.getSubscriptionReport = async (req, res) => {
  try {
    const data = await ReportModel.getSubscriptionReport()

    return res.json({
      success: true,
      data
    })
  } catch (err) {
    console.error('Subscription Report Error:', err)

    return res.status(500).json({
      success: false,
      message: err.message
    })
  }
}

/**
 * Today's Deliveries
 */
exports.getTodayDeliveries = async (req, res) => {
  try {
    const data = await ReportModel.getTodayDeliveries()

    return res.json({
      success: true,
      data
    })
  } catch (err) {
    console.error("Today's Delivery Report Error:", err)

    return res.status(500).json({
      success: false,
      message: err.message
    })
  }
}

/**
 * Missed Meals Report
 */
exports.getMissedMeals = async (req, res) => {
  try {
    const data = await ReportModel.getMissedMeals()

    return res.json({
      success: true,
      data
    })
  } catch (err) {
    console.error('Missed Meals Report Error:', err)

    return res.status(500).json({
      success: false,
      message: err.message
    })
  }
}
