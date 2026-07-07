const db = require('../config/db')

class ReportModel {
  /**
   * Dashboard Summary
   */
  static async getDashboardSummary () {
    const [[users]] = await db.query(`
            SELECT COUNT(*) AS total_users
            FROM users
            WHERE status = 1
        `)

    const [[products]] = await db.query(`
            SELECT COUNT(*) AS total_products
            FROM products
            WHERE status='active'
        `)

    const [[subscriptions]] = await db.query(`
            SELECT COUNT(*) AS active_subscriptions
            FROM subscriptions
            WHERE status='ACTIVE'
        `)

    const [[orders]] = await db.query(`
            SELECT COUNT(*) AS today_orders
            FROM orders
            WHERE DATE(created_at)=CURDATE()
        `)

    const [[revenue]] = await db.query(`
            SELECT
                IFNULL(SUM(grand_total),0) AS today_revenue
            FROM orders
            WHERE DATE(created_at)=CURDATE()
            AND status='CONFIRMED'
        `)

    const [[pendingMeals]] = await db.query(`
            SELECT COUNT(*) AS pending_meals
            FROM subscription_product_mapping
            WHERE
            DATE(delivery_date)=CURDATE()
            AND status='PENDING'
        `)

    const [[consumedMeals]] = await db.query(`
            SELECT COUNT(*) AS consumed_meals
            FROM subscription_product_mapping
            WHERE
            DATE(delivery_date)=CURDATE()
            AND status='CONSUMED'
        `)

    const [[missedMeals]] = await db.query(`
            SELECT COUNT(*) AS missed_meals
            FROM subscription_product_mapping
            WHERE status='MISSED'
        `)

    return {
      total_users: users.total_users,

      total_products: products.total_products,

      active_subscriptions: subscriptions.active_subscriptions,

      today_orders: orders.today_orders,

      today_revenue: revenue.today_revenue,

      pending_meals: pendingMeals.pending_meals,

      consumed_meals: consumedMeals.consumed_meals,

      missed_meals: missedMeals.missed_meals
    }
  }

  /**
   * Revenue Report
   */
  static async getRevenueReport (fromDate, toDate) {
    const [rows] = await db.query(
      `
            SELECT

                DATE(created_at) AS report_date,

                COUNT(*) AS total_orders,

                SUM(grand_total) AS total_revenue

            FROM orders

            WHERE

            status='CONFIRMED'

            AND DATE(created_at)

            BETWEEN ? AND ?

            GROUP BY DATE(created_at)

            ORDER BY report_date DESC
            `,
      [fromDate, toDate]
    )

    return rows
  }

  /**
   * Subscription Report
   */
  static async getSubscriptionReport () {
    const [rows] = await db.query(`
            SELECT

                status,

                COUNT(*) AS total

            FROM subscriptions

            GROUP BY status
        `)

    return rows
  }

  /**
   * Today's Deliveries
   */
  static async getTodayDeliveries () {
    const [rows] = await db.query(`
            SELECT

                u.name,

                u.mobile,

                p.product_name,

                spm.period,

                spm.delivery_date,

                spm.status

            FROM subscription_product_mapping spm

            INNER JOIN subscriptions s
            ON s.subscription_id=spm.subscription_id

            INNER JOIN users u
            ON u.user_id=s.user_id

            INNER JOIN products p
            ON p.product_id=spm.product_id

            WHERE

            DATE(spm.delivery_date)=CURDATE()

            ORDER BY

            u.name
        `)

    return rows
  }

  /**
   * Missed Meals
   */
  static async getMissedMeals () {
    const [rows] = await db.query(`
            SELECT

                u.name,

                p.product_name,

                spm.delivery_date,

                spm.period

            FROM subscription_product_mapping spm

            INNER JOIN subscriptions s
            ON s.subscription_id=spm.subscription_id

            INNER JOIN users u
            ON u.user_id=s.user_id

            INNER JOIN products p
            ON p.product_id=spm.product_id

            WHERE

            spm.status='MISSED'

            ORDER BY

            spm.delivery_date DESC
        `)

    return rows
  }
}

module.exports = ReportModel
