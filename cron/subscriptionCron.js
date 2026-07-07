const cron = require('node-cron')
const SubscriptionModel = require('../models/subscriptionModel')

cron.schedule('5 0 * * *', async () => {
  console.log('Running Subscription Auto Extension...')

  try {
    await SubscriptionModel.processMissedMeals()

    console.log('Subscription Cron Completed')
  } catch (err) {
    console.log(err)
  }
})
