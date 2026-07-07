require('dotenv').config()
const express = require('express')
const bodyParser = require('body-parser')
const cors = require('cors')
const path = require('path')
const http = require('http')
const cookieParser = require('cookie-parser')

// Import other route files
const authRoutes = require('./routes/authRoutes')
const productRoutes = require('./routes/productRoutes')
const planRoutes = require('./routes/planRoutes')
const cartRoutes = require('./routes/cartRoutes')
const orderRoutes = require('./routes/orderRoutes')
const paymentRoutes = require('./routes/paymentRoutes')
const subscriptionRoutes = require('./routes/subscriptionRoutes')
const reportRoutes = require('./routes/reportRoutes')

const app = express()
const port = 3001

//cron
require('./cron/subscriptionCron')
// Middleware
app.use(express.json())
app.use(bodyParser.json())
app.use(
  cors({
    origin: 'http://localhost:3000',
    credentials: true // REQUIRED for cookies
  })
)
app.use(cookieParser())
app.use('/uploads', express.static(path.join(__dirname, 'uploads')))

// Use API routes
app.use('/api/auth', authRoutes)
app.use('/api/products', productRoutes)
app.use('/api/plans', planRoutes)
app.use('/api/cart', cartRoutes)
app.use('/api/orders', orderRoutes)
app.use('/api/payments', paymentRoutes)
app.use('/api/subscriptions', subscriptionRoutes)
app.use('/api/reports', reportRoutes)

// Access the token using process.env
// Change this to match the EXACT name inside your .env file
const token = process.env.JWT_SECRET

console.log(`The token passed from the .env is: ${token}`)

// HTTP Server
const server = http.createServer(app)

// Start the server
server.listen(port, () => {
  console.log(`Server running on http://localhost:${port}`)
})
