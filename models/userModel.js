const db = require('../config/db')

class UserModel {
  static async findByMobile (mobile) {
    const [rows] = await db.query(
      'SELECT * FROM users WHERE mobile = ? AND status = 1',
      [mobile]
    )
    return rows[0]
  }

  static async createWithOtp (mobile, otp, expiry) {
    const [result] = await db.query(
      'INSERT INTO users (mobile, otp, otp_expires_at) VALUES (?, ?, ?)',
      [mobile, otp, expiry]
    )
    return result.insertId
  }

  static async updateOtp (mobile, otp, expiry) {
    await db.query(
      'UPDATE users SET otp = ?, otp_expires_at = ? WHERE mobile = ?',
      [otp, expiry, mobile]
    )
  }

  static async clearOtp (userId) {
    await db.query(
      'UPDATE users SET otp = NULL, otp_expires_at = NULL WHERE user_id = ?',
      [userId]
    )
  }

  // Inside class UserModel
  static async updateProfile (userId, name, email, diet) {
    const [result] = await db.query(
      'UPDATE users SET name = ?, email = ?, diet = ? WHERE user_id = ?',
      [name, email, diet, userId]
    )
    return result.affectedRows > 0
  }

  // models/userModel.js
  static async findById (userId) {
    const [rows] = await db.query(
      // 👉 LOOK HERE: Ensure email and diet are exactly here!
      'SELECT user_id, name, mobile, email, diet, status FROM users WHERE user_id = ?',
      [userId]
    )
    return rows[0]
  }
}

module.exports = UserModel
