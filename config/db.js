const mysql = require('mysql2/promise')

const db = mysql.createPool({
  host: process.env.DB_HOST,
  user: process.env.DB_USER,
  password: process.env.DB_PASSWORD,
  database: process.env.DB_NAME,
  port: Number(process.env.DB_PORT || 3306),

  waitForConnections: true,
  connectionLimit: 10,
  queueLimit: 0
})

async function checkConnection () {
  try {
    const connection = await db.getConnection()

    console.log('Connected to MySQL database successfully')
    console.log('Database:', process.env.DB_NAME)

    connection.release()
  } catch (err) {
    console.error('Database connection failed:', {
      message: err.message,
      code: err.code,
      host: process.env.DB_HOST,
      user: process.env.DB_USER,
      database: process.env.DB_NAME,
      passwordLoaded: Boolean(process.env.DB_PASSWORD)
    })
  }
}

checkConnection()

module.exports = db
