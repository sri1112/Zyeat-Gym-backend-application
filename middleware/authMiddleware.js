// const { verifyToken } = require("../utils/jwt");

// module.exports = (req, res, next) => {
//   const token = req.cookies.access_token;

//   if (!token) {
//     return res.status(401).json({ message: "Unauthorized" });
//   }

//   try {
//     const decoded = verifyToken(token);
//     req.user = decoded;
//     next();
//   } catch (err) {
//     return res.status(401).json({ message: "Invalid or expired token" });
//   }
// };

const { verifyToken } = require('../utils/jwt')

module.exports = (req, res, next) => {
  let token = req.cookies.access_token

  if (!token && req.headers.authorization) {
    token = req.headers.authorization.replace('Bearer ', '')
  }

  if (!token) {
    return res.status(401).json({
      message: 'Unauthorized'
    })
  }

  try {
    const decoded = verifyToken(token)

    req.user = decoded

    next()
  } catch (err) {
    return res.status(401).json({
      message: 'Invalid or Expired Token'
    })
  }
}
