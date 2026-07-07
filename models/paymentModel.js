const db = require('../config/db')

class PaymentModel {
  /**
   * Generate Subscription Number
   */
  static generateSubscriptionNumber () {
    const now = new Date()

    const yyyy = now.getFullYear()
    const mm = String(now.getMonth() + 1).padStart(2, '0')
    const dd = String(now.getDate()).padStart(2, '0')

    const random = Math.floor(100000 + Math.random() * 900000)

    return `ZYSUB${yyyy}${mm}${dd}${random}`
  }

  /**
   * GET PAYMENT BY ORDER ID
   */
  static async getPaymentByOrderId (orderId) {
    const [rows] = await db.query(
      `SELECT *
       FROM payments
       WHERE order_id = ?
       ORDER BY payment_id DESC
       LIMIT 1`,
      [orderId]
    )

    return rows[0]
  }

  /**
   * GET PAYMENT BY ID
   *
   * Also verifies payment belongs to user.
   */
  static async getPaymentById (paymentId, userId) {
    const [rows] = await db.query(
      `SELECT
          p.*,
          o.order_number,
          o.plan_id,
          o.cart_id,
          o.status AS order_status
       FROM payments p

       INNER JOIN orders o
         ON o.order_id = p.order_id

       WHERE p.payment_id = ?
         AND o.user_id = ?

       LIMIT 1`,
      [paymentId, userId]
    )

    return rows[0]
  }

  /**
   * GET ORDER
   */
  static async getOrder (orderId, userId) {
    const [rows] = await db.query(
      `SELECT *
       FROM orders
       WHERE order_id = ?
         AND user_id = ?
       LIMIT 1`,
      [orderId, userId]
    )

    return rows[0]
  }

