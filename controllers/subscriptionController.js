const SubscriptionModel = require('../models/subscriptionModel')

exports.getActiveSubscription = async (req, res) => {
  try {
    const subscription = await SubscriptionModel.getActiveSubscription(
      req.user.user_id
    )

    return res.json({
      success: true,
      data: subscription
    })
  } catch (error) {
    console.error('Get Active Subscription Error:', error)

    return res.status(500).json({
      success: false,
      message: error.message
    })
  }
}

exports.getSubscriptions = async (req, res) => {
  try {
    const subscriptions = await SubscriptionModel.getSubscriptions(
      req.user.user_id
    )

    return res.json({
      success: true,
      data: subscriptions
    })
  } catch (error) {
    console.error('Get Subscriptions Error:', error)

    return res.status(500).json({
      success: false,
      message: error.message
    })
  }
}

exports.getTodayMeals = async (req, res) => {
  try {
    const meals = await SubscriptionModel.getTodayMeals(req.user.user_id)

    return res.json({
      success: true,
      data: meals
    })
  } catch (error) {
    console.error('Today Meals Error:', error)

    return res.status(500).json({
      success: false,
      message: error.message
    })
  }
}

exports.getUpcomingMeals = async (req, res) => {
  try {
    const meals = await SubscriptionModel.getUpcomingMeals(req.user.user_id)

    return res.json({
      success: true,
      data: meals
    })
  } catch (error) {
    console.error('Upcoming Meals Error:', error)

    return res.status(500).json({
      success: false,
      message: error.message
    })
  }
}

exports.getMealHistory = async (req, res) => {
  try {
    const meals = await SubscriptionModel.getMealHistory(req.user.user_id)

    return res.json({
      success: true,
      data: meals
    })
  } catch (error) {
    console.error('Meal History Error:', error)

    return res.status(500).json({
      success: false,
      message: error.message
    })
  }
}

exports.consumeMeal = async (req, res) => {
  try {
    const { mapping_id } = req.body

    if (!mapping_id) {
      return res.status(400).json({
        success: false,
        message: 'mapping_id is required'
      })
    }

    await SubscriptionModel.consumeMeal(mapping_id, req.user.user_id)

    return res.json({
      success: true,
      message: 'Meal consumed successfully'
    })
  } catch (error) {
    console.error('Consume Meal Error:', error)

    return res.status(400).json({
      success: false,
      message: error.message
    })
  }
}

exports.skipMeal = async (req, res) => {
  try {
    const { mapping_id } = req.body

    if (!mapping_id) {
      return res.status(400).json({
        success: false,
        message: 'mapping_id is required'
      })
    }

    const result = await SubscriptionModel.skipMeal(
      mapping_id,
      req.user.user_id
    )

    return res.json({
      success: true,
      message: 'Meal skipped and moved to next date',
      data: result
    })
  } catch (error) {
    console.error('Skip Meal Error:', error)

    return res.status(400).json({
      success: false,
      message: error.message
    })
  }
}
