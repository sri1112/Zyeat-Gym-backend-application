const PlanModel = require('../models/planModel')

exports.getPlans = async (req, res) => {
  try {
    const plans = await PlanModel.getAllPlans()

    res.json({
      success: true,
      plans
    })
  } catch (err) {
    console.error(err)

    res.status(500).json({
      success: false,
      message: 'Failed to fetch plans'
    })
  }
}

exports.getPlanDetails = async (req, res) => {
  try {
    const plan = await PlanModel.getPlanById(req.params.id)

    if (!plan) {
      return res.status(404).json({
        success: false,
        message: 'Plan not found'
      })
    }

    res.json({
      success: true,
      plan
    })
  } catch (err) {
    console.error(err)

    res.status(500).json({
      success: false,
      message: 'Failed to fetch plan'
    })
  }
}
