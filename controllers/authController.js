const UserModel = require('../models/userModel')
const { generateOTP } = require('../utils/otp')
const { generateToken } = require('../utils/jwt')

/**
 * SEND OTP
 */
exports.sendOtp = async (req, res) => {
  try {
    const { mobile } = req.body
    if (!mobile) {
      return res.status(400).json({ message: 'Mobile number required' })
    }

    const otp = generateOTP()
    const expiry = new Date(Date.now() + 5 * 60 * 1000)

    const user = await UserModel.findByMobile(mobile)

    if (!user) {
      await UserModel.createWithOtp(mobile, otp, expiry)
    } else {
      await UserModel.updateOtp(mobile, otp, expiry)
    }

    // Send OTP via SMS gateway here
    console.log(`OTP for ${mobile}: ${otp}`)

    res.json({ success: true, message: 'OTP sent successfully' })
  } catch (err) {
    console.error(err)
    res.status(500).json({ message: 'Server error' })
  }
}

/**
 * VERIFY OTP + JWT
 */
exports.verifyOtp = async (req, res) => {
  try {
    const { mobile, otp } = req.body

    if (!mobile || !otp) {
      return res.status(400).json({ message: 'Mobile & OTP required' })
    }

    const user = await UserModel.findByMobile(mobile)
    if (!user) {
      return res.status(401).json({ message: 'User not found' })
    }

    if (user.otp !== otp) {
      return res.status(401).json({ message: 'Invalid OTP' })
    }

    if (new Date() > new Date(user.otp_expires_at)) {
      return res.status(401).json({ message: 'OTP expired' })
    }

    await UserModel.clearOtp(user.user_id)

    const token = generateToken({
      user_id: user.user_id,
      mobile: user.mobile
    })
    console.log(`The token passed from the .env is: ${token}`)

    // ✅ SET HTTP-ONLY COOKIE
    res.cookie('access_token', token, {
      httpOnly: true, // cannot be accessed by JS
      secure: false, // true in production (HTTPS)
      sameSite: 'lax', // protects CSRF
      maxAge: 7 * 24 * 60 * 60 * 1000 // 7 hour
    })
    const fullUser = await UserModel.findById(user.user_id)
    // return res.json({
    //   success: true,
    //   user: {
    //     user_id: user.user_id,
    //     mobile: user.mobile
    //   }
    return res.json({
      success: true,
      user: fullUser
    })
  } catch (err) {
    console.error(err)
    res.status(500).json({ message: 'Server error' })
  }
}

/**
 * UPDATE USER PROFILE (Name)
 */
exports.updateProfile = async (req, res) => {
  try {
    const userId = req.user.user_id
    const { name, email, diet } = req.body

    // 1. Mandatory Name Validation
    if (!name || name.trim() === '') {
      return res.status(400).json({ message: 'Name is required' })
    }

    // 2. Mandatory Diet Validation
    if (!diet || !['Veg', 'Non-Veg'].includes(diet)) {
      return res.status(400).json({ message: 'Please select Veg or Non-Veg' })
    }

    // 3. Email is optional, so we just trim it if it exists
    const safeEmail = email ? email.trim() : null

    const success = await UserModel.updateProfile(
      userId,
      name.trim(),
      safeEmail,
      diet
    )

    if (!success) {
      return res.status(400).json({ message: 'Failed to update profile' })
    }

    // Fetch the fresh data to send back to React
    const freshUser = await UserModel.findById(userId)

    res.json({
      success: true,
      message: 'Profile updated successfully',
      user: freshUser
    })
  } catch (err) {
    console.error('Update profile error:', err)
    res.status(500).json({ message: 'Server error' })
  }
}

/**
 * GET CURRENT USER (Fresh from DB)
 */
exports.getMe = async (req, res) => {
  try {
    // req.user.user_id comes from your authMiddleware token
    const freshUser = await UserModel.findById(req.user.user_id)

    if (!freshUser) {
      return res.status(404).json({ message: 'User not found' })
    }

    res.json({
      success: true,
      user: freshUser // 👉 This includes the name and diet!
    })
  } catch (err) {
    console.error('Get Me error:', err)
    res.status(500).json({ message: 'Server error' })
  }
}

/**
 * LOGOUT USER (Clears the HTTP-only cookie)
 */
exports.logout = (req, res) => {
  try {
    res.clearCookie('access_token', {
      httpOnly: true,
      secure: false, // Must match the settings you used when creating it
      sameSite: 'lax'
    })

    return res.json({ success: true, message: 'Logged out successfully' })
  } catch (err) {
    console.error('Logout error:', err)
    res.status(500).json({ message: 'Server error during logout' })
  }
}