  /**
   * CREATE / INITIATE PAYMENT
   */
  static async createPayment (orderId, paymentGateway, paymentMethod, userId) {
    const order = await this.getOrder(orderId, userId)

    if (!order) {
      throw new Error('Order not found')
    }

    if (!order.plan_id || Number(order.plan_id) <= 0) {
      throw new Error('Order does not contain a valid plan')
    }

    if (order.status === 'CONFIRMED') {
      throw new Error('This order is already paid')
    }

    const existingPayment = await this.getPaymentByOrderId(orderId)

    /*
     * If payment already succeeded,
     * do not reset it.
     */
    if (existingPayment && existingPayment.payment_status === 'SUCCESS') {
      return {
        payment_id: existingPayment.payment_id,
        order_id: Number(orderId),
        amount: Number(existingPayment.amount),
        payment_status: 'SUCCESS'
      }
    }

    /*
     * Reuse existing pending payment.
     */
    if (existingPayment) {
      await db.query(
        `UPDATE payments
         SET
           payment_gateway = ?,
           payment_method = ?,
           amount = ?,
           payment_status = 'PENDING',
           updated_at = NOW(),
           updated_on = ?
         WHERE payment_id = ?`,
        [
          paymentGateway,
          paymentMethod,
          order.grand_total,
          userId,
          existingPayment.payment_id
        ]
      )

      return {
        payment_id: existingPayment.payment_id,
        order_id: Number(orderId),
        amount: Number(order.grand_total),
        payment_status: 'PENDING'
      }
    }

    /*
     * Create new payment.
     */
    const [result] = await db.query(
      `INSERT INTO payments
      (
        order_id,
        transaction_id,
        payment_gateway,
        payment_method,
        amount,
        payment_status,
        created_at,
        created_on
      )
      VALUES
      (
        ?,
        NULL,
        ?,
        ?,
        ?,
        'PENDING',
        NOW(),
        ?
      )`,
      [orderId, paymentGateway, paymentMethod, order.grand_total, userId]
    )

    return {
      payment_id: result.insertId,
      order_id: Number(orderId),
      amount: Number(order.grand_total),
      payment_status: 'PENDING'
    }
  }
  /**
   * PAYMENT SUCCESS
   *
   * Flow:
   * 1. Lock payment
   * 2. Mark payment SUCCESS
   * 3. Mark order CONFIRMED
   * 4. Get ordered cart
   * 5. Get all date-wise cart products
   * 6. Create one subscription
   * 7. Copy every cart product into subscription_product_mapping
   * 8. Commit transaction
   */
  static async paymentSuccess (paymentId, transactionId, gateway) {
    const connection = await db.getConnection()

    try {
      await connection.beginTransaction()

      /*
       * 1. Get and lock payment
       */
      const [paymentRows] = await connection.query(
        `
      SELECT *
      FROM payments
      WHERE payment_id = ?
      FOR UPDATE
      `,
        [paymentId]
      )

      if (paymentRows.length === 0) {
        throw new Error('Payment not found')
      }

      const payment = paymentRows[0]

      /*
       * Prevent duplicate subscription creation
       */
      if (payment.payment_status === 'SUCCESS') {
        const [existingSubscription] = await connection.query(
          `
          SELECT subscription_id
          FROM subscriptions
          WHERE order_id = ?
          LIMIT 1
          `,
          [payment.order_id]
        )

        await connection.commit()

        return {
          order_id: payment.order_id,

          subscription_id: existingSubscription[0]?.subscription_id || null
        }
      }

      /*
       * 2. Get order
       */
      const [orderRows] = await connection.query(
        `
      SELECT *
      FROM orders
      WHERE order_id = ?
      FOR UPDATE
      `,
        [payment.order_id]
      )

      if (orderRows.length === 0) {
        throw new Error('Order not found')
      }

      const order = orderRows[0]

      /*
       * 3. Get ordered cart
       */
      const [cartRows] = await connection.query(
        `
      SELECT *
      FROM cart
      WHERE cart_id = ?
      LIMIT 1
      `,
        [order.cart_id]
      )

      if (cartRows.length === 0) {
        throw new Error('Order cart not found')
      }

      const cart = cartRows[0]

      /*
       * 4. Get all date-wise products
       */
      const [cartItems] = await connection.query(
        `
      SELECT
        cpm.mapping_id,
        cpm.product_id,
        cpm.plan_id,
         DATE_FORMAT(cpm.selected_date, '%Y-%m-%d') AS delivery_date,
        cpm.period,
        cpm.quantity,
        cpm.unit_price,
        cpm.total_amount
      FROM cart_product_mapping cpm
      WHERE cpm.cart_id = ?
      ORDER BY
        cpm.selected_date ASC,
        cpm.period ASC
      `,
        [cart.cart_id]
      )

      if (cartItems.length === 0) {
        throw new Error('No products found for subscription')
      }

      /*
       * One cart must contain one plan
       */
      const planIds = [...new Set(cartItems.map(item => Number(item.plan_id)))]

      if (planIds.length !== 1) {
        throw new Error('Cart contains products from multiple plans')
      }

      const planId = planIds[0]

      /*
       * 5. Calculate subscription dates
       */
      // const dates = cartItems
      //   .map(item => new Date(item.selected_date))
      //   .filter(date => !Number.isNaN(date.getTime()))
      const dates = cartItems
        .map(item => new Date(item.delivery_date))
        .filter(date => !Number.isNaN(date.getTime()))

      if (dates.length === 0) {
        throw new Error('Subscription dates are missing')
      }

      const startDate = new Date(Math.min(...dates.map(date => date.getTime())))

      const endDate = new Date(Math.max(...dates.map(date => date.getTime())))

      /*
       * 6. Mark payment successful
       */
      await connection.query(
        `
      UPDATE payments
      SET
        transaction_id = ?,
        payment_gateway = ?,
        payment_status = 'SUCCESS',
        paid_at = NOW(),
        updated_at = NOW(),
        updated_on = ?
      WHERE payment_id = ?
      `,
        [transactionId, gateway, order.user_id, paymentId]
      )

      /*
       * 7. Confirm order
       */
      await connection.query(
        `
      UPDATE orders
      SET
        status = 'CONFIRMED',
        updated_at = NOW(),
        updated_on = ?
      WHERE order_id = ?
      `,
        [order.user_id, order.order_id]
      )

      /*
       * 8. Check existing subscription
       */
      const [existingSubscriptions] = await connection.query(
        `
        SELECT *
        FROM subscriptions
        WHERE order_id = ?
        LIMIT 1
        `,
        [order.order_id]
      )

      let subscriptionId

      if (existingSubscriptions.length > 0) {
        subscriptionId = existingSubscriptions[0].subscription_id
      } else {
        /*
         * 9. Create subscription header
         *
         * Change column names here only if your
         * subscriptions table uses different names.
         */
        const [subscriptionResult] = await connection.query(
          `
          INSERT INTO subscriptions
          (
            user_id,
            order_id,
            plan_id,
            start_date,
            end_date,
            status,
            created_at,
            created_on
          )
          VALUES
          (
            ?,
            ?,
            ?,
            ?,
            ?,
            'ACTIVE',
            NOW(),
            ?
          )
          `,
          [
            order.user_id,
            order.order_id,
            planId,
            startDate,
            endDate,
            order.user_id
          ]
        )

        subscriptionId = subscriptionResult.insertId

        /*
         * 10. Copy every date-wise product
         * from cart into subscription mapping
         */
        console.log('CART ITEMS BEFORE INSERT:', cartItems)

        for (const item of cartItems) {
          await connection.query(
            `
    INSERT INTO subscription_product_mapping
    (
      subscription_id,
      cart_mapping_id,
      product_id,
      plan_id,
      delivery_date,
      period,
      quantity,
      unit_price,
      total_amount,
      status,
      created_at,
      created_on
    )
    VALUES
    (
      ?,
      ?,
      ?,
      ?,
      ?,
      ?,
      ?,
      ?,
      ?,
      'PENDING',
      NOW(),
      ?
    )
    `,
            [
              subscriptionId,
              item.mapping_id,
              item.product_id,
              item.plan_id,
              item.delivery_date,
              item.period,
              item.quantity,
              item.unit_price,
              item.total_amount,
              order.user_id
            ]
          )
        }
      }

      await connection.commit()
    
      return {
        order_id: order.order_id,
        subscription_id: subscriptionId
      }
    } catch (error) {
      await connection.rollback()

      throw error
    } finally {
      connection.release()
    }
  }
  /**
   * PAYMENT FAILED
   */
  static async paymentFailed (paymentId, transactionId, userId) {
    const connection = await db.getConnection()

    try {
      await connection.beginTransaction()

      const [paymentRows] = await connection.query(
        `SELECT
            p.*,
            o.user_id

         FROM payments p

         INNER JOIN orders o
           ON o.order_id = p.order_id

         WHERE p.payment_id = ?
           AND o.user_id = ?

         LIMIT 1

         FOR UPDATE`,
        [paymentId, userId]
      )

      if (paymentRows.length === 0) {
        throw new Error('Payment not found')
      }

      const payment = paymentRows[0]

      if (payment.payment_status === 'SUCCESS') {
        throw new Error('Successful payment cannot be marked as failed')
      }

      await connection.query(
        `UPDATE payments
         SET
           transaction_id = ?,
           payment_status = 'FAILED',
           updated_at = NOW(),
           updated_on = ?
         WHERE payment_id = ?`,
        [transactionId, userId, paymentId]
      )

      await connection.query(
        `UPDATE orders
         SET
           status = 'PAYMENT_FAILED',
           updated_at = NOW(),
           updated_on = ?
         WHERE order_id = ?`,
        [userId, payment.order_id]
      )

      await connection.commit()

      return true
    } catch (err) {
      await connection.rollback()

      throw err
    } finally {
      connection.release()
    }
  }

  /**
   * MY PAYMENTS
   */
  static async getPayments (userId) {
    const [rows] = await db.query(
      `SELECT
          p.*,
          o.order_number,
          o.plan_id,
          o.status AS order_status

       FROM payments p

       INNER JOIN orders o
         ON o.order_id = p.order_id

       WHERE o.user_id = ?

       ORDER BY p.payment_id DESC`,
      [userId]
    )

    return rows
  }
}

module.exports = PaymentModel
