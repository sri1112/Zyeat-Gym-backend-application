const db = require('../config/db')

class ProductModel {
  // Get all active products
  static async getAllProducts (page = 1, limit = 10) {
    const offset = (page - 1) * limit

    const [rows] = await db.query(
      `SELECT
        product_id,
        product_name,
        product_unit,
        quantity,
        image,
        product_category,
        description,
        cost_price,
        selling_price,
        product_unit
     FROM products
     WHERE status='active'
     ORDER BY created_on DESC
     LIMIT ? OFFSET ?`,
      [limit, offset]
    )

    return rows
  }

  static async getProductsCount () {
    const [rows] = await db.query(`
      SELECT COUNT(*) AS total
      FROM products
      WHERE status='active'
  `)
    return rows[0].total
  }

  // Get Calories, Protein, Carbs & Fat for all products
  static async getProductMacros () {
    const [rows] = await db.query(`
    SELECT
      inm.item_id,
      n.name,
      n.unit,
      inm.value
    FROM item_nutrient_mapping inm
    INNER JOIN nutrients n
      ON n.id = inm.nutrient_id
    WHERE
      inm.status = 'active'
      AND LOWER(n.name) IN (
        'calories',
        'protein',
        'carbohydrates',
        'fat'
      )
  `)

    return rows
  }

  // Get mapped nutrients for all products
  static async getAllProductNutrients () {
    const [rows] = await db.query(`
    SELECT
      inm.item_id,
      n.name,
      n.unit,
      inm.value
    FROM item_nutrient_mapping inm
    INNER JOIN nutrients n
      ON n.id = inm.nutrient_id
    WHERE inm.status='active'
  `)

    return rows
  }

  // Get a single product by ID
  static async getProductById (productId) {
    const [rows] = await db.query(
      `SELECT product_id, product_name, product_unit, quantity, image, 
              product_category, description, cost_price, selling_price 
       FROM products 
       WHERE product_id = ? AND status = 'active'`,
      [productId]
    )
    return rows[0]
  }

  // Get mapped nutrients for a specific product
  static async getProductNutrients (productId) {
    const [rows] = await db.query(
      `SELECT n.name, n.unit, inm.value 
       FROM item_nutrient_mapping inm
       JOIN nutrients n ON inm.nutrient_id = n.id
       WHERE inm.item_id = ? AND inm.status = 'active'`,
      [productId]
    )
    return rows
  }
}

module.exports = ProductModel
