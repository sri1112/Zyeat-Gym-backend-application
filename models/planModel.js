const db = require('../config/db')

class PlanModel {
  static async getAllPlans () {
    const [rows] = await db.query(`
    SELECT
      plan_id,
      plan_name,
      total_days AS duration,
      price,
      description
    FROM plans
    WHERE status='ACTIVE'
    ORDER BY total_days ASC
  `)

    return rows
  }

  static async getPlanById (planId) {
    const [rows] = await db.query(
      `SELECT
          plan_id,
          plan_name,
          total_days AS duration,
          price,
          description
       FROM plans
       WHERE plan_id=?
       AND status='ACTIVE'`,
      [planId]
    )

    return rows[0]
  }
}

module.exports = PlanModel
