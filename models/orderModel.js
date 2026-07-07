const db = require('../config/db')

class OrderModel {
  /**
   * Generate Order Number
   */
  static generateOrderNumber () {
    const now = new Date()

    const yyyy = now.getFullYear()

    const mm = String(now.getMonth() + 1).padStart(2, '0')

    const dd = String(now.getDate()).padStart(2, '0')

    const random = Math.floor(1000 + Math.random() * 9000)

    return `ZYEAT${yyyy}${mm}${dd}${random}`
  }

  /**
   * Get Active Cart
   */
  static async getActiveCart (userId) {
    const [rows] = await db.query(
      `SELECT *
       FROM cart
       WHERE user_id=?
       AND status='ACTIVE'
       LIMIT 1`,
      [userId]
    )

    return rows[0]
  }

  /**
   * Cart Products
   */
  static async getCartItems (cartId) {
    const [rows] = await db.query(
      `SELECT
          cpm.*,
          p.product_name,
          p.image
       FROM cart_product_mapping cpm

       INNER JOIN products p
       ON p.product_id=cpm.product_id

       WHERE cpm.cart_id=?`,
      [cartId]
    )

    return rows
  }

  /**
   * Cart Total
   */
  static async getCartSummary (cartId) {
    const [rows] = await db.query(
      `SELECT

        IFNULL(SUM(total_amount),0) subtotal

       FROM cart_product_mapping

       WHERE cart_id=?`,
      [cartId]
    )

    return rows[0]
  }

  /**
   * Create Order
   */
  static async createOrder (userId, planId) {
    const connection = await db.getConnection()

    try {
      await connection.beginTransaction()

      console.log('MODEL USER ID:', userId)
      console.log('MODEL PLAN ID:', planId)

      if (!planId || Number(planId) <= 0) {
        throw new Error('Invalid plan ID')
      }

      // Lock active cart
      const [cartRows] = await connection.query(
        `SELECT *
       FROM cart
       WHERE user_id = ?
         AND status = 'ACTIVE'
       LIMIT 1
       FOR UPDATE`,
        [userId]
      )

      if (cartRows.length === 0) {
        throw new Error('Active cart not found')
      }

      const cart = cartRows[0]

      // Get only products belonging to selected plan
      const [itemRows] = await connection.query(
        `SELECT *
       FROM cart_product_mapping
       WHERE cart_id = ?
         AND plan_id = ?
       ORDER BY selected_date ASC`,
        [cart.cart_id, planId]
      )

      if (itemRows.length === 0) {
        throw new Error('No products found for selected plan')
      }

      // Calculate subtotal only for this plan
      const subtotal = itemRows.reduce(
        (sum, item) => sum + Number(item.total_amount || 0),
        0
      )

      if (subtotal <= 0) {
        throw new Error('Invalid cart total')
      }

      const discount = 0
      const gst = 0
      const deliveryCharge = 0

      const grandTotal = subtotal - discount + gst + deliveryCharge

      const orderNumber = this.generateOrderNumber()

      // Create order
      const [orderResult] = await connection.query(
        `INSERT INTO orders
      (
        order_number,
        user_id,
        cart_id,
        plan_id,
        subtotal,
        discount,
        gst,
        delivery_charge,
        grand_total,
        status,
        created_at,
        created_on
      )
      VALUES
      (
        ?, ?, ?, ?, ?, ?, ?, ?, ?,
        'PENDING',
        NOW(),
        ?
      )`,
        [
          orderNumber,
          userId,
          cart.cart_id,
          planId,
          subtotal,
          discount,
          gst,
          deliveryCharge,
          grandTotal,
          userId
        ]
      )

      // Mark cart as ordered
      await connection.query(
        `UPDATE cart
       SET
         status = 'ORDERED',
         updated_at = NOW(),
         updated_on = ?
       WHERE cart_id = ?`,
        [userId, cart.cart_id]
      )

      await connection.commit()

      return {
        order_id: orderResult.insertId,
        order_number: orderNumber,
        cart_id: cart.cart_id,
        plan_id: planId,
        subtotal,
        grand_total: grandTotal,
        status: 'PENDING'
      }
    } catch (err) {
      await connection.rollback()

      console.error('ORDER MODEL ERROR:', err)

      throw err
    } finally {
      connection.release()
    }
  }

  /**
   * My Orders
   */
  static async getOrders (userId) {
    const [rows] = await db.query(
      `SELECT *

      FROM orders

      WHERE user_id=?

      ORDER BY order_id DESC`,
      [userId]
    )

    return rows
  }

  /**
   * Order Details
   */
  static async getOrderDetails (orderId, userId) {
    const [rows] = await db.query(
      `SELECT *

      FROM orders

      WHERE

      order_id=?

      AND

      user_id=?`,
      [orderId, userId]
    )

    return rows[0]
  }
  /**
   * Get User By Order
   */
  static async getUser (orderId) {
    const [rows] = await db.query(
      `SELECT u.*
         FROM users u
         INNER JOIN orders o
         ON o.user_id=u.user_id
         WHERE o.order_id=?`,
      [orderId]
    )

    return rows[0]
  }
}

module.exports = OrderModel
