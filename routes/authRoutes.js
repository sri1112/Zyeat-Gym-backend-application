const express = require("express");
const router = express.Router();
const authController = require("../controllers/authController");
const auth = require("../middleware/authMiddleware");

router.post("/send-otp", authController.sendOtp);
router.post("/verify-otp", authController.verifyOtp);
router.post("/logout", authController.logout);
router.put("/profile", auth, authController.updateProfile);
router.get("/me", auth, authController.getMe);



router.get("/me", auth, (req, res) => {
  res.json({
    success: true,
    user: req.user
  });
});

module.exports = router;
