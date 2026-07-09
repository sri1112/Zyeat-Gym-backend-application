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
    // 1. Get main order details
    const [orderRows] = await db.query(
      `
    SELECT
      o.order_id,
      o.order_number,
      o.user_id,
      o.cart_id,
      o.plan_id,
      o.subtotal,
      o.discount,
      o.gst,
      o.delivery_charge,
      o.grand_total,
      o.status,
      o.created_at,
      o.created_on,
      o.updated_at,
      o.updated_on,

      pl.plan_name

    FROM orders AS o

    LEFT JOIN plans AS pl
      ON pl.plan_id = o.plan_id

    WHERE o.order_id = ?
      AND o.user_id = ?

    LIMIT 1
    `,
      [orderId, userId]
    )

    if (orderRows.length === 0) {
      return null
    }

    const order = orderRows[0]

    // 2. Get all products belonging to this order
    const [productRows] = await db.query(
      `
    SELECT
      cpm.mapping_id,
      cpm.cart_id,
      cpm.product_id,
      cpm.plan_id,
      cpm.selected_date,
      cpm.period,
      cpm.quantity,
      cpm.unit_price,
      cpm.total_amount,
      cpm.status AS cart_product_status,

      p.product_name,
      p.product_unit,
      p.image,
      p.product_category,
      p.description,
      p.selling_price

    FROM cart_product_mapping AS cpm

    INNER JOIN products AS p
      ON p.product_id = cpm.product_id

    WHERE cpm.cart_id = ?

    ORDER BY
      cpm.selected_date ASC,
      cpm.period ASC,
      cpm.mapping_id ASC
    `,
      [order.cart_id]
    )

    return {
      ...order,
      products: productRows,
      total_items: productRows.length
    }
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

  static async reorderOrder (orderId, userId) {
    const connection = await db.getConnection()

    try {
      await connection.beginTransaction()

      // 1. Get old order
      const [orders] = await connection.query(
        `
      SELECT
        order_id,
        order_number,
        user_id,
        cart_id,
        plan_id,
        status
      FROM orders
      WHERE order_id = ?
        AND user_id = ?
      LIMIT 1
      `,
        [orderId, userId]
      )

      if (!orders.length) {
        const error = new Error('Order not found')
        error.statusCode = 404
        throw error
      }

      const oldOrder = orders[0]

      // 2. Check order status
      if (
        !['COMPLETED', 'CONFIRMED'].includes(
          String(oldOrder.status).toUpperCase()
        )
      ) {
        const error = new Error('This order cannot be reordered')
        error.statusCode = 400
        throw error
      }

      // 3. Get old products
      const [oldProducts] = await connection.query(
        `
      SELECT
        product_id,
        plan_id,
        selected_date,
        period,
        quantity,
        unit_price,
        total_amount
      FROM cart_product_mapping
      WHERE cart_id = ?
        AND status = 'ACTIVE'
      ORDER BY selected_date ASC
      `,
        [oldOrder.cart_id]
      )

      if (!oldProducts.length) {
        const error = new Error('No products found in this order')
        error.statusCode = 400
        throw error
      }

      // 4. Deactivate existing active cart
      await connection.query(
        `
      UPDATE cart
      SET status = 'INACTIVE',
          updated_at = NOW(),
          updated_on = ?
      WHERE user_id = ?
        AND status = 'ACTIVE'
      `,
        [userId, userId]
      )

      // 5. Create new active cart
      const [cartResult] = await connection.query(
        `
      INSERT INTO cart (
        user_id,
        plan_id,
        status,
        created_at,
        created_on
      )
      VALUES (?, ?, 'ACTIVE', NOW(), ?)
      `,
        [userId, oldOrder.plan_id, userId]
      )

      const newCartId = cartResult.insertId

      // 6. Copy old products into new cart
      for (const product of oldProducts) {
        await connection.query(
          `
        INSERT INTO cart_product_mapping (
          cart_id,
          product_id,
          plan_id,
          selected_date,
          period,
          quantity,
          unit_price,
          total_amount,
          status,
          created_at,
          created_on
        )
        VALUES (?, ?, ?, ?, ?, ?, ?, ?, 'ACTIVE', NOW(), ?)
        `,
          [
            newCartId,
            product.product_id,
            product.plan_id,
            product.selected_date,
            product.period,
            product.quantity,
            product.unit_price,
            product.total_amount,
            userId
          ]
        )
      }

      await connection.commit()

      return {
        cart_id: newCartId,
        plan_id: oldOrder.plan_id,
        order_number: oldOrder.order_number,
        total_items: oldProducts.length
      }
    } catch (error) {
      await connection.rollback()
      throw error
    } finally {
      connection.release()
    }
  }
}

module.exports = OrderModel
