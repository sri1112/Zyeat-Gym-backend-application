const mysql = require('mysql2/promise');

// Create a MySQL connection pool
const db = mysql.createPool({
  host: 'localhost',
  user: 'root',
  password: '',
  database: 'zyeat',
});

// Check connection and log any errors (This should be an async function
async function checkConnection() {
  try {
    const connection = await db.getConnection();
    console.log("Connected to MySQL database using connection pool");
    connection.release(); // Release the connection back to the pool
  } catch (err) {
    console.error("Error connecting to database:", err);
  }
}

// Call the checkConnection function to ensure connection is successful
checkConnection();

// Export the pool for use in other files
module.exports = db;
