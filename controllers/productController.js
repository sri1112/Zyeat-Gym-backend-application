const ProductModel = require('../models/productModel')

exports.getProducts = async (req, res) => {
  try {
    const page = parseInt(req.query.page) || 1
    const limit = parseInt(req.query.limit) || 10

    const [products, total, macros] = await Promise.all([
      ProductModel.getAllProducts(page, limit),
      ProductModel.getProductsCount(),
      ProductModel.getProductMacros()
    ])

    const macroMap = {}

    macros.forEach(item => {
      if (!macroMap[item.item_id]) {
        macroMap[item.item_id] = {
          calories: 0,
          protein: 0,
          carbs: 0,
          fats: 0
        }
      }

      switch (item.name.toLowerCase()) {
        case 'calories':
          macroMap[item.item_id].calories = Number(item.value)
          break

        case 'protein':
          macroMap[item.item_id].protein = Number(item.value)
          break

        case 'carbohydrates':
          macroMap[item.item_id].carbs = Number(item.value)
          break

        case 'fat':
          macroMap[item.item_id].fats = Number(item.value)
          break

        default:
          break
      }
    })

    const formattedProducts = products.map(product => ({
      id: product.product_id,

      name: product.product_name,

      price: product.selling_price,

      oldPrice: product.cost_price,

      tag: product.product_category === 'veg' ? 'Veg' : 'Non-Veg',

      description: product.description,

      imageUrl: product.image
        ? `http://localhost:3001/uploads/${product.image}`
        : null,

      /*
       * IMPORTANT
       *
       * Send database quantity separately
       */
      quantity: Number(product.quantity),

      /*
       * Send database product unit separately
       *
       * Example:
       * grams
       * pieces
       */
      productUnit: product.product_unit,

      /*
       * Keep old field for existing UI compatibility
       */
      details: `${product.quantity}${product.product_unit}`,

      calories: macroMap[product.product_id]?.calories || 0,

      protein: macroMap[product.product_id]?.protein || 0,

      carbs: macroMap[product.product_id]?.carbs || 0,

      fats: macroMap[product.product_id]?.fats || 0
    }))

    res.json({
      success: true,
      page,
      limit,
      total,
      totalPages: Math.ceil(total / limit),
      products: formattedProducts
    })
  } catch (err) {
    console.error('Get Products Error:', err)

    res.status(500).json({
      success: false,
      message: 'Server error'
    })
  }
}

exports.getProductDetails = async (req, res) => {
  try {
    const productId = req.params.id

    const product = await ProductModel.getProductById(productId)

    if (!product) {
      return res.status(404).json({
        success: false,
        message: 'Product not found'
      })
    }

    const nutrientsRaw = await ProductModel.getProductNutrients(productId)

    const getMacro = keyword => {
      const nutrient = nutrientsRaw.find(n =>
        n.name.toLowerCase().includes(keyword.toLowerCase())
      )

      return nutrient ? Number(nutrient.value) : 0
    }

    res.json({
      success: true,

      product: {
        id: product.product_id,

        name: product.product_name,

        description: product.description,

        price: product.selling_price,

        oldPrice: product.cost_price,

        category: product.product_category,

        imageUrl: product.image
          ? `http://localhost:3001/uploads/${product.image}`
          : null,

        /*
         * Same fields as product listing API
         */
        quantity: Number(product.quantity),

        productUnit: product.product_unit,

        /*
         * Keep existing fields
         */
        details: `${product.quantity}${product.product_unit}`,

        servingSize: `${product.quantity} ${product.product_unit}`,

        calories: getMacro('Calories'),

        protein: getMacro('Protein'),

        carbs: getMacro('Carbohydrates'),

        fats: getMacro('Fat'),

        nutrients: nutrientsRaw
      }
    })
  } catch (err) {
    console.error('Get Product Details Error:', err)

    res.status(500).json({
      success: false,
      message: 'Server error fetching product details'
    })
  }
}
