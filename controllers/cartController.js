const CartModel = require('../models/cartModel')

/**
 * CREATE CART
 */
exports.createCart = async (req, res) => {
  try {
    const userId = req.user.user_id

    const cart = await CartModel.createCart(userId)

    return res.json({
      success: true,
      cart
    })
  } catch (err) {
    console.error(err)

    return res.status(500).json({
      success: false,
      message: 'Failed to create cart'
    })
  }
}

/**
 * GET CART
 */
exports.getCart = async (req, res) => {
  try {
    const userId = req.user.user_id

    const cart = await CartModel.getActiveCart(userId)

    if (!cart) {
      return res.json({
        success: true,
        cart: null
      })
    }

    const items = await CartModel.getCartProducts(cart.cart_id)

    const total = await CartModel.getCartTotal(cart.cart_id)

    return res.json({
      success: true,
      cart: {
        ...cart,
        total,
        items
      }
    })
  } catch (err) {
    console.error(err)

    return res.status(500).json({
      success: false,
      message: 'Failed to fetch cart'
    })
  }
}

/**
 * ADD PRODUCT
 */
exports.addProduct = async (req, res) => {
  try {
    const userId = req.user.user_id

    const { cart_id, product_id, plan_id, selected_date, period, quantity } =
      req.body

    if (
      !cart_id ||
      !product_id ||
      !plan_id ||
      !selected_date ||
      !period ||
      !quantity
    ) {
      return res.status(400).json({
        success: false,
        message: 'All fields are required'
      })
    }

    const numericPlanId = Number(plan_id)
    const numericQuantity = Number(quantity)

    if (numericPlanId <= 0) {
      return res.status(400).json({
        success: false,
        message: 'Valid plan_id is required'
      })
    }

    if (numericQuantity <= 0) {
      return res.status(400).json({
        success: false,
        message: 'Quantity must be greater than 0'
      })
    }

    // Check cart belongs to logged-in user
    const cart = await CartModel.getCartById(cart_id, userId)

    if (!cart) {
      return res.status(404).json({
        success: false,
        message: 'Active cart not found'
      })
    }

    // Check selected plan exists
    const plan = await CartModel.getPlan(numericPlanId)

    if (!plan) {
      return res.status(404).json({
        success: false,
        message: 'Plan not found'
      })
    }

    /*
     * ONE CART = ONE PLAN
     *
     * First product:
     * cart.plan_id = 0
     * save selected plan
     *
     * Next products:
     * plan_id must match cart.plan_id
     */
    const currentCartPlanId = Number(cart.plan_id || 0)

    if (currentCartPlanId > 0 && currentCartPlanId !== numericPlanId) {
      return res.status(400).json({
        success: false,
        message:
          'This cart already belongs to another plan. Clear the cart before selecting a different plan.'
      })
    }

    // First product sets the plan for the cart
    if (currentCartPlanId === 0) {
      await CartModel.setCartPlan(cart_id, numericPlanId, userId)
    }

    const product = await CartModel.getProduct(product_id)

    if (!product) {
      return res.status(404).json({
        success: false,
        message: 'Product not found'
      })
    }

    const normalizedPeriod = String(period).toUpperCase()

    if (!['PRE_WORKOUT', 'POST_WORKOUT'].includes(normalizedPeriod)) {
      return res.status(400).json({
        success: false,
        message: 'Period must be PRE_WORKOUT or POST_WORKOUT'
      })
    }

    const existing = await CartModel.getExistingItem(
      cart_id,
      product_id,
      numericPlanId,
      selected_date,
      normalizedPeriod
    )

    const price = Number(product.selling_price)

    if (existing) {
      const newQuantity = Number(existing.quantity) + numericQuantity

      const total = newQuantity * price

      await CartModel.increaseQuantity(
        existing.mapping_id,
        newQuantity,
        total,
        userId
      )

      return res.json({
        success: true,
        message: 'Quantity updated',
        data: {
          mapping_id: existing.mapping_id,
          cart_id: Number(cart_id),
          plan_id: numericPlanId,
          product_id: Number(product_id),
          selected_date,
          period: normalizedPeriod,
          quantity: newQuantity
        }
      })
    }

    const total = numericQuantity * price

    const mappingId = await CartModel.addProduct({
      cart_id,
      product_id,
      plan_id: numericPlanId,
      selected_date,
      period: normalizedPeriod,
      quantity: numericQuantity,
      unit_price: price,
      total_amount: total,
      user_id: userId
    })

    return res.status(201).json({
      success: true,
      message: 'Product added successfully',
      data: {
        mapping_id: mappingId,
        cart_id: Number(cart_id),
        plan_id: numericPlanId,
        product_id: Number(product_id),
        selected_date,
        period: normalizedPeriod,
        quantity: numericQuantity
      }
    })
  } catch (err) {
    console.error('Add Product Error:', err)

    return res.status(500).json({
      success: false,
      message: 'Failed to add product'
    })
  }
}

/**
 * UPDATE PRODUCT
 */
exports.updateProduct = async (req, res) => {
  try {
    const userId = req.user.user_id

    const { mapping_id, quantity } = req.body

    if (!mapping_id || !quantity) {
      return res.status(400).json({
        success: false,
        message: 'mapping_id & quantity required'
      })
    }

    // Get current cart items
    const cartItems = await CartModel.getMappingById(mapping_id)

    if (!cartItems) {
      return res.status(404).json({
        success: false,
        message: 'Item not found'
      })
    }

    const total = quantity * cartItems.unit_price

    await CartModel.updateProduct(mapping_id, quantity, total, userId)

    return res.json({
      success: true,
      message: 'Product updated'
    })
  } catch (err) {
    console.error(err)

    return res.status(500).json({
      success: false,
      message: 'Update failed'
    })
  }
}

/**
 * REMOVE PRODUCT
 */
exports.removeProduct = async (req, res) => {
  try {
    const userId = req.user.user_id
    const mappingId = req.params.mappingId

    const mapping = await CartModel.getMappingById(mappingId)

    if (!mapping) {
      return res.status(404).json({
        success: false,
        message: 'Product not found in cart'
      })
    }

    const cart = await CartModel.getCartById(mapping.cart_id, userId)

    if (!cart) {
      return res.status(403).json({
        success: false,
        message: 'You cannot remove this product'
      })
    }

    await CartModel.removeProduct(mappingId)

    const remainingItems = await CartModel.getCartItemCount(mapping.cart_id)

    if (remainingItems === 0) {
      await CartModel.resetCartPlan(mapping.cart_id, userId)
    }

    return res.json({
      success: true,
      message: 'Product removed'
    })
  } catch (err) {
    console.error('Remove Product Error:', err)

    return res.status(500).json({
      success: false,
      message: 'Delete failed'
    })
  }
}

/**
 * CLEAR CART
 */
exports.clearCart = async (req, res) => {
  try {
    const userId = req.user.user_id

    const cart = await CartModel.getActiveCart(userId)

    if (!cart) {
      return res.status(404).json({
        success: false,
        message: 'Cart not found'
      })
    }

    await CartModel.clearCart(cart.cart_id)

    await CartModel.resetCartPlan(cart.cart_id, userId)

    return res.json({
      success: true,
      message: 'Cart cleared'
    })
  } catch (err) {
    console.error('Clear Cart Error:', err)

    return res.status(500).json({
      success: false,
      message: 'Failed to clear cart'
    })
  }
}
