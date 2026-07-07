const db = require('../config/db')

class CartModel {
  // Create or return existing active cart
  static async createCart (userId) {
    const [existing] = await db.query(
      `SELECT *
       FROM cart
       WHERE user_id = ?
         AND status = 'ACTIVE'
       LIMIT 1`,
      [userId]
    )

    if (existing.length > 0) {
      return existing[0]
    }

    const [result] = await db.query(
      `INSERT INTO cart
      (
        user_id,
        plan_id,
        status,
        created_at,
        created_on
      )
      VALUES
      (
        ?,
        0,
        'ACTIVE',
        NOW(),
        ?
      )`,
      [userId, userId]
    )

    const [cart] = await db.query(
      `SELECT *
       FROM cart
       WHERE cart_id = ?`,
      [result.insertId]
    )

    return cart[0]
  }

  // Get active cart
  static async getActiveCart (userId) {
    const [rows] = await db.query(
      `SELECT *
       FROM cart
       WHERE user_id = ?
         AND status = 'ACTIVE'
       LIMIT 1`,
      [userId]
    )

    return rows[0]
  }

  // Get cart by ID and user
  static async getCartById (cartId, userId) {
    const [rows] = await db.query(
      `SELECT *
       FROM cart
       WHERE cart_id = ?
         AND user_id = ?
         AND status = 'ACTIVE'
       LIMIT 1`,
      [cartId, userId]
    )

    return rows[0]
  }

  // Save selected plan in cart
  static async setCartPlan (cartId, planId, userId) {
    await db.query(
      `UPDATE cart
       SET plan_id = ?,
           updated_at = NOW(),
           updated_on = ?
       WHERE cart_id = ?
         AND user_id = ?
         AND status = 'ACTIVE'`,
      [planId, userId, cartId, userId]
    )
  }

  // Reset plan when cart becomes empty
  static async resetCartPlan (cartId, userId) {
    await db.query(
      `UPDATE cart
       SET plan_id = 0,
           updated_at = NOW(),
           updated_on = ?
       WHERE cart_id = ?`,
      [userId, cartId]
    )
  }

  // Check whether cart still has products
  static async getCartItemCount (cartId) {
    const [rows] = await db.query(
      `SELECT COUNT(*) AS total
       FROM cart_product_mapping
       WHERE cart_id = ?`,
      [cartId]
    )

    return Number(rows[0].total || 0)
  }

  // Product Details
  static async getProduct (productId) {
    const [rows] = await db.query(
      `SELECT *
       FROM products
       WHERE product_id = ?
         AND status = 'active'`,
      [productId]
    )

    return rows[0]
  }

  // Plan Details
  static async getPlan (planId) {
    const [rows] = await db.query(
      `SELECT *
       FROM plans
       WHERE plan_id = ?
       LIMIT 1`,
      [planId]
    )

    return rows[0]
  }

  // Check duplicate item
  static async getExistingItem (
    cartId,
    productId,
    planId,
    selectedDate,
    period
  ) {
    const [rows] = await db.query(
      `SELECT *
       FROM cart_product_mapping
       WHERE cart_id = ?
         AND product_id = ?
         AND plan_id = ?
         AND DATE(selected_date) = DATE(?)
         AND period = ?
       LIMIT 1`,
      [cartId, productId, planId, selectedDate, period]
    )

    return rows[0]
  }

  // Insert Product
  static async addProduct (data) {
    const [result] = await db.query(
      `INSERT INTO cart_product_mapping
      (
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
        'ACTIVE',
        NOW(),
        ?
      )`,
      [
        data.cart_id,
        data.product_id,
        data.plan_id,
        data.selected_date,
        data.period,
        data.quantity,
        data.unit_price,
        data.total_amount,
        data.user_id
      ]
    )

    return result.insertId
  }

  // Increase Quantity
  static async increaseQuantity (mappingId, quantity, total, userId) {
    await db.query(
      `UPDATE cart_product_mapping
       SET quantity = ?,
           total_amount = ?,
           updated_at = NOW(),
           updated_on = ?
       WHERE mapping_id = ?`,
      [quantity, total, userId, mappingId]
    )
  }

  // Cart Products
  static async getCartProducts (cartId) {
    const [rows] = await db.query(
      `SELECT
        cpm.mapping_id,
        cpm.product_id,
        cpm.plan_id,
        p.product_name,
        p.product_unit,
        p.image,
        pl.plan_name,
        cpm.selected_date,
        cpm.period,
        cpm.quantity,
        cpm.unit_price,
        cpm.total_amount,
        cpm.status
      FROM cart_product_mapping cpm

      INNER JOIN products p
        ON p.product_id = cpm.product_id

      INNER JOIN plans pl
        ON pl.plan_id = cpm.plan_id

      WHERE cpm.cart_id = ?

      ORDER BY
        cpm.selected_date ASC,
        cpm.period ASC,
        cpm.mapping_id ASC`,
      [cartId]
    )

    return rows
  }

  // Cart Total
  static async getCartTotal (cartId) {
    const [rows] = await db.query(
      `SELECT
        IFNULL(SUM(total_amount), 0) AS total
       FROM cart_product_mapping
       WHERE cart_id = ?`,
      [cartId]
    )

    return rows[0].total
  }

  // Update Product
  static async updateProduct (mappingId, quantity, total, userId) {
    await db.query(
      `UPDATE cart_product_mapping
       SET quantity = ?,
           total_amount = ?,
           updated_at = NOW(),
           updated_on = ?
       WHERE mapping_id = ?`,
      [quantity, total, userId, mappingId]
    )
  }

  // Remove Product
  static async removeProduct (mappingId) {
    await db.query(
      `DELETE
       FROM cart_product_mapping
       WHERE mapping_id = ?`,
      [mappingId]
    )
  }

  // Clear Cart
  static async clearCart (cartId) {
    await db.query(
      `DELETE
       FROM cart_product_mapping
       WHERE cart_id = ?`,
      [cartId]
    )
  }

  // Get Cart Mapping
  static async getMappingById (mappingId) {
    const [rows] = await db.query(
      `SELECT *
       FROM cart_product_mapping
       WHERE mapping_id = ?`,
      [mappingId]
    )

    return rows[0]
  }
}

module.exports = CartModel
