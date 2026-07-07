const db = require('../config/db')

class SubscriptionModel {
  /**
   * CREATE SUBSCRIPTION AFTER PAYMENT SUCCESS
   *
   * Important:
   * - Uses MIN/MAX selected_date from cart
   * - Uses order.plan_id
   * - Creates subscription only once per order
   * - Copies every cart mapping only once
   * - Keeps the exact date selected on Plan page
   */
  static async createSubscription (orderId) {
    const connection = await db.getConnection()

    try {
      await connection.beginTransaction()

      // 1. Check existing subscription
      const [existingRows] = await connection.query(
        `
        SELECT *
        FROM subscriptions
        WHERE order_id = ?
        LIMIT 1
        FOR UPDATE
        `,
        [orderId]
      )

      // Payment success API may be called more than once.
      // Return existing subscription instead of duplicating.
      if (existingRows.length > 0) {
        await connection.commit()

        return existingRows[0]
      }

      // 2. Get confirmed order
      const [orderRows] = await connection.query(
        `
        SELECT *
        FROM orders
        WHERE order_id = ?
        LIMIT 1
        FOR UPDATE
        `,
        [orderId]
      )

      if (orderRows.length === 0) {
        throw new Error('Order not found')
      }

      const order = orderRows[0]

      if (order.status !== 'CONFIRMED') {
        throw new Error(
          'Subscription can be created only after payment success'
        )
      }

      if (!order.cart_id) {
        throw new Error('Order cart is missing')
      }

      // 3. Get all cart products
      const [cartProducts] = await connection.query(
        `
        SELECT
          cpm.*
        FROM cart_product_mapping cpm
        WHERE cpm.cart_id = ?
          AND cpm.status = 'ACTIVE'
        ORDER BY
          cpm.selected_date ASC,
          FIELD(
            cpm.period,
            'PRE_WORKOUT',
            'POST_WORKOUT'
          ),
          cpm.mapping_id ASC
        `,
        [order.cart_id]
      )

      if (cartProducts.length === 0) {
        throw new Error('No products found for this order')
      }

      // 4. Get plan ID
      // Prefer order.plan_id
      // Fallback to cart product plan_id
      const planId = Number(order.plan_id) || Number(cartProducts[0].plan_id)

      if (!planId) {
        throw new Error('Plan ID not found')
      }

      // 5. Make sure every cart item belongs to same plan
      const invalidPlanItem = cartProducts.find(
        item => Number(item.plan_id) !== planId
      )

      if (invalidPlanItem) {
        throw new Error('Cart contains products from different plans')
      }

      // 6. Get plan
      const [planRows] = await connection.query(
        `
        SELECT *
        FROM plans
        WHERE plan_id = ?
        LIMIT 1
        `,
        [planId]
      )

      if (planRows.length === 0) {
        throw new Error('Plan not found')
      }

      const plan = planRows[0]
      const totalDays = Number(plan.total_days)

      if (!totalDays) {
        throw new Error('Plan total_days is invalid')
      }

      // 7. Get real selected start/end dates
      const [dateRows] = await connection.query(
        `
        SELECT
          MIN(DATE(selected_date)) AS start_date,
          MAX(DATE(selected_date)) AS end_date,
          COUNT(
            DISTINCT DATE(selected_date)
          ) AS selected_days
        FROM cart_product_mapping
        WHERE cart_id = ?
          AND plan_id = ?
          AND status = 'ACTIVE'
        `,
        [order.cart_id, planId]
      )

      const dateInfo = dateRows[0]

      if (!dateInfo.start_date || !dateInfo.end_date) {
        throw new Error('Selected plan dates not found')
      }

      const selectedDays = Number(dateInfo.selected_days)

      // Every plan day must contain at least one product
      if (selectedDays !== totalDays) {
        throw new Error(
          `Please add at least one product for all ${totalDays} plan days. Currently ${selectedDays} days have products.`
        )
      }

      const startDate = dateInfo.start_date
      const endDate = dateInfo.end_date

      // 8. Create subscription
      const [subscriptionResult] = await connection.query(
        `
          INSERT INTO subscriptions
          (
            subscription_no,
            user_id,
            plan_id,
            order_id,
            start_date,
            end_date,
            total_days,
            completed_days,
            remaining_days,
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
            0,
            ?,
            'ACTIVE',
            NOW(),
            ?
          )
          `,
        [
          this.generateSubscriptionNumber(),
          order.user_id,
          planId,
          order.order_id,
          startDate,
          endDate,
          totalDays,
          totalDays,
          order.user_id
        ]
      )

      const subscriptionId = subscriptionResult.insertId

      // 9. Copy each cart product exactly once
      for (const item of cartProducts) {
        await connection.query(
          `
          INSERT INTO subscription_product_mapping
          (
            subscription_id,
            cart_mapping_id,
            product_id,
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
            DATE(?),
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
            item.selected_date,
            item.period,
            item.quantity,
            item.unit_price,
            item.total_amount,
            order.user_id
          ]
        )
      }

      await connection.commit()

      return {
        subscription_id: subscriptionId,
        subscription_no: this.generateSubscriptionNumber,
        plan_id: planId,
        plan_name: plan.plan_name,
        start_date: startDate,
        end_date: endDate,
        total_days: totalDays,
        remaining_days: totalDays,
        status: 'ACTIVE'
      }
    } catch (error) {
      await connection.rollback()
      throw error
    } finally {
      connection.release()
    }
  }

  /**
   * SUBSCRIPTION NUMBER
   */
  static generateSubscriptionNumber () {
    const now = new Date()

    const year = now.getFullYear()

    const month = String(now.getMonth() + 1).padStart(2, '0')

    const day = String(now.getDate()).padStart(2, '0')

    const random = Math.floor(1000 + Math.random() * 9000)

    return `ZYSUB${year}${month}${day}${random}`
  }

  /**
   * GET ACTIVE SUBSCRIPTION
   */
  static async getActiveSubscription (userId) {
    const [rows] = await db.query(
      `
      SELECT
        s.*,
        p.plan_name
      FROM subscriptions s

      INNER JOIN plans p
        ON p.plan_id = s.plan_id

      WHERE s.user_id = ?
        AND s.status = 'ACTIVE'

      ORDER BY s.subscription_id DESC

      LIMIT 1
      `,
      [userId]
    )

    return rows[0] || null
  }

  /**
   * GET ALL SUBSCRIPTIONS
   */
  static async getSubscriptions (userId) {
    const [rows] = await db.query(
      `
      SELECT
        s.*,
        p.plan_name,
        o.order_number,
        o.grand_total
      FROM subscriptions s

      INNER JOIN plans p
        ON p.plan_id = s.plan_id

      INNER JOIN orders o
        ON o.order_id = s.order_id

      WHERE s.user_id = ?

      ORDER BY s.subscription_id DESC
      `,
      [userId]
    )

    return rows
  }

  /**
   * TODAY'S MEALS
   */
  static async getTodayMeals (userId) {
    const [rows] = await db.query(
      `
    SELECT
      spm.mapping_id,
      spm.subscription_id,
      spm.cart_mapping_id,
      spm.product_id,
      spm.plan_id,

      p.product_name,
      p.image,
      p.product_unit AS unit,

      pl.plan_name,

      DATE_FORMAT(
        spm.delivery_date,
        '%Y-%m-%d'
      ) AS delivery_date,

      spm.period,
      spm.quantity,
      spm.unit_price AS price,
      spm.total_amount,
      spm.status

    FROM subscription_product_mapping AS spm

    INNER JOIN subscriptions AS s
      ON s.subscription_id = spm.subscription_id

    INNER JOIN products AS p
      ON p.product_id = spm.product_id

    INNER JOIN plans AS pl
      ON pl.plan_id = spm.plan_id

    WHERE s.user_id = ?
      AND s.status = 'ACTIVE'

      AND s.subscription_id = (
        SELECT MAX(s2.subscription_id)
        FROM subscriptions AS s2
        WHERE s2.user_id = ?
          AND s2.status = 'ACTIVE'
      )

      AND DATE(spm.delivery_date) = CURDATE()

    ORDER BY
      FIELD(
        spm.period,
        'PRE_WORKOUT',
        'POST_WORKOUT'
      ),
      p.product_name ASC
    `,
      [userId, userId]
    )

    return rows
  }
  /**
   * UPCOMING MEALS
   */
  static async getUpcomingMeals (userId) {
    const [rows] = await db.query(
      `
      SELECT
        spm.mapping_id,
        spm.subscription_id,
        spm.product_id,

        p.product_name,
        p.image,
        p.product_unit AS unit,

        pl.plan_name,

        spm.delivery_date,
        spm.period,
        spm.quantity,

        spm.unit_price AS price,
        spm.total_amount,
        spm.status

      FROM subscription_product_mapping spm

      INNER JOIN subscriptions s
        ON s.subscription_id =
           spm.subscription_id

      INNER JOIN products p
        ON p.product_id =
           spm.product_id

      INNER JOIN plans pl
        ON pl.plan_id = s.plan_id

      WHERE s.user_id = ?
        AND s.status = 'ACTIVE'
        AND DATE(spm.delivery_date) >
            CURDATE()
        AND spm.status = 'PENDING'

      ORDER BY
        spm.delivery_date ASC,
        FIELD(
          spm.period,
          'PRE_WORKOUT',
          'POST_WORKOUT'
        )
      `,
      [userId]
    )

    return rows
  }

  /**
   * MEAL HISTORY
   */
  static async getMealHistory (userId) {
    const [rows] = await db.query(
      `
      SELECT
        spm.mapping_id,
        spm.subscription_id,
        spm.product_id,

        p.product_name,
        p.image,
        p.product_unit AS unit,

        pl.plan_name,

        spm.delivery_date,
        spm.period,
        spm.quantity,

        spm.unit_price AS price,
        spm.total_amount,
        spm.status

      FROM subscription_product_mapping spm

      INNER JOIN subscriptions s
        ON s.subscription_id =
           spm.subscription_id

      INNER JOIN products p
        ON p.product_id =
           spm.product_id

      INNER JOIN plans pl
        ON pl.plan_id = s.plan_id

      WHERE s.user_id = ?
        AND spm.status IN
        (
          'CONSUMED',
          'SKIPPED',
          'MISSED'
        )

      ORDER BY
        spm.delivery_date DESC,
        spm.mapping_id DESC
      `,
      [userId]
    )

    return rows
  }

  /**
   * CONSUME MEAL
   */
  static async consumeMeal (mappingId, userId) {
    const connection = await db.getConnection()

    try {
      await connection.beginTransaction()

      const [mealRows] = await connection.query(
        `
      SELECT
        spm.*,
        s.user_id
      FROM subscription_product_mapping spm
      INNER JOIN subscriptions s
        ON s.subscription_id = spm.subscription_id
      WHERE spm.mapping_id = ?
        AND s.user_id = ?
      LIMIT 1
      FOR UPDATE
      `,
        [mappingId, userId]
      )

      if (mealRows.length === 0) {
        throw new Error('Meal not found')
      }

      const meal = mealRows[0]
      const oldStatus = meal.status

      if (oldStatus !== 'PENDING') {
        throw new Error(`Meal is already ${oldStatus}`)
      }

      // 1. Change meal status
      await connection.query(
        `
      UPDATE subscription_product_mapping
      SET
        status = 'CONSUMED',
        updated_at = NOW(),
        updated_on = ?
      WHERE mapping_id = ?
      `,
        [userId, mappingId]
      )

      // 2. Save status history
      await connection.query(
        `
      INSERT INTO subscription_product_history
      (
        subscription_product_mapping_id,
        old_status,
        new_status,
        remarks,
        changed_by,
        changed_on
      )
      VALUES (?, ?, ?, ?, ?, NOW())
      `,
        [mappingId, oldStatus, 'CONSUMED', 'Meal consumed by user', userId]
      )

      await connection.commit()

      return {
        mapping_id: Number(mappingId),
        old_status: oldStatus,
        new_status: 'CONSUMED'
      }
    } catch (error) {
      await connection.rollback()
      throw error
    } finally {
      connection.release()
    }
  }

  /**
   * SKIP MEAL
   *
   * Original meal becomes SKIPPED.
   * A new PENDING meal is created after the subscription end date.
   */
  static async skipMeal (mappingId, userId) {
    const connection = await db.getConnection()

    try {
      await connection.beginTransaction()

      const [mealRows] = await connection.query(
        `
      SELECT
        spm.*,
        s.user_id,
        s.end_date
      FROM subscription_product_mapping spm
      INNER JOIN subscriptions s
        ON s.subscription_id = spm.subscription_id
      WHERE spm.mapping_id = ?
        AND s.user_id = ?
      LIMIT 1
      FOR UPDATE
      `,
        [mappingId, userId]
      )

      if (mealRows.length === 0) {
        throw new Error('Meal not found')
      }

      const meal = mealRows[0]
      const oldStatus = meal.status

      if (oldStatus !== 'PENDING') {
        throw new Error(`Meal is already ${oldStatus}`)
      }

      // 1. Mark original meal as skipped
      await connection.query(
        `
      UPDATE subscription_product_mapping
      SET
        status = 'SKIPPED',
        updated_at = NOW(),
        updated_on = ?
      WHERE mapping_id = ?
      `,
        [userId, mappingId]
      )

      // 2. Save skipped history
      await connection.query(
        `
      INSERT INTO subscription_product_history
      (
        subscription_product_mapping_id,
        old_status,
        new_status,
        remarks,
        changed_by,
        changed_on
      )
      VALUES (?, ?, ?, ?, ?, NOW())
      `,
        [mappingId, oldStatus, 'SKIPPED', 'Meal skipped by user', userId]
      )

      // 3. Find next date after current subscription end date
      const [nextDateRows] = await connection.query(
        `
      SELECT DATE_ADD(DATE(?), INTERVAL 1 DAY) AS next_date
      `,
        [meal.end_date]
      )

      const nextDate = nextDateRows[0].next_date

      // 4. Create replacement meal
      const [insertResult] = await connection.query(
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
        ?, ?, ?, ?, ?, ?, ?, ?, ?,
        'PENDING',
        NOW(),
        ?
      )
      `,
        [
          meal.subscription_id,
          meal.cart_mapping_id,
          meal.product_id,
          meal.plan_id,
          nextDate,
          meal.period,
          meal.quantity,
          meal.unit_price,
          meal.total_amount,
          userId
        ]
      )

      // 5. Extend subscription end date
      await connection.query(
        `
      UPDATE subscriptions
      SET
        end_date = ?,
        updated_at = NOW(),
        updated_on = ?
      WHERE subscription_id = ?
      `,
        [nextDate, userId, meal.subscription_id]
      )

      await connection.commit()

      return {
        skipped_mapping_id: Number(mappingId),
        new_mapping_id: insertResult.insertId,
        next_delivery_date: nextDate
      }
    } catch (error) {
      await connection.rollback()
      throw error
    } finally {
      connection.release()
    }
  }

  /**
   * PROCESS MISSED MEALS
   *
   * Run this once per day using cron.
   */
  static async processMissedMeals () {
    const connection = await db.getConnection()

    try {
      await connection.beginTransaction()

      const [missedMeals] = await connection.query(
        `
          SELECT
            spm.*,
            s.end_date,
            s.user_id
          FROM subscription_product_mapping spm

          INNER JOIN subscriptions s
            ON s.subscription_id =
               spm.subscription_id

          WHERE spm.status = 'PENDING'
            AND s.status = 'ACTIVE'
            AND DATE(spm.delivery_date) <
                CURDATE()

          ORDER BY
            spm.subscription_id,
            spm.delivery_date,
            spm.mapping_id

          FOR UPDATE
          `
      )

      for (const meal of missedMeals) {
        // Mark original as missed
        await connection.query(
          `
          UPDATE subscription_product_mapping
          SET
            status = 'MISSED',
            updated_at = NOW(),
            updated_on = ?
          WHERE mapping_id = ?
          `,
          [meal.user_id, meal.mapping_id]
        )

        // Get latest subscription end date
        const [subscriptionRows] = await connection.query(
          `
            SELECT end_date
            FROM subscriptions
            WHERE subscription_id = ?
            LIMIT 1
            `,
          [meal.subscription_id]
        )

        const currentEndDate = subscriptionRows[0].end_date

        const [nextDateRows] = await connection.query(
          `
            SELECT
              DATE_ADD(
                DATE(?),
                INTERVAL 1 DAY
              ) AS next_date
            `,
          [currentEndDate]
        )

        const nextDate = nextDateRows[0].next_date

        // Re-create missed meal
        await connection.query(
          `
          INSERT INTO subscription_product_mapping
          (
            subscription_id,
            cart_mapping_id,
            product_id,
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
            'PENDING',
            NOW(),
            ?
          )
          `,
          [
            meal.subscription_id,
            meal.cart_mapping_id,
            meal.product_id,
            nextDate,
            meal.period,
            meal.quantity,
            meal.unit_price,
            meal.total_amount,
            meal.user_id
          ]
        )

        // Extend subscription
        await connection.query(
          `
          UPDATE subscriptions
          SET
            end_date = ?,
            updated_at = NOW(),
            updated_on = ?
          WHERE subscription_id = ?
          `,
          [nextDate, meal.user_id, meal.subscription_id]
        )

        await this.insertActivity(
          connection,
          meal.mapping_id,
          'EXTENDED',
          'Missed meal moved to end of subscription',
          meal.user_id
        )
      }

      await connection.commit()

      return {
        processed: missedMeals.length
      }
    } catch (error) {
      await connection.rollback()
      throw error
    } finally {
      connection.release()
    }
  }

  /**
   * UPDATE SUBSCRIPTION PROGRESS
   *
   * completed_days means completed delivery dates,
   * not consumed product count.
   */
  static async updateSubscriptionProgress (connection, subscriptionId, userId) {
    const [rows] = await connection.query(
      `
      SELECT
        COUNT(
          DISTINCT CASE
            WHEN day_pending = 0
            THEN delivery_date
          END
        ) AS completed_days
      FROM
      (
        SELECT
          DATE(delivery_date) AS delivery_date,

          SUM(
            CASE
              WHEN status = 'PENDING'
              THEN 1
              ELSE 0
            END
          ) AS day_pending

        FROM subscription_product_mapping

        WHERE subscription_id = ?

        GROUP BY DATE(delivery_date)
      ) daily_status
      `,
      [subscriptionId]
    )

    const completedDays = Number(rows[0].completed_days || 0)

    const [subscriptionRows] = await connection.query(
      `
        SELECT total_days
        FROM subscriptions
        WHERE subscription_id = ?
        `,
      [subscriptionId]
    )

    const totalDays = Number(subscriptionRows[0]?.total_days || 0)

    const remainingDays = Math.max(totalDays - completedDays, 0)

    const status = remainingDays === 0 ? 'COMPLETED' : 'ACTIVE'

    await connection.query(
      `
      UPDATE subscriptions
      SET
        completed_days = ?,
        remaining_days = ?,
        status = ?,
        updated_at = NOW(),
        updated_on = ?
      WHERE subscription_id = ?
      `,
      [completedDays, remainingDays, status, userId, subscriptionId]
    )
  }

  /**
   * ACTIVITY LOG
   */
  static async insertActivity (
    connection,
    mappingId,
    activityType,
    remarks,
    userId
  ) {
    await connection.query(
      `
      INSERT INTO subscription_activity
      (
        subscription_product_mapping_id,
        activity_type,
        remarks,
        created_at,
        created_on
      )
      VALUES
      (
        ?,
        ?,
        ?,
        NOW(),
        ?
      )
      `,
      [mappingId, activityType, remarks, userId]
    )
  }
}

module.exports = SubscriptionModel
