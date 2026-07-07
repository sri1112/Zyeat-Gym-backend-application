-- phpMyAdmin SQL Dump
-- version 5.2.1
-- https://www.phpmyadmin.net/
--
-- Host: 127.0.0.1:3306
-- Generation Time: Jul 07, 2026 at 11:41 AM
-- Server version: 9.1.0
-- PHP Version: 8.1.31

SET SQL_MODE = "NO_AUTO_VALUE_ON_ZERO";
START TRANSACTION;
SET time_zone = "+00:00";


/*!40101 SET @OLD_CHARACTER_SET_CLIENT=@@CHARACTER_SET_CLIENT */;
/*!40101 SET @OLD_CHARACTER_SET_RESULTS=@@CHARACTER_SET_RESULTS */;
/*!40101 SET @OLD_COLLATION_CONNECTION=@@COLLATION_CONNECTION */;
/*!40101 SET NAMES utf8mb4 */;

--
-- Database: `zyeat`
--

DELIMITER $$
--
-- Procedures
--
DROP PROCEDURE IF EXISTS `sp_cart_to_order`$$
CREATE DEFINER=`root`@`localhost` PROCEDURE `sp_cart_to_order` (IN `p_cart_id` BIGINT, IN `p_user_id` BIGINT, IN `p_created_by` BIGINT)   BEGIN

    DECLARE v_total DECIMAL(10,2);

    SELECT SUM(total_amount)
      INTO v_total
    FROM cart_product_mapping
    WHERE cart_id = p_cart_id
      AND status='ACTIVE';

    INSERT INTO orders
    (
        order_number,
        user_id,
        cart_id,
        subtotal,
        grand_total,
        created_on
    )
    VALUES
    (
        fn_generate_order_no(),
        p_user_id,
        p_cart_id,
        IFNULL(v_total,0),
        IFNULL(v_total,0),
        p_created_by
    );

    UPDATE cart
    SET status='ORDERED'
    WHERE cart_id=p_cart_id;

END$$

DROP PROCEDURE IF EXISTS `sp_complete_subscription`$$
CREATE DEFINER=`root`@`localhost` PROCEDURE `sp_complete_subscription` (IN `p_subscription_id` BIGINT)   BEGIN

UPDATE subscriptions
SET
status='COMPLETED',
completed_days=total_days,
remaining_days=0
WHERE subscription_id=p_subscription_id;

END$$

DROP PROCEDURE IF EXISTS `sp_consume_meal`$$
CREATE DEFINER=`root`@`localhost` PROCEDURE `sp_consume_meal` (IN `p_mapping` BIGINT)   BEGIN

UPDATE subscription_product_mapping
SET status='CONSUMED'
WHERE mapping_id=p_mapping;

UPDATE subscriptions s
JOIN subscription_product_mapping sp
ON s.subscription_id=sp.subscription_id
SET
completed_days=completed_days+1,
remaining_days=GREATEST(remaining_days-1,0)
WHERE sp.mapping_id=p_mapping;

END$$

DROP PROCEDURE IF EXISTS `sp_expire_old_subscriptions`$$
CREATE DEFINER=`root`@`localhost` PROCEDURE `sp_expire_old_subscriptions` ()   BEGIN

UPDATE subscriptions
SET status='EXPIRED'
WHERE end_date<CURDATE()
AND status='ACTIVE';

END$$

DROP PROCEDURE IF EXISTS `sp_extend_subscription_for_missed_day`$$
CREATE DEFINER=`root`@`localhost` PROCEDURE `sp_extend_subscription_for_missed_day` (IN `p_subscription_id` BIGINT)   BEGIN

    UPDATE subscriptions
    SET
        end_date = DATE_ADD(end_date, INTERVAL 1 DAY),
        remaining_days = remaining_days + 1
    WHERE subscription_id = p_subscription_id;

END$$

DROP PROCEDURE IF EXISTS `sp_generate_subscription_schedule`$$
CREATE DEFINER=`root`@`localhost` PROCEDURE `sp_generate_subscription_schedule` (IN `p_subscription_id` BIGINT, IN `p_product_pre` BIGINT, IN `p_product_post` BIGINT, IN `p_start_date` DATE, IN `p_total_days` INT, IN `p_created_by` BIGINT)   BEGIN
    DECLARE v_day INT DEFAULT 0;

    WHILE v_day < p_total_days DO

        INSERT INTO subscription_product_mapping
        (
            subscription_id,
            product_id,
            delivery_date,
            period,
            quantity,
            unit_price,
            total_amount,
            created_on
        )
        VALUES
        (
            p_subscription_id,
            p_product_pre,
            DATE_ADD(p_start_date,INTERVAL v_day DAY),
            'PRE_WORKOUT',
            1,
            0,
            0,
            p_created_by
        );

        INSERT INTO subscription_product_mapping
        (
            subscription_id,
            product_id,
            delivery_date,
            period,
            quantity,
            unit_price,
            total_amount,
            created_on
        )
        VALUES
        (
            p_subscription_id,
            p_product_post,
            DATE_ADD(p_start_date,INTERVAL v_day DAY),
            'POST_WORKOUT',
            1,
            0,
            0,
            p_created_by
        );

        SET v_day = v_day + 1;

    END WHILE;

END$$

DROP PROCEDURE IF EXISTS `sp_miss_meal`$$
CREATE DEFINER=`root`@`localhost` PROCEDURE `sp_miss_meal` (IN `p_mapping` BIGINT)   BEGIN

UPDATE subscription_product_mapping
SET status='MISSED'
WHERE mapping_id=p_mapping;

UPDATE subscriptions s
JOIN subscription_product_mapping sp
ON s.subscription_id=sp.subscription_id
SET
end_date=DATE_ADD(end_date,INTERVAL 1 DAY),
remaining_days=remaining_days+1
WHERE sp.mapping_id=p_mapping;

END$$

DROP PROCEDURE IF EXISTS `sp_order_to_subscription`$$
CREATE DEFINER=`root`@`localhost` PROCEDURE `sp_order_to_subscription` (IN `p_order_id` BIGINT, IN `p_user_id` BIGINT, IN `p_plan_id` BIGINT, IN `p_total_days` INT, IN `p_created_by` BIGINT)   BEGIN

    INSERT INTO subscriptions
    (
        subscription_no,
        user_id,
        plan_id,
        order_id,
        start_date,
        end_date,
        total_days,
        remaining_days,
        created_on
    )
    VALUES
    (
        fn_generate_subscription_no(),
        p_user_id,
        p_plan_id,
        p_order_id,
        CURDATE(),
        DATE_ADD(CURDATE(),INTERVAL p_total_days-1 DAY),
        p_total_days,
        p_total_days,
        p_created_by
    );

END$$

DROP PROCEDURE IF EXISTS `sp_regenerate_missed_day`$$
CREATE DEFINER=`root`@`localhost` PROCEDURE `sp_regenerate_missed_day` (IN `p_subscription_id` BIGINT)   BEGIN

    INSERT INTO subscription_product_mapping
    (
        subscription_id,
        product_id,
        delivery_date,
        period,
        quantity,
        unit_price,
        total_amount,
        created_on
    )
    SELECT
        subscription_id,
        product_id,
        DATE_ADD(MAX(delivery_date),INTERVAL 1 DAY),
        period,
        quantity,
        unit_price,
        total_amount,
        1
    FROM subscription_product_mapping
    WHERE subscription_id=p_subscription_id
    GROUP BY subscription_id,product_id,period,quantity,unit_price,total_amount;

END$$

DROP PROCEDURE IF EXISTS `sp_skip_meal`$$
CREATE DEFINER=`root`@`localhost` PROCEDURE `sp_skip_meal` (IN `p_mapping` BIGINT)   BEGIN

UPDATE subscription_product_mapping
SET status='SKIPPED'
WHERE mapping_id=p_mapping;

END$$

--
-- Functions
--
DROP FUNCTION IF EXISTS `fn_generate_order_no`$$
CREATE DEFINER=`root`@`localhost` FUNCTION `fn_generate_order_no` () RETURNS VARCHAR(50) CHARSET utf8mb4 DETERMINISTIC BEGIN
    RETURN CONCAT('ORD', DATE_FORMAT(NOW(),'%Y%m%d%H%i%s'));
END$$

DROP FUNCTION IF EXISTS `fn_generate_subscription_no`$$
CREATE DEFINER=`root`@`localhost` FUNCTION `fn_generate_subscription_no` () RETURNS VARCHAR(50) CHARSET utf8mb4 DETERMINISTIC BEGIN
    RETURN CONCAT('SUB', DATE_FORMAT(NOW(),'%Y%m%d%H%i%s'));
END$$

DELIMITER ;

-- --------------------------------------------------------

--
-- Table structure for table `cart`
--

DROP TABLE IF EXISTS `cart`;
CREATE TABLE IF NOT EXISTS `cart` (
  `cart_id` bigint NOT NULL AUTO_INCREMENT,
  `user_id` bigint NOT NULL,
  `gym_id` bigint DEFAULT NULL,
  `status` enum('ACTIVE','ORDERED','EXPIRED') DEFAULT 'ACTIVE',
  `created_at` datetime DEFAULT CURRENT_TIMESTAMP,
  `created_on` bigint DEFAULT NULL,
  `updated_at` datetime DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
  `updated_on` bigint DEFAULT NULL,
  `plan_id` bigint NOT NULL,
  PRIMARY KEY (`cart_id`),
  KEY `idx_cart_user` (`user_id`),
  KEY `idx_cart_status` (`status`)
) ENGINE=InnoDB AUTO_INCREMENT=20 DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;

--
-- Dumping data for table `cart`
--

INSERT INTO `cart` (`cart_id`, `user_id`, `gym_id`, `status`, `created_at`, `created_on`, `updated_at`, `updated_on`, `plan_id`) VALUES
(2, 3, NULL, 'ORDERED', '2026-06-26 16:42:19', 1, '2026-06-26 16:49:03', 3, 0),
(3, 3, NULL, 'ORDERED', '2026-06-26 16:46:12', 1, '2026-06-28 17:57:31', 3, 0),
(4, 3, NULL, 'ORDERED', '2026-06-28 17:59:53', 3, '2026-06-28 18:32:10', 3, 0),
(5, 3, NULL, 'ORDERED', '2026-06-28 18:32:38', 3, '2026-06-29 10:41:08', 3, 0),
(6, 3, NULL, 'ORDERED', '2026-06-29 12:05:54', 3, '2026-07-06 12:55:46', 3, 0),
(7, 3, NULL, 'ORDERED', '2026-07-06 13:09:10', 3, '2026-07-06 13:11:44', 3, 0),
(8, 3, NULL, 'ORDERED', '2026-07-06 13:24:33', 3, '2026-07-06 13:25:15', 3, 0),
(9, 3, NULL, 'ORDERED', '2026-07-06 13:35:56', 3, '2026-07-06 13:36:34', 3, 0),
(10, 3, NULL, 'ORDERED', '2026-07-06 16:05:55', 3, '2026-07-07 10:55:57', 3, 1),
(11, 3, NULL, 'ORDERED', '2026-07-07 11:00:45', 3, '2026-07-07 11:01:24', 3, 1),
(12, 3, NULL, 'ORDERED', '2026-07-07 11:48:46', 3, '2026-07-07 11:49:30', 3, 1),
(13, 3, NULL, 'ORDERED', '2026-07-07 12:26:12', 3, '2026-07-07 12:26:48', 3, 1),
(14, 3, NULL, 'ORDERED', '2026-07-07 12:29:02', 3, '2026-07-07 12:30:13', 3, 1),
(15, 3, NULL, 'ORDERED', '2026-07-07 12:32:48', 3, '2026-07-07 12:33:37', 3, 1),
(16, 3, NULL, 'ORDERED', '2026-07-07 12:35:05', 3, '2026-07-07 12:35:37', 3, 1),
(17, 3, NULL, 'ORDERED', '2026-07-07 13:17:52', 3, '2026-07-07 13:18:25', 3, 1),
(18, 3, NULL, 'ORDERED', '2026-07-07 13:19:46', 3, '2026-07-07 13:21:19', 3, 1),
(19, 3, NULL, 'ORDERED', '2026-07-07 14:46:18', 3, '2026-07-07 15:13:24', 3, 1);

--
-- Triggers `cart`
--
DROP TRIGGER IF EXISTS `trg_cart_delete`;
DELIMITER $$
CREATE TRIGGER `trg_cart_delete` BEFORE DELETE ON `cart` FOR EACH ROW BEGIN
 INSERT INTO cart_archive
 SELECT *,CURRENT_TIMESTAMP
 FROM cart
 WHERE cart_id=OLD.cart_id;
END
$$
DELIMITER ;
DROP TRIGGER IF EXISTS `trg_cart_insert`;
DELIMITER $$
CREATE TRIGGER `trg_cart_insert` AFTER INSERT ON `cart` FOR EACH ROW BEGIN
 INSERT INTO cart_audit
 (cart_id,action_type,new_status,action_by)
 VALUES
 (NEW.cart_id,'INSERT',NEW.status,NEW.created_on);
END
$$
DELIMITER ;
DROP TRIGGER IF EXISTS `trg_cart_update`;
DELIMITER $$
CREATE TRIGGER `trg_cart_update` AFTER UPDATE ON `cart` FOR EACH ROW BEGIN
 INSERT INTO cart_audit
 (cart_id,action_type,old_status,new_status,action_by)
 VALUES
 (NEW.cart_id,'UPDATE',OLD.status,NEW.status,NEW.updated_on);
END
$$
DELIMITER ;

-- --------------------------------------------------------

--
-- Table structure for table `cart_archive`
--

DROP TABLE IF EXISTS `cart_archive`;
CREATE TABLE IF NOT EXISTS `cart_archive` (
  `cart_id` bigint NOT NULL AUTO_INCREMENT,
  `user_id` bigint NOT NULL,
  `gym_id` bigint DEFAULT NULL,
  `status` enum('ACTIVE','ORDERED','EXPIRED') DEFAULT 'ACTIVE',
  `created_at` datetime DEFAULT CURRENT_TIMESTAMP,
  `created_on` bigint DEFAULT NULL,
  `updated_at` datetime DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
  `updated_on` bigint DEFAULT NULL,
  `archived_at` datetime DEFAULT CURRENT_TIMESTAMP,
  PRIMARY KEY (`cart_id`),
  KEY `idx_cart_user` (`user_id`),
  KEY `idx_cart_status` (`status`)
) ENGINE=InnoDB AUTO_INCREMENT=2 DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;

--
-- Dumping data for table `cart_archive`
--

INSERT INTO `cart_archive` (`cart_id`, `user_id`, `gym_id`, `status`, `created_at`, `created_on`, `updated_at`, `updated_on`, `archived_at`) VALUES
(1, 1, NULL, 'ACTIVE', '2026-06-26 16:33:58', 1, '2026-06-26 16:33:58', NULL, '2026-06-26 16:42:04');

-- --------------------------------------------------------

--
-- Table structure for table `cart_audit`
--

DROP TABLE IF EXISTS `cart_audit`;
CREATE TABLE IF NOT EXISTS `cart_audit` (
  `audit_id` bigint NOT NULL AUTO_INCREMENT,
  `cart_id` bigint DEFAULT NULL,
  `action_type` varchar(20) DEFAULT NULL,
  `old_status` varchar(30) DEFAULT NULL,
  `new_status` varchar(30) DEFAULT NULL,
  `action_by` bigint DEFAULT NULL,
  `action_date` datetime DEFAULT CURRENT_TIMESTAMP,
  PRIMARY KEY (`audit_id`)
) ENGINE=InnoDB AUTO_INCREMENT=50 DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;

--
-- Dumping data for table `cart_audit`
--

INSERT INTO `cart_audit` (`audit_id`, `cart_id`, `action_type`, `old_status`, `new_status`, `action_by`, `action_date`) VALUES
(1, 1, 'INSERT', NULL, 'ACTIVE', 1, '2026-06-26 16:33:58'),
(2, 2, 'INSERT', NULL, 'ACTIVE', 1, '2026-06-26 16:42:19'),
(3, 3, 'INSERT', NULL, 'ACTIVE', 1, '2026-06-26 16:46:12'),
(4, 2, 'UPDATE', 'ACTIVE', 'ACTIVE', NULL, '2026-06-26 16:47:10'),
(5, 3, 'UPDATE', 'ACTIVE', 'ACTIVE', NULL, '2026-06-26 16:47:15'),
(6, 2, 'UPDATE', 'ACTIVE', 'ORDERED', 3, '2026-06-26 16:49:03'),
(7, 3, 'UPDATE', 'ACTIVE', 'ORDERED', 3, '2026-06-28 17:57:31'),
(8, 4, 'INSERT', NULL, 'ACTIVE', 3, '2026-06-28 17:59:53'),
(9, 4, 'UPDATE', 'ACTIVE', 'ORDERED', 3, '2026-06-28 18:32:10'),
(10, 5, 'INSERT', NULL, 'ACTIVE', 3, '2026-06-28 18:32:38'),
(11, 5, 'UPDATE', 'ACTIVE', 'ORDERED', 3, '2026-06-29 10:41:08'),
(12, 6, 'INSERT', NULL, 'ACTIVE', 3, '2026-06-29 12:05:54'),
(13, 6, 'UPDATE', 'ACTIVE', 'ORDERED', 3, '2026-07-06 12:55:46'),
(14, 7, 'INSERT', NULL, 'ACTIVE', 3, '2026-07-06 13:09:10'),
(15, 7, 'UPDATE', 'ACTIVE', 'ORDERED', 3, '2026-07-06 13:11:44'),
(16, 8, 'INSERT', NULL, 'ACTIVE', 3, '2026-07-06 13:24:33'),
(17, 8, 'UPDATE', 'ACTIVE', 'ORDERED', 3, '2026-07-06 13:25:15'),
(18, 9, 'INSERT', NULL, 'ACTIVE', 3, '2026-07-06 13:35:56'),
(19, 9, 'UPDATE', 'ACTIVE', 'ORDERED', 3, '2026-07-06 13:36:34'),
(20, 10, 'INSERT', NULL, 'ACTIVE', 3, '2026-07-06 16:05:55'),
(21, 10, 'UPDATE', 'ACTIVE', 'ACTIVE', 3, '2026-07-06 16:05:55'),
(22, 10, 'UPDATE', 'ACTIVE', 'ORDERED', 3, '2026-07-07 10:55:57'),
(23, 11, 'INSERT', NULL, 'ACTIVE', 3, '2026-07-07 11:00:45'),
(24, 11, 'UPDATE', 'ACTIVE', 'ACTIVE', 3, '2026-07-07 11:00:45'),
(25, 11, 'UPDATE', 'ACTIVE', 'ORDERED', 3, '2026-07-07 11:01:24'),
(26, 12, 'INSERT', NULL, 'ACTIVE', 3, '2026-07-07 11:48:46'),
(27, 12, 'UPDATE', 'ACTIVE', 'ACTIVE', 3, '2026-07-07 11:48:47'),
(28, 12, 'UPDATE', 'ACTIVE', 'ORDERED', 3, '2026-07-07 11:49:30'),
(29, 13, 'INSERT', NULL, 'ACTIVE', 3, '2026-07-07 12:26:12'),
(30, 13, 'UPDATE', 'ACTIVE', 'ACTIVE', 3, '2026-07-07 12:26:12'),
(31, 13, 'UPDATE', 'ACTIVE', 'ORDERED', 3, '2026-07-07 12:26:48'),
(32, 14, 'INSERT', NULL, 'ACTIVE', 3, '2026-07-07 12:29:02'),
(33, 14, 'UPDATE', 'ACTIVE', 'ACTIVE', 3, '2026-07-07 12:29:03'),
(34, 14, 'UPDATE', 'ACTIVE', 'ORDERED', 3, '2026-07-07 12:30:13'),
(35, 15, 'INSERT', NULL, 'ACTIVE', 3, '2026-07-07 12:32:48'),
(36, 15, 'UPDATE', 'ACTIVE', 'ACTIVE', 3, '2026-07-07 12:32:49'),
(37, 15, 'UPDATE', 'ACTIVE', 'ORDERED', 3, '2026-07-07 12:33:37'),
(38, 16, 'INSERT', NULL, 'ACTIVE', 3, '2026-07-07 12:35:05'),
(39, 16, 'UPDATE', 'ACTIVE', 'ACTIVE', 3, '2026-07-07 12:35:05'),
(40, 16, 'UPDATE', 'ACTIVE', 'ORDERED', 3, '2026-07-07 12:35:37'),
(41, 17, 'INSERT', NULL, 'ACTIVE', 3, '2026-07-07 13:17:52'),
(42, 17, 'UPDATE', 'ACTIVE', 'ACTIVE', 3, '2026-07-07 13:17:52'),
(43, 17, 'UPDATE', 'ACTIVE', 'ORDERED', 3, '2026-07-07 13:18:25'),
(44, 18, 'INSERT', NULL, 'ACTIVE', 3, '2026-07-07 13:19:46'),
(45, 18, 'UPDATE', 'ACTIVE', 'ACTIVE', 3, '2026-07-07 13:19:46'),
(46, 18, 'UPDATE', 'ACTIVE', 'ORDERED', 3, '2026-07-07 13:21:19'),
(47, 19, 'INSERT', NULL, 'ACTIVE', 3, '2026-07-07 14:46:18'),
(48, 19, 'UPDATE', 'ACTIVE', 'ACTIVE', 3, '2026-07-07 14:46:19'),
(49, 19, 'UPDATE', 'ACTIVE', 'ORDERED', 3, '2026-07-07 15:13:24');

-- --------------------------------------------------------

--
-- Table structure for table `cart_product_mapping`
--

DROP TABLE IF EXISTS `cart_product_mapping`;
CREATE TABLE IF NOT EXISTS `cart_product_mapping` (
  `mapping_id` bigint NOT NULL AUTO_INCREMENT,
  `cart_id` bigint NOT NULL,
  `product_id` bigint NOT NULL,
  `plan_id` bigint NOT NULL,
  `selected_date` date NOT NULL,
  `period` enum('PRE_WORKOUT','POST_WORKOUT') NOT NULL,
  `quantity` int NOT NULL DEFAULT '1',
  `unit_price` decimal(10,2) NOT NULL,
  `total_amount` decimal(10,2) NOT NULL,
  `status` enum('ACTIVE','REMOVED') DEFAULT 'ACTIVE',
  `created_at` datetime DEFAULT CURRENT_TIMESTAMP,
  `created_on` bigint DEFAULT NULL,
  `updated_at` datetime DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
  `updated_on` bigint DEFAULT NULL,
  PRIMARY KEY (`mapping_id`),
  KEY `idx_cart` (`cart_id`),
  KEY `idx_product` (`product_id`),
  KEY `idx_plan` (`plan_id`),
  KEY `idx_date` (`selected_date`),
  KEY `idx_cart_product_period` (`period`)
) ENGINE=InnoDB AUTO_INCREMENT=93 DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;

--
-- Dumping data for table `cart_product_mapping`
--

INSERT INTO `cart_product_mapping` (`mapping_id`, `cart_id`, `product_id`, `plan_id`, `selected_date`, `period`, `quantity`, `unit_price`, `total_amount`, `status`, `created_at`, `created_on`, `updated_at`, `updated_on`) VALUES
(43, 6, 37, 1, '2026-07-06', 'PRE_WORKOUT', 10, 6.00, 60.00, 'ACTIVE', '2026-07-06 12:51:04', 3, '2026-07-06 12:51:04', NULL),
(44, 6, 37, 1, '2026-07-07', 'PRE_WORKOUT', 10, 6.00, 60.00, 'ACTIVE', '2026-07-06 12:51:18', 3, '2026-07-06 12:51:18', NULL),
(45, 6, 31, 1, '2026-07-08', 'PRE_WORKOUT', 10, 3.00, 30.00, 'ACTIVE', '2026-07-06 12:51:34', 3, '2026-07-06 12:51:34', NULL),
(46, 7, 37, 2, '2026-07-06', 'POST_WORKOUT', 10, 6.00, 60.00, 'ACTIVE', '2026-07-06 13:09:10', 3, '2026-07-06 13:09:10', NULL),
(47, 7, 37, 2, '2026-07-07', 'PRE_WORKOUT', 10, 6.00, 60.00, 'ACTIVE', '2026-07-06 13:09:24', 3, '2026-07-06 13:09:24', NULL),
(48, 7, 37, 2, '2026-07-06', 'PRE_WORKOUT', 10, 6.00, 60.00, 'ACTIVE', '2026-07-06 13:09:40', 3, '2026-07-06 13:09:40', NULL),
(49, 7, 37, 2, '2026-07-08', 'PRE_WORKOUT', 10, 6.00, 60.00, 'ACTIVE', '2026-07-06 13:10:04', 3, '2026-07-06 13:10:04', NULL),
(50, 7, 30, 2, '2026-07-09', 'PRE_WORKOUT', 100, 25.00, 2500.00, 'ACTIVE', '2026-07-06 13:10:33', 3, '2026-07-06 13:10:33', NULL),
(51, 7, 36, 2, '2026-07-10', 'PRE_WORKOUT', 10, 8.00, 80.00, 'ACTIVE', '2026-07-06 13:10:50', 3, '2026-07-06 13:10:50', NULL),
(52, 7, 36, 2, '2026-07-11', 'PRE_WORKOUT', 10, 8.00, 80.00, 'ACTIVE', '2026-07-06 13:11:01', 3, '2026-07-06 13:11:01', NULL),
(53, 7, 31, 2, '2026-07-12', 'PRE_WORKOUT', 10, 3.00, 30.00, 'ACTIVE', '2026-07-06 13:11:15', 3, '2026-07-06 13:11:15', NULL),
(54, 8, 37, 1, '2026-07-06', 'PRE_WORKOUT', 10, 6.00, 60.00, 'ACTIVE', '2026-07-06 13:24:33', 3, '2026-07-06 13:24:33', NULL),
(55, 8, 36, 1, '2026-07-07', 'PRE_WORKOUT', 10, 8.00, 80.00, 'ACTIVE', '2026-07-06 13:24:52', 3, '2026-07-06 13:24:52', NULL),
(56, 8, 36, 1, '2026-07-08', 'PRE_WORKOUT', 10, 8.00, 80.00, 'ACTIVE', '2026-07-06 13:25:02', 3, '2026-07-06 13:25:02', NULL),
(57, 9, 37, 1, '2026-07-06', 'PRE_WORKOUT', 10, 6.00, 60.00, 'ACTIVE', '2026-07-06 13:35:56', 3, '2026-07-06 13:35:56', NULL),
(58, 9, 36, 1, '2026-07-07', 'PRE_WORKOUT', 10, 8.00, 80.00, 'ACTIVE', '2026-07-06 13:36:08', 3, '2026-07-06 13:36:08', NULL),
(59, 9, 35, 1, '2026-07-08', 'PRE_WORKOUT', 10, 8.00, 80.00, 'ACTIVE', '2026-07-06 13:36:21', 3, '2026-07-06 13:36:21', NULL),
(60, 10, 37, 1, '2026-07-06', 'PRE_WORKOUT', 10, 6.00, 60.00, 'ACTIVE', '2026-07-06 16:05:55', 3, '2026-07-06 16:05:55', NULL),
(61, 10, 36, 1, '2026-07-07', 'PRE_WORKOUT', 10, 8.00, 80.00, 'ACTIVE', '2026-07-06 16:06:06', 3, '2026-07-06 16:06:06', NULL),
(62, 10, 35, 1, '2026-07-08', 'PRE_WORKOUT', 10, 8.00, 80.00, 'ACTIVE', '2026-07-06 16:06:17', 3, '2026-07-06 16:06:17', NULL),
(63, 10, 34, 1, '2026-07-06', 'PRE_WORKOUT', 10, 8.00, 80.00, 'ACTIVE', '2026-07-07 10:33:43', 3, '2026-07-07 10:33:43', NULL),
(64, 11, 30, 1, '2026-07-07', 'PRE_WORKOUT', 100, 25.00, 2500.00, 'ACTIVE', '2026-07-07 11:00:45', 3, '2026-07-07 11:00:45', NULL),
(65, 11, 37, 1, '2026-07-08', 'PRE_WORKOUT', 10, 6.00, 60.00, 'ACTIVE', '2026-07-07 11:00:58', 3, '2026-07-07 11:00:58', NULL),
(66, 11, 34, 1, '2026-07-09', 'PRE_WORKOUT', 10, 8.00, 80.00, 'ACTIVE', '2026-07-07 11:01:14', 3, '2026-07-07 11:01:14', NULL),
(67, 12, 37, 1, '2026-07-07', 'PRE_WORKOUT', 10, 6.00, 60.00, 'ACTIVE', '2026-07-07 11:48:47', 3, '2026-07-07 11:48:47', NULL),
(68, 12, 36, 1, '2026-07-08', 'PRE_WORKOUT', 10, 8.00, 80.00, 'ACTIVE', '2026-07-07 11:49:01', 3, '2026-07-07 11:49:01', NULL),
(69, 12, 31, 1, '2026-07-09', 'PRE_WORKOUT', 10, 3.00, 30.00, 'ACTIVE', '2026-07-07 11:49:12', 3, '2026-07-07 11:49:12', NULL),
(70, 13, 37, 1, '2026-07-07', 'PRE_WORKOUT', 10, 6.00, 60.00, 'ACTIVE', '2026-07-07 12:26:12', 3, '2026-07-07 12:26:12', NULL),
(71, 13, 36, 1, '2026-07-08', 'PRE_WORKOUT', 10, 8.00, 80.00, 'ACTIVE', '2026-07-07 12:26:20', 3, '2026-07-07 12:26:20', NULL),
(72, 13, 35, 1, '2026-07-09', 'PRE_WORKOUT', 10, 8.00, 80.00, 'ACTIVE', '2026-07-07 12:26:33', 3, '2026-07-07 12:26:33', NULL),
(73, 14, 37, 1, '2026-07-07', 'PRE_WORKOUT', 10, 6.00, 60.00, 'ACTIVE', '2026-07-07 12:29:03', 3, '2026-07-07 12:29:03', NULL),
(74, 14, 29, 1, '2026-07-08', 'PRE_WORKOUT', 100, 18.00, 1800.00, 'ACTIVE', '2026-07-07 12:29:25', 3, '2026-07-07 12:29:25', NULL),
(75, 14, 29, 1, '2026-07-09', 'PRE_WORKOUT', 100, 18.00, 1800.00, 'ACTIVE', '2026-07-07 12:29:37', 3, '2026-07-07 12:29:37', NULL),
(76, 15, 37, 1, '2026-07-07', 'PRE_WORKOUT', 10, 6.00, 60.00, 'ACTIVE', '2026-07-07 12:32:49', 3, '2026-07-07 12:32:49', NULL),
(77, 15, 36, 1, '2026-07-08', 'PRE_WORKOUT', 10, 8.00, 80.00, 'ACTIVE', '2026-07-07 12:33:06', 3, '2026-07-07 12:33:06', NULL),
(78, 15, 31, 1, '2026-07-09', 'PRE_WORKOUT', 10, 3.00, 30.00, 'ACTIVE', '2026-07-07 12:33:23', 3, '2026-07-07 12:33:23', NULL),
(79, 16, 37, 1, '2026-07-07', 'PRE_WORKOUT', 10, 6.00, 60.00, 'ACTIVE', '2026-07-07 12:35:05', 3, '2026-07-07 12:35:05', NULL),
(80, 16, 36, 1, '2026-07-08', 'PRE_WORKOUT', 10, 8.00, 80.00, 'ACTIVE', '2026-07-07 12:35:21', 3, '2026-07-07 12:35:21', NULL),
(81, 16, 34, 1, '2026-07-09', 'PRE_WORKOUT', 10, 8.00, 80.00, 'ACTIVE', '2026-07-07 12:35:30', 3, '2026-07-07 12:35:30', NULL),
(82, 17, 37, 1, '2026-07-07', 'PRE_WORKOUT', 10, 6.00, 60.00, 'ACTIVE', '2026-07-07 13:17:52', 3, '2026-07-07 13:17:52', NULL),
(83, 17, 36, 1, '2026-07-08', 'PRE_WORKOUT', 10, 8.00, 80.00, 'ACTIVE', '2026-07-07 13:18:10', 3, '2026-07-07 13:18:10', NULL),
(84, 17, 35, 1, '2026-07-09', 'PRE_WORKOUT', 10, 8.00, 80.00, 'ACTIVE', '2026-07-07 13:18:17', 3, '2026-07-07 13:18:17', NULL),
(85, 18, 37, 1, '2026-07-07', 'POST_WORKOUT', 10, 6.00, 60.00, 'ACTIVE', '2026-07-07 13:19:46', 3, '2026-07-07 13:19:46', NULL),
(86, 18, 36, 1, '2026-07-08', 'PRE_WORKOUT', 10, 8.00, 80.00, 'ACTIVE', '2026-07-07 13:19:57', 3, '2026-07-07 13:19:57', NULL),
(87, 18, 37, 1, '2026-07-08', 'POST_WORKOUT', 10, 6.00, 60.00, 'ACTIVE', '2026-07-07 13:20:28', 3, '2026-07-07 13:20:28', NULL),
(88, 18, 35, 1, '2026-07-09', 'POST_WORKOUT', 10, 8.00, 80.00, 'ACTIVE', '2026-07-07 13:20:50', 3, '2026-07-07 13:20:50', NULL),
(89, 19, 36, 1, '2026-07-07', 'PRE_WORKOUT', 10, 8.00, 80.00, 'ACTIVE', '2026-07-07 14:46:19', 3, '2026-07-07 14:46:19', NULL),
(90, 19, 36, 1, '2026-07-08', 'PRE_WORKOUT', 10, 8.00, 80.00, 'ACTIVE', '2026-07-07 14:46:35', 3, '2026-07-07 14:46:35', NULL),
(91, 19, 35, 1, '2026-07-09', 'PRE_WORKOUT', 20, 8.00, 160.00, 'ACTIVE', '2026-07-07 14:47:02', 3, '2026-07-07 14:47:34', 3),
(92, 19, 37, 1, '2026-07-08', 'PRE_WORKOUT', 10, 6.00, 60.00, 'ACTIVE', '2026-07-07 14:58:29', 3, '2026-07-07 14:58:29', NULL);

--
-- Triggers `cart_product_mapping`
--
DROP TRIGGER IF EXISTS `trg_cart_product_insert`;
DELIMITER $$
CREATE TRIGGER `trg_cart_product_insert` AFTER INSERT ON `cart_product_mapping` FOR EACH ROW BEGIN
 INSERT INTO cart_product_mapping_audit
(mapping_id,action_type,cart_id,product_id,plan_id,action_by)
VALUES
(NEW.mapping_id,'INSERT',NEW.cart_id,NEW.product_id,NEW.plan_id,NEW.created_on);
END
$$
DELIMITER ;

-- --------------------------------------------------------

--
-- Table structure for table `cart_product_mapping_archive`
--

DROP TABLE IF EXISTS `cart_product_mapping_archive`;
CREATE TABLE IF NOT EXISTS `cart_product_mapping_archive` (
  `mapping_id` bigint NOT NULL AUTO_INCREMENT,
  `cart_id` bigint NOT NULL,
  `product_id` bigint NOT NULL,
  `plan_id` bigint NOT NULL,
  `selected_date` date NOT NULL,
  `period` enum('PRE_WORKOUT','POST_WORKOUT') NOT NULL,
  `quantity` int DEFAULT '1',
  `unit_price` decimal(10,2) NOT NULL,
  `total_amount` decimal(10,2) NOT NULL,
  `status` enum('ACTIVE','REMOVED') DEFAULT 'ACTIVE',
  `created_at` datetime DEFAULT CURRENT_TIMESTAMP,
  `created_on` bigint DEFAULT NULL,
  `updated_at` datetime DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
  `updated_on` bigint DEFAULT NULL,
  `archived_at` datetime DEFAULT CURRENT_TIMESTAMP,
  PRIMARY KEY (`mapping_id`),
  KEY `idx_cart` (`cart_id`),
  KEY `idx_product` (`product_id`),
  KEY `idx_plan` (`plan_id`),
  KEY `idx_date` (`selected_date`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;

-- --------------------------------------------------------

--
-- Table structure for table `cart_product_mapping_audit`
--

DROP TABLE IF EXISTS `cart_product_mapping_audit`;
CREATE TABLE IF NOT EXISTS `cart_product_mapping_audit` (
  `audit_id` bigint NOT NULL AUTO_INCREMENT,
  `mapping_id` bigint DEFAULT NULL,
  `action_type` varchar(20) DEFAULT NULL,
  `cart_id` bigint DEFAULT NULL,
  `product_id` bigint DEFAULT NULL,
  `plan_id` bigint DEFAULT NULL,
  `action_by` bigint DEFAULT NULL,
  `action_date` datetime DEFAULT CURRENT_TIMESTAMP,
  PRIMARY KEY (`audit_id`)
) ENGINE=InnoDB AUTO_INCREMENT=90 DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;

--
-- Dumping data for table `cart_product_mapping_audit`
--

INSERT INTO `cart_product_mapping_audit` (`audit_id`, `mapping_id`, `action_type`, `cart_id`, `product_id`, `plan_id`, `action_by`, `action_date`) VALUES
(1, 1, 'INSERT', 1, 2, 1, 1, '2026-06-26 16:34:30'),
(2, 5, 'INSERT', 2, 6, 1, 1, '2026-06-26 16:48:31'),
(3, 6, 'INSERT', 3, 22, 2, 3, '2026-06-28 17:55:10'),
(4, 7, 'INSERT', 4, 37, 3, 3, '2026-06-28 17:59:53'),
(5, 8, 'INSERT', 4, 37, 1, 3, '2026-06-28 18:09:56'),
(6, 9, 'INSERT', 4, 37, 1, 3, '2026-06-28 18:19:45'),
(7, 10, 'INSERT', 4, 35, 2, 3, '2026-06-28 18:31:33'),
(8, 11, 'INSERT', 5, 31, 4, 3, '2026-06-28 18:33:04'),
(9, 12, 'INSERT', 5, 21, 2, 3, '2026-06-28 20:24:02'),
(10, 13, 'INSERT', 5, 35, 1, 3, '2026-06-28 20:25:11'),
(11, 14, 'INSERT', 5, 31, 2, 3, '2026-06-28 20:26:13'),
(12, 15, 'INSERT', 5, 37, 1, 3, '2026-06-29 10:38:41'),
(13, 16, 'INSERT', 6, 37, 2, 3, '2026-07-05 17:42:20'),
(14, 17, 'INSERT', 6, 36, 1, 3, '2026-07-05 17:44:11'),
(15, 18, 'INSERT', 6, 35, 1, 3, '2026-07-05 17:45:35'),
(16, 19, 'INSERT', 6, 34, 1, 3, '2026-07-05 17:58:48'),
(17, 20, 'INSERT', 6, 31, 1, 3, '2026-07-05 18:45:40'),
(18, 21, 'INSERT', 6, 34, 1, 3, '2026-07-05 19:06:24'),
(19, 22, 'INSERT', 6, 34, 1, 3, '2026-07-05 19:06:52'),
(20, 23, 'INSERT', 6, 35, 1, 3, '2026-07-05 19:07:32'),
(21, 24, 'INSERT', 6, 35, 1, 3, '2026-07-05 19:08:07'),
(22, 25, 'INSERT', 6, 31, 1, 3, '2026-07-05 23:00:39'),
(23, 26, 'INSERT', 6, 29, 1, 3, '2026-07-05 23:01:46'),
(24, 27, 'INSERT', 6, 30, 1, 3, '2026-07-05 23:18:21'),
(25, 28, 'INSERT', 6, 30, 1, 3, '2026-07-05 23:18:52'),
(26, 29, 'INSERT', 6, 29, 1, 3, '2026-07-05 23:20:02'),
(27, 30, 'INSERT', 6, 35, 2, 3, '2026-07-05 23:23:42'),
(28, 31, 'INSERT', 6, 35, 2, 3, '2026-07-05 23:23:50'),
(29, 32, 'INSERT', 6, 34, 1, 3, '2026-07-05 23:35:14'),
(30, 33, 'INSERT', 6, 30, 2, 3, '2026-07-05 23:36:09'),
(31, 34, 'INSERT', 6, 35, 1, 3, '2026-07-05 23:37:21'),
(32, 35, 'INSERT', 6, 31, 1, 3, '2026-07-05 23:53:43'),
(33, 36, 'INSERT', 6, 30, 1, 3, '2026-07-06 00:37:30'),
(34, 37, 'INSERT', 6, 30, 1, 3, '2026-07-06 00:37:43'),
(35, 38, 'INSERT', 6, 29, 1, 3, '2026-07-06 10:30:49'),
(36, 39, 'INSERT', 6, 37, 1, 3, '2026-07-06 10:31:25'),
(37, 40, 'INSERT', 6, 37, 1, 3, '2026-07-06 11:41:25'),
(38, 41, 'INSERT', 6, 28, 1, 3, '2026-07-06 11:41:47'),
(39, 42, 'INSERT', 6, 37, 1, 3, '2026-07-06 11:47:30'),
(40, 43, 'INSERT', 6, 37, 1, 3, '2026-07-06 12:51:04'),
(41, 44, 'INSERT', 6, 37, 1, 3, '2026-07-06 12:51:18'),
(42, 45, 'INSERT', 6, 31, 1, 3, '2026-07-06 12:51:34'),
(43, 46, 'INSERT', 7, 37, 2, 3, '2026-07-06 13:09:10'),
(44, 47, 'INSERT', 7, 37, 2, 3, '2026-07-06 13:09:24'),
(45, 48, 'INSERT', 7, 37, 2, 3, '2026-07-06 13:09:40'),
(46, 49, 'INSERT', 7, 37, 2, 3, '2026-07-06 13:10:04'),
(47, 50, 'INSERT', 7, 30, 2, 3, '2026-07-06 13:10:33'),
(48, 51, 'INSERT', 7, 36, 2, 3, '2026-07-06 13:10:50'),
(49, 52, 'INSERT', 7, 36, 2, 3, '2026-07-06 13:11:01'),
(50, 53, 'INSERT', 7, 31, 2, 3, '2026-07-06 13:11:15'),
(51, 54, 'INSERT', 8, 37, 1, 3, '2026-07-06 13:24:33'),
(52, 55, 'INSERT', 8, 36, 1, 3, '2026-07-06 13:24:52'),
(53, 56, 'INSERT', 8, 36, 1, 3, '2026-07-06 13:25:02'),
(54, 57, 'INSERT', 9, 37, 1, 3, '2026-07-06 13:35:56'),
(55, 58, 'INSERT', 9, 36, 1, 3, '2026-07-06 13:36:08'),
(56, 59, 'INSERT', 9, 35, 1, 3, '2026-07-06 13:36:21'),
(57, 60, 'INSERT', 10, 37, 1, 3, '2026-07-06 16:05:55'),
(58, 61, 'INSERT', 10, 36, 1, 3, '2026-07-06 16:06:06'),
(59, 62, 'INSERT', 10, 35, 1, 3, '2026-07-06 16:06:17'),
(60, 63, 'INSERT', 10, 34, 1, 3, '2026-07-07 10:33:43'),
(61, 64, 'INSERT', 11, 30, 1, 3, '2026-07-07 11:00:45'),
(62, 65, 'INSERT', 11, 37, 1, 3, '2026-07-07 11:00:58'),
(63, 66, 'INSERT', 11, 34, 1, 3, '2026-07-07 11:01:14'),
(64, 67, 'INSERT', 12, 37, 1, 3, '2026-07-07 11:48:47'),
(65, 68, 'INSERT', 12, 36, 1, 3, '2026-07-07 11:49:01'),
(66, 69, 'INSERT', 12, 31, 1, 3, '2026-07-07 11:49:12'),
(67, 70, 'INSERT', 13, 37, 1, 3, '2026-07-07 12:26:12'),
(68, 71, 'INSERT', 13, 36, 1, 3, '2026-07-07 12:26:20'),
(69, 72, 'INSERT', 13, 35, 1, 3, '2026-07-07 12:26:33'),
(70, 73, 'INSERT', 14, 37, 1, 3, '2026-07-07 12:29:03'),
(71, 74, 'INSERT', 14, 29, 1, 3, '2026-07-07 12:29:25'),
(72, 75, 'INSERT', 14, 29, 1, 3, '2026-07-07 12:29:37'),
(73, 76, 'INSERT', 15, 37, 1, 3, '2026-07-07 12:32:49'),
(74, 77, 'INSERT', 15, 36, 1, 3, '2026-07-07 12:33:06'),
(75, 78, 'INSERT', 15, 31, 1, 3, '2026-07-07 12:33:23'),
(76, 79, 'INSERT', 16, 37, 1, 3, '2026-07-07 12:35:05'),
(77, 80, 'INSERT', 16, 36, 1, 3, '2026-07-07 12:35:21'),
(78, 81, 'INSERT', 16, 34, 1, 3, '2026-07-07 12:35:30'),
(79, 82, 'INSERT', 17, 37, 1, 3, '2026-07-07 13:17:52'),
(80, 83, 'INSERT', 17, 36, 1, 3, '2026-07-07 13:18:10'),
(81, 84, 'INSERT', 17, 35, 1, 3, '2026-07-07 13:18:17'),
(82, 85, 'INSERT', 18, 37, 1, 3, '2026-07-07 13:19:46'),
(83, 86, 'INSERT', 18, 36, 1, 3, '2026-07-07 13:19:57'),
(84, 87, 'INSERT', 18, 37, 1, 3, '2026-07-07 13:20:28'),
(85, 88, 'INSERT', 18, 35, 1, 3, '2026-07-07 13:20:50'),
(86, 89, 'INSERT', 19, 36, 1, 3, '2026-07-07 14:46:19'),
(87, 90, 'INSERT', 19, 36, 1, 3, '2026-07-07 14:46:35'),
(88, 91, 'INSERT', 19, 35, 1, 3, '2026-07-07 14:47:02'),
(89, 92, 'INSERT', 19, 37, 1, 3, '2026-07-07 14:58:29');

-- --------------------------------------------------------

--
-- Table structure for table `gyms`
--

DROP TABLE IF EXISTS `gyms`;
CREATE TABLE IF NOT EXISTS `gyms` (
  `id` int UNSIGNED NOT NULL AUTO_INCREMENT,
  `name` varchar(255) CHARACTER SET utf8mb4 COLLATE utf8mb4_general_ci NOT NULL,
  `mobile` varchar(255) CHARACTER SET utf8mb4 COLLATE utf8mb4_general_ci DEFAULT NULL,
  `email` varchar(255) CHARACTER SET utf8mb4 COLLATE utf8mb4_general_ci DEFAULT NULL,
  `image` varchar(255) CHARACTER SET utf8mb4 COLLATE utf8mb4_general_ci DEFAULT NULL,
  `address` varchar(255) CHARACTER SET utf8mb4 COLLATE utf8mb4_general_ci DEFAULT NULL,
  `latitude` decimal(10,7) DEFAULT NULL,
  `longitude` decimal(10,7) DEFAULT NULL,
  `created_by` varchar(255) CHARACTER SET utf8mb4 COLLATE utf8mb4_general_ci DEFAULT 'admin',
  `created_on` timestamp NULL DEFAULT CURRENT_TIMESTAMP,
  `updated_by` varchar(255) CHARACTER SET utf8mb4 COLLATE utf8mb4_general_ci DEFAULT 'admin',
  `updated_on` timestamp NULL DEFAULT CURRENT_TIMESTAMP,
  PRIMARY KEY (`id`)
) ENGINE=MyISAM AUTO_INCREMENT=4 DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_general_ci;

--
-- Dumping data for table `gyms`
--

INSERT INTO `gyms` (`id`, `name`, `mobile`, `email`, `image`, `address`, `latitude`, `longitude`, `created_by`, `created_on`, `updated_by`, `updated_on`) VALUES
(1, 'god gym', '08897515440', 'godgym@gmail.com', 'gym.jpg', 'kondapur', 0.0000380, -0.0000280, 'admin', '2025-07-08 00:30:59', 'admin', '2025-07-09 06:02:09'),
(3, 'muscle fitness', '78954562123', 'musclefitness@gmail.com', 'gym.jpg', 'kphb', 0.0000380, -0.0000280, 'admin', '2025-07-09 07:13:09', 'admin', '2025-07-09 07:13:09');

-- --------------------------------------------------------

--
-- Table structure for table `gym_users_mapping`
--

DROP TABLE IF EXISTS `gym_users_mapping`;
CREATE TABLE IF NOT EXISTS `gym_users_mapping` (
  `id` int UNSIGNED NOT NULL AUTO_INCREMENT,
  `gym_id` int UNSIGNED DEFAULT NULL,
  `user_id` int UNSIGNED DEFAULT NULL,
  `created_by` varchar(255) CHARACTER SET utf8mb4 COLLATE utf8mb4_general_ci DEFAULT 'admin',
  `created_on` timestamp NULL DEFAULT CURRENT_TIMESTAMP,
  `updated_by` varchar(255) CHARACTER SET utf8mb4 COLLATE utf8mb4_general_ci DEFAULT 'admin',
  `updated_on` timestamp NULL DEFAULT CURRENT_TIMESTAMP,
  PRIMARY KEY (`id`),
  KEY `gym_users_mapping_gym_id_foreign` (`gym_id`),
  KEY `gym_users_mapping_user_id_foreign` (`user_id`)
) ENGINE=InnoDB AUTO_INCREMENT=4 DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_general_ci;

--
-- Dumping data for table `gym_users_mapping`
--

INSERT INTO `gym_users_mapping` (`id`, `gym_id`, `user_id`, `created_by`, `created_on`, `updated_by`, `updated_on`) VALUES
(1, 2, 2, 'admin', '2025-07-09 06:06:20', 'admin', '2025-07-09 06:06:20'),
(2, 1, 1, 'admin', '2025-07-09 07:35:05', 'admin', '2025-07-09 07:35:05'),
(3, 1, 4, 'admin', '2025-07-09 13:11:28', 'admin', '2025-07-09 13:11:28');

-- --------------------------------------------------------

--
-- Table structure for table `item_nutrient_mapping`
--

DROP TABLE IF EXISTS `item_nutrient_mapping`;
CREATE TABLE IF NOT EXISTS `item_nutrient_mapping` (
  `item_nutrient_mapping_id` int NOT NULL AUTO_INCREMENT,
  `item_id` int NOT NULL,
  `nutrient_id` int NOT NULL,
  `value` decimal(10,2) NOT NULL,
  `created_by` int NOT NULL,
  `created_on` datetime NOT NULL,
  `updated_by` int DEFAULT NULL,
  `updated_on` datetime DEFAULT NULL,
  `status` varchar(20) CHARACTER SET utf8mb4 COLLATE utf8mb4_general_ci DEFAULT 'active',
  PRIMARY KEY (`item_nutrient_mapping_id`)
) ENGINE=InnoDB AUTO_INCREMENT=231 DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_general_ci;

--
-- Dumping data for table `item_nutrient_mapping`
--

INSERT INTO `item_nutrient_mapping` (`item_nutrient_mapping_id`, `item_id`, `nutrient_id`, `value`, `created_by`, `created_on`, `updated_by`, `updated_on`, `status`) VALUES
(43, 2, 10, 1.00, 1, '2025-08-29 15:57:21', NULL, NULL, 'active'),
(44, 2, 12, 75.00, 1, '2025-08-29 15:57:21', NULL, NULL, 'active'),
(45, 2, 9, 277.00, 1, '2025-08-29 15:57:21', NULL, NULL, 'active'),
(46, 2, 16, 696.00, 1, '2025-08-29 15:57:21', NULL, NULL, 'active'),
(47, 2, 19, 54.00, 1, '2025-08-29 15:57:21', NULL, NULL, 'active'),
(48, 3, 10, 3.00, 1, '2025-08-29 16:44:58', NULL, NULL, 'active'),
(49, 3, 12, 80.00, 1, '2025-08-29 16:44:58', NULL, NULL, 'active'),
(50, 3, 9, 800.00, 1, '2025-08-29 16:44:58', NULL, NULL, 'active'),
(51, 3, 17, 50.00, 1, '2025-08-29 16:44:58', NULL, NULL, 'active'),
(52, 3, 18, 2.00, 1, '2025-08-29 16:44:58', NULL, NULL, 'active'),
(53, 4, 10, 15.00, 1, '2025-08-29 16:53:02', NULL, NULL, 'active'),
(54, 4, 12, 14.00, 1, '2025-08-29 16:53:02', NULL, NULL, 'active'),
(55, 4, 9, 654.00, 1, '2025-08-29 16:53:02', NULL, NULL, 'active'),
(56, 4, 19, 158.00, 1, '2025-08-29 16:53:02', NULL, NULL, 'active'),
(57, 4, 44, 1.00, 1, '2025-08-29 16:53:02', NULL, NULL, 'active'),
(58, 4, 49, 65.00, 1, '2025-08-29 16:53:02', NULL, NULL, 'active'),
(59, 5, 10, 21.00, 1, '2025-08-29 16:56:27', NULL, NULL, 'active'),
(60, 5, 12, 22.00, 1, '2025-08-29 16:56:27', NULL, NULL, 'active'),
(61, 5, 9, 579.00, 1, '2025-08-29 16:56:27', NULL, NULL, 'active'),
(62, 5, 17, 269.00, 1, '2025-08-29 16:56:27', NULL, NULL, 'active'),
(63, 5, 38, 25.00, 1, '2025-08-29 16:56:27', NULL, NULL, 'active'),
(64, 5, 49, 50.00, 1, '2025-08-29 16:56:27', NULL, NULL, 'active'),
(65, 6, 10, 3.00, 1, '2025-08-29 17:18:23', NULL, NULL, 'active'),
(66, 6, 9, 16.00, 1, '2025-08-29 17:18:23', NULL, NULL, 'active'),
(67, 7, 10, 7.00, 1, '2025-08-29 20:32:18', NULL, NULL, 'active'),
(68, 7, 12, 2.10, 1, '2025-08-29 20:32:18', NULL, NULL, 'active'),
(69, 7, 9, 23.00, 1, '2025-08-29 20:32:18', NULL, NULL, 'active'),
(70, 7, 49, 0.70, 1, '2025-08-29 20:32:18', NULL, NULL, 'active'),
(71, 8, 10, 3.00, 1, '2025-08-29 21:15:41', NULL, NULL, 'active'),
(72, 8, 12, 6.00, 1, '2025-08-29 21:15:41', NULL, NULL, 'active'),
(73, 8, 9, 30.00, 1, '2025-08-29 21:15:41', NULL, NULL, 'active'),
(74, 8, 13, 2.00, 1, '2025-08-29 21:15:41', NULL, NULL, 'active'),
(75, 9, 10, 8.00, 1, '2025-08-29 21:19:04', NULL, NULL, 'active'),
(76, 9, 12, 6.00, 1, '2025-08-29 21:19:04', NULL, NULL, 'active'),
(77, 9, 9, 160.00, 1, '2025-08-29 21:19:04', NULL, NULL, 'active'),
(78, 9, 13, 2.00, 1, '2025-08-29 21:19:04', NULL, NULL, 'active'),
(79, 10, 10, 9.00, 1, '2025-08-29 21:22:17', NULL, NULL, 'active'),
(80, 10, 12, 25.00, 1, '2025-08-29 21:22:17', NULL, NULL, 'active'),
(81, 10, 9, 150.00, 1, '2025-08-29 21:22:17', NULL, NULL, 'active'),
(82, 10, 13, 6.00, 1, '2025-08-29 21:22:17', NULL, NULL, 'active'),
(83, 11, 10, 7.00, 1, '2025-08-29 21:24:41', NULL, NULL, 'active'),
(84, 11, 12, 22.00, 1, '2025-08-29 21:24:41', NULL, NULL, 'active'),
(85, 11, 9, 120.00, 1, '2025-08-29 21:24:41', NULL, NULL, 'active'),
(86, 11, 13, 5.00, 1, '2025-08-29 21:24:41', NULL, NULL, 'active'),
(87, 12, 10, 7.50, 1, '2025-08-29 21:26:34', NULL, NULL, 'active'),
(88, 12, 12, 20.00, 1, '2025-08-29 21:26:34', NULL, NULL, 'active'),
(89, 12, 9, 100.00, 1, '2025-08-29 21:26:34', NULL, NULL, 'active'),
(90, 12, 13, 4.00, 1, '2025-08-29 21:26:34', NULL, NULL, 'active'),
(95, 14, 10, 7.00, 1, '2025-08-29 21:29:46', NULL, NULL, 'active'),
(96, 14, 12, 21.00, 1, '2025-08-29 21:29:46', NULL, NULL, 'active'),
(97, 14, 9, 110.00, 1, '2025-08-29 21:29:46', NULL, NULL, 'active'),
(98, 14, 13, 4.00, 1, '2025-08-29 21:29:46', NULL, NULL, 'active'),
(99, 15, 10, 4.00, 1, '2025-08-29 21:31:49', NULL, NULL, 'active'),
(100, 15, 12, 19.00, 1, '2025-08-29 21:31:49', NULL, NULL, 'active'),
(101, 15, 9, 90.00, 1, '2025-08-29 21:31:49', NULL, NULL, 'active'),
(102, 15, 13, 5.00, 1, '2025-08-29 21:31:49', NULL, NULL, 'active'),
(103, 16, 10, 5.00, 1, '2025-08-29 21:33:36', NULL, NULL, 'active'),
(104, 16, 12, 24.00, 1, '2025-08-29 21:33:36', NULL, NULL, 'active'),
(105, 16, 9, 110.00, 1, '2025-08-29 21:33:36', NULL, NULL, 'active'),
(106, 16, 13, 3.00, 1, '2025-08-29 21:33:36', NULL, NULL, 'active'),
(107, 17, 10, 4.00, 1, '2025-08-29 21:35:48', NULL, NULL, 'active'),
(108, 17, 12, 2.00, 1, '2025-08-29 21:35:48', NULL, NULL, 'active'),
(109, 17, 9, 25.00, 1, '2025-08-29 21:35:48', NULL, NULL, 'active'),
(110, 17, 13, 1.00, 1, '2025-08-29 21:35:48', NULL, NULL, 'active'),
(111, 18, 10, 6.00, 1, '2025-08-29 21:39:07', NULL, NULL, 'active'),
(112, 18, 12, 14.00, 1, '2025-08-29 21:39:07', NULL, NULL, 'active'),
(113, 18, 9, 80.00, 1, '2025-08-29 21:39:07', NULL, NULL, 'active'),
(114, 18, 13, 5.00, 1, '2025-08-29 21:39:07', NULL, NULL, 'active'),
(115, 19, 10, 3.00, 1, '2025-08-29 21:41:00', NULL, NULL, 'active'),
(116, 19, 12, 4.00, 1, '2025-08-29 21:41:00', NULL, NULL, 'active'),
(117, 19, 9, 27.00, 1, '2025-08-29 21:41:00', NULL, NULL, 'active'),
(118, 19, 13, 2.00, 1, '2025-08-29 21:41:00', NULL, NULL, 'active'),
(119, 20, 10, 2.00, 1, '2025-08-29 21:42:31', NULL, NULL, 'active'),
(120, 20, 12, 3.00, 1, '2025-08-29 21:42:31', NULL, NULL, 'active'),
(121, 20, 9, 16.00, 1, '2025-08-29 21:42:31', NULL, NULL, 'active'),
(122, 20, 13, 1.00, 1, '2025-08-29 21:42:31', NULL, NULL, 'active'),
(123, 21, 10, 3.00, 1, '2025-08-29 21:43:59', NULL, NULL, 'active'),
(124, 21, 12, 3.00, 1, '2025-08-29 21:43:59', NULL, NULL, 'active'),
(125, 21, 9, 20.00, 1, '2025-08-29 21:43:59', NULL, NULL, 'active'),
(126, 21, 13, 1.00, 1, '2025-08-29 21:43:59', NULL, NULL, 'active'),
(127, 22, 10, 8.00, 1, '2025-08-29 21:46:10', NULL, NULL, 'active'),
(128, 22, 12, 20.00, 1, '2025-08-29 21:46:10', NULL, NULL, 'active'),
(129, 22, 9, 105.00, 1, '2025-08-29 21:46:10', NULL, NULL, 'active'),
(130, 22, 13, 4.00, 1, '2025-08-29 21:46:10', NULL, NULL, 'active'),
(131, 23, 10, 7.00, 1, '2025-08-29 21:48:47', NULL, NULL, 'active'),
(132, 23, 12, 12.00, 1, '2025-08-29 21:48:47', NULL, NULL, 'active'),
(133, 23, 9, 150.00, 1, '2025-08-29 21:48:47', NULL, NULL, 'active'),
(134, 23, 13, 5.00, 1, '2025-08-29 21:48:47', NULL, NULL, 'active'),
(135, 24, 10, 5.00, 1, '2025-08-29 21:50:52', NULL, NULL, 'active'),
(136, 24, 12, 14.00, 1, '2025-08-29 21:50:52', NULL, NULL, 'active'),
(137, 24, 9, 110.00, 1, '2025-08-29 21:50:52', NULL, NULL, 'active'),
(138, 24, 13, 3.00, 1, '2025-08-29 21:50:52', NULL, NULL, 'active'),
(139, 25, 10, 9.00, 1, '2025-08-29 21:52:50', NULL, NULL, 'active'),
(140, 25, 12, 20.00, 1, '2025-08-29 21:52:50', NULL, NULL, 'active'),
(141, 25, 9, 120.00, 1, '2025-08-29 21:52:50', NULL, NULL, 'active'),
(142, 25, 13, 5.00, 1, '2025-08-29 21:52:50', NULL, NULL, 'active'),
(143, 26, 10, 7.00, 1, '2025-08-29 21:54:37', NULL, NULL, 'active'),
(144, 26, 12, 18.00, 1, '2025-08-29 21:54:37', NULL, NULL, 'active'),
(145, 26, 9, 100.00, 1, '2025-08-29 21:54:37', NULL, NULL, 'active'),
(146, 26, 13, 4.00, 1, '2025-08-29 21:54:37', NULL, NULL, 'active'),
(147, 27, 10, 6.00, 1, '2025-08-29 21:56:30', NULL, NULL, 'active'),
(148, 27, 12, 15.00, 1, '2025-08-29 21:56:30', NULL, NULL, 'active'),
(149, 27, 9, 120.00, 1, '2025-08-29 21:56:30', NULL, NULL, 'active'),
(150, 27, 13, 4.00, 1, '2025-08-29 21:56:30', NULL, NULL, 'active'),
(151, 28, 10, 9.00, 1, '2025-08-29 22:07:10', NULL, NULL, 'active'),
(152, 28, 12, 27.00, 1, '2025-08-29 22:07:10', NULL, NULL, 'active'),
(153, 28, 9, 160.00, 1, '2025-08-29 22:07:10', NULL, NULL, 'active'),
(154, 28, 13, 6.00, 1, '2025-08-29 22:07:10', NULL, NULL, 'active'),
(155, 29, 10, 5.00, 1, '2025-08-29 22:09:51', NULL, NULL, 'active'),
(156, 29, 12, 15.00, 1, '2025-08-29 22:09:51', NULL, NULL, 'active'),
(157, 29, 9, 81.00, 1, '2025-08-29 22:09:51', NULL, NULL, 'active'),
(158, 29, 13, 5.00, 1, '2025-08-29 22:09:51', NULL, NULL, 'active'),
(159, 30, 10, 3.50, 1, '2025-08-29 22:11:57', NULL, NULL, 'active'),
(160, 30, 12, 19.00, 1, '2025-08-29 22:11:57', NULL, NULL, 'active'),
(161, 30, 9, 86.00, 1, '2025-08-29 22:11:57', NULL, NULL, 'active'),
(162, 30, 13, 3.00, 1, '2025-08-29 22:11:57', NULL, NULL, 'active'),
(163, 31, 10, 1.70, 1, '2025-09-01 13:37:01', NULL, NULL, 'active'),
(164, 31, 12, 4.10, 1, '2025-09-01 13:37:01', NULL, NULL, 'active'),
(165, 31, 9, 49.00, 1, '2025-09-01 13:37:01', NULL, NULL, 'active'),
(166, 31, 13, 3.50, 1, '2025-09-01 13:37:01', NULL, NULL, 'active'),
(167, 31, 17, 63.00, 1, '2025-09-01 13:37:01', NULL, NULL, 'active'),
(168, 31, 49, 3.10, 1, '2025-09-01 13:37:01', NULL, NULL, 'active'),
(181, 34, 10, 1.90, 1, '2025-09-01 13:48:49', NULL, NULL, 'active'),
(182, 34, 12, 3.00, 1, '2025-09-01 13:48:49', NULL, NULL, 'active'),
(183, 34, 9, 55.00, 1, '2025-09-01 13:48:49', NULL, NULL, 'active'),
(184, 34, 13, 2.80, 1, '2025-09-01 13:48:49', NULL, NULL, 'active'),
(185, 34, 49, 2.80, 1, '2025-09-01 13:48:49', NULL, NULL, 'active'),
(186, 35, 10, 2.50, 1, '2025-09-01 13:53:21', NULL, NULL, 'active'),
(187, 35, 12, 1.60, 1, '2025-09-01 13:53:21', NULL, NULL, 'active'),
(188, 35, 9, 56.00, 1, '2025-09-01 13:53:21', NULL, NULL, 'active'),
(189, 35, 13, 0.90, 1, '2025-09-01 13:53:21', NULL, NULL, 'active'),
(190, 35, 19, 37.00, 1, '2025-09-01 13:53:21', NULL, NULL, 'active'),
(191, 35, 21, 0.70, 1, '2025-09-01 13:53:21', NULL, NULL, 'active'),
(192, 35, 49, 4.70, 1, '2025-09-01 13:53:21', NULL, NULL, 'active'),
(193, 36, 10, 2.00, 1, '2025-09-01 13:57:33', NULL, NULL, 'active'),
(194, 36, 12, 2.00, 1, '2025-09-01 13:57:33', NULL, NULL, 'active'),
(195, 36, 9, 58.00, 1, '2025-09-01 13:57:33', NULL, NULL, 'active'),
(196, 36, 13, 1.00, 1, '2025-09-01 13:57:33', NULL, NULL, 'active'),
(197, 36, 38, 5.60, 1, '2025-09-01 13:57:33', NULL, NULL, 'active'),
(198, 36, 49, 1.00, 1, '2025-09-01 13:57:33', NULL, NULL, 'active'),
(206, 38, 9, 1.00, 2, '2026-03-22 14:16:24', 2, '2026-03-25 15:29:39', 'deleted'),
(207, 38, 10, 10.00, 2, '2026-03-22 14:16:24', 2, '2026-03-25 15:29:39', 'deleted'),
(208, 38, 11, 10.00, 2, '2026-03-22 14:16:24', 2, '2026-03-25 15:29:39', 'deleted'),
(209, 38, 12, 10.00, 2, '2026-03-22 14:16:24', 2, '2026-03-25 15:29:39', 'deleted'),
(224, 37, 9, 57.00, 2, '2026-03-26 16:36:51', NULL, NULL, 'active'),
(225, 37, 10, 1.80, 2, '2026-03-26 16:36:51', NULL, NULL, 'active'),
(226, 37, 12, 2.10, 2, '2026-03-26 16:36:51', NULL, NULL, 'active'),
(227, 37, 13, 1.10, 2, '2026-03-26 16:36:51', NULL, NULL, 'active'),
(228, 37, 17, 88.00, 2, '2026-03-26 16:36:51', NULL, NULL, 'active'),
(229, 37, 18, 1.30, 2, '2026-03-26 16:36:51', NULL, NULL, 'active'),
(230, 37, 49, 4.80, 2, '2026-03-26 16:36:51', NULL, NULL, 'active');

--
-- Triggers `item_nutrient_mapping`
--
DROP TRIGGER IF EXISTS `t_item_nutrient_mapping_archive`;
DELIMITER $$
CREATE TRIGGER `t_item_nutrient_mapping_archive` BEFORE DELETE ON `item_nutrient_mapping` FOR EACH ROW INSERT INTO
  item_nutrient_mapping_archive (
    select
      *,
      now()
    from
      item_nutrient_mapping
    where
      item_nutrient_mapping.item_nutrient_mapping_id = old.item_nutrient_mapping_id
  )
$$
DELIMITER ;
DROP TRIGGER IF EXISTS `t_item_nutrient_mapping_audit`;
DELIMITER $$
CREATE TRIGGER `t_item_nutrient_mapping_audit` BEFORE UPDATE ON `item_nutrient_mapping` FOR EACH ROW INSERT INTO
  item_nutrient_mapping_audit (
    select
      *
    from
      item_nutrient_mapping
    where
      item_nutrient_mapping.item_nutrient_mapping_id = old.item_nutrient_mapping_id
  )
$$
DELIMITER ;

-- --------------------------------------------------------

--
-- Table structure for table `item_nutrient_mapping_archive`
--

DROP TABLE IF EXISTS `item_nutrient_mapping_archive`;
CREATE TABLE IF NOT EXISTS `item_nutrient_mapping_archive` (
  `item_nutrient_mapping_id` int NOT NULL,
  `item_id` int NOT NULL,
  `nutrient_id` int NOT NULL,
  `value` decimal(10,2) NOT NULL,
  `created_by` int NOT NULL,
  `created_on` datetime NOT NULL,
  `updated_by` int DEFAULT NULL,
  `updated_on` datetime DEFAULT NULL,
  `deleted_on` datetime DEFAULT NULL,
  `status` varchar(20) CHARACTER SET utf8mb4 COLLATE utf8mb4_general_ci DEFAULT NULL
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_general_ci;

--
-- Dumping data for table `item_nutrient_mapping_archive`
--

INSERT INTO `item_nutrient_mapping_archive` (`item_nutrient_mapping_id`, `item_id`, `nutrient_id`, `value`, `created_by`, `created_on`, `updated_by`, `updated_on`, `deleted_on`, `status`) VALUES
(5, 2, 13, 0.00, 1, '2025-08-29 14:39:12', NULL, NULL, '2025-08-29 14:56:40', NULL),
(6, 2, 14, 0.00, 1, '2025-08-29 14:39:12', NULL, NULL, '2025-08-29 14:56:40', NULL),
(7, 2, 15, 0.00, 1, '2025-08-29 14:39:12', NULL, NULL, '2025-08-29 14:56:40', NULL),
(8, 2, 16, 0.00, 1, '2025-08-29 14:39:12', NULL, NULL, '2025-08-29 14:56:40', NULL),
(9, 2, 17, 0.00, 1, '2025-08-29 14:39:12', NULL, NULL, '2025-08-29 14:56:40', NULL),
(10, 2, 18, 0.00, 1, '2025-08-29 14:39:12', NULL, NULL, '2025-08-29 14:56:40', NULL),
(11, 2, 19, 0.00, 1, '2025-08-29 14:39:12', NULL, NULL, '2025-08-29 14:56:40', NULL),
(12, 2, 20, 0.00, 1, '2025-08-29 14:39:12', NULL, NULL, '2025-08-29 14:56:40', NULL),
(13, 2, 21, 0.00, 1, '2025-08-29 14:39:12', NULL, NULL, '2025-08-29 14:56:40', NULL),
(14, 2, 22, 0.00, 1, '2025-08-29 14:39:12', NULL, NULL, '2025-08-29 14:56:40', NULL),
(15, 2, 23, 0.00, 1, '2025-08-29 14:39:12', NULL, NULL, '2025-08-29 14:56:40', NULL),
(16, 2, 24, 0.00, 1, '2025-08-29 14:39:12', NULL, NULL, '2025-08-29 14:56:40', NULL),
(17, 2, 25, 0.00, 1, '2025-08-29 14:39:12', NULL, NULL, '2025-08-29 14:56:40', NULL),
(18, 2, 26, 0.00, 1, '2025-08-29 14:39:12', NULL, NULL, '2025-08-29 14:56:40', NULL),
(19, 2, 47, 0.00, 1, '2025-08-29 14:39:12', NULL, NULL, '2025-08-29 14:56:40', NULL),
(20, 2, 28, 0.00, 1, '2025-08-29 14:39:12', NULL, NULL, '2025-08-29 14:56:40', NULL),
(21, 2, 29, 0.00, 1, '2025-08-29 14:39:12', NULL, NULL, '2025-08-29 14:56:40', NULL),
(22, 2, 30, 0.00, 1, '2025-08-29 14:39:12', NULL, NULL, '2025-08-29 14:56:40', NULL),
(23, 2, 31, 0.00, 1, '2025-08-29 14:39:12', NULL, NULL, '2025-08-29 14:56:40', NULL),
(24, 2, 32, 0.00, 1, '2025-08-29 14:39:12', NULL, NULL, '2025-08-29 14:56:40', NULL),
(25, 2, 33, 0.00, 1, '2025-08-29 14:39:12', NULL, NULL, '2025-08-29 14:56:40', NULL),
(26, 2, 34, 0.00, 1, '2025-08-29 14:39:12', NULL, NULL, '2025-08-29 14:56:49', NULL),
(27, 2, 35, 0.00, 1, '2025-08-29 14:39:12', NULL, NULL, '2025-08-29 14:56:49', NULL),
(28, 2, 36, 0.00, 1, '2025-08-29 14:39:12', NULL, NULL, '2025-08-29 14:56:49', NULL),
(29, 2, 37, 0.00, 1, '2025-08-29 14:39:12', NULL, NULL, '2025-08-29 14:56:49', NULL),
(30, 2, 38, 0.00, 1, '2025-08-29 14:39:12', NULL, NULL, '2025-08-29 14:56:49', NULL),
(31, 2, 39, 0.00, 1, '2025-08-29 14:39:12', NULL, NULL, '2025-08-29 14:56:49', NULL),
(32, 2, 40, 0.00, 1, '2025-08-29 14:39:12', NULL, NULL, '2025-08-29 14:56:49', NULL),
(33, 2, 41, 0.00, 1, '2025-08-29 14:39:12', NULL, NULL, '2025-08-29 14:56:49', NULL),
(34, 2, 42, 0.00, 1, '2025-08-29 14:39:12', NULL, NULL, '2025-08-29 14:56:49', NULL),
(35, 2, 43, 0.00, 1, '2025-08-29 14:39:12', NULL, NULL, '2025-08-29 14:56:49', NULL),
(36, 2, 44, 0.00, 1, '2025-08-29 14:39:12', NULL, NULL, '2025-08-29 14:56:49', NULL),
(37, 2, 48, 0.00, 1, '2025-08-29 14:39:12', NULL, NULL, '2025-08-29 14:56:49', NULL),
(1, 2, 10, 1.00, 1, '2025-08-29 14:39:12', NULL, NULL, '2025-08-29 05:59:28', NULL),
(2, 2, 11, 10.00, 1, '2025-08-29 14:39:12', NULL, NULL, '2025-08-29 05:59:28', NULL),
(3, 2, 12, 10.00, 1, '2025-08-29 14:39:12', NULL, NULL, '2025-08-29 05:59:28', NULL),
(4, 2, 9, 10.00, 1, '2025-08-29 14:39:12', NULL, NULL, '2025-08-29 05:59:28', NULL),
(38, 1, 10, 10.00, 1, '2025-08-29 15:33:57', NULL, NULL, '2025-08-29 06:04:45', NULL),
(39, 1, 11, 15.00, 1, '2025-08-29 15:33:57', NULL, NULL, '2025-08-29 06:04:45', NULL),
(40, 1, 12, 16.00, 1, '2025-08-29 15:33:57', NULL, NULL, '2025-08-29 06:04:45', NULL),
(41, 1, 9, 9.00, 1, '2025-08-29 15:33:57', NULL, NULL, '2025-08-29 06:04:45', NULL),
(42, 1, 16, 6.00, 1, '2025-08-29 15:33:57', NULL, NULL, '2025-08-29 06:04:45', NULL),
(91, 13, 10, 7.50, 1, '2025-08-29 21:26:36', NULL, NULL, '2025-09-05 07:57:49', NULL),
(92, 13, 12, 20.00, 1, '2025-08-29 21:26:36', NULL, NULL, '2025-09-05 07:57:49', NULL),
(93, 13, 9, 100.00, 1, '2025-08-29 21:26:36', NULL, NULL, '2025-09-05 07:57:49', NULL),
(94, 13, 13, 4.00, 1, '2025-08-29 21:26:36', NULL, NULL, '2025-09-05 07:57:49', NULL),
(169, 32, 10, 1.70, 1, '2025-09-01 13:37:01', NULL, NULL, '2025-09-05 07:59:31', NULL),
(170, 32, 12, 4.10, 1, '2025-09-01 13:37:01', NULL, NULL, '2025-09-05 07:59:31', NULL),
(171, 32, 9, 49.00, 1, '2025-09-01 13:37:01', NULL, NULL, '2025-09-05 07:59:31', NULL),
(172, 32, 13, 3.50, 1, '2025-09-01 13:37:01', NULL, NULL, '2025-09-05 07:59:31', NULL),
(173, 32, 17, 63.00, 1, '2025-09-01 13:37:01', NULL, NULL, '2025-09-05 07:59:31', NULL),
(174, 32, 49, 3.10, 1, '2025-09-01 13:37:01', NULL, NULL, '2025-09-05 07:59:31', NULL),
(175, 33, 10, 1.70, 1, '2025-09-01 13:37:12', NULL, NULL, '2025-09-05 07:59:31', NULL),
(176, 33, 12, 4.10, 1, '2025-09-01 13:37:12', NULL, NULL, '2025-09-05 07:59:31', NULL),
(177, 33, 9, 49.00, 1, '2025-09-01 13:37:12', NULL, NULL, '2025-09-05 07:59:31', NULL),
(178, 33, 13, 3.50, 1, '2025-09-01 13:37:12', NULL, NULL, '2025-09-05 07:59:31', NULL),
(179, 33, 17, 63.00, 1, '2025-09-01 13:37:12', NULL, NULL, '2025-09-05 07:59:31', NULL),
(180, 33, 49, 3.10, 1, '2025-09-01 13:37:12', NULL, NULL, '2025-09-05 07:59:31', NULL),
(199, 37, 10, 1.80, 1, '2025-09-01 14:02:25', NULL, NULL, '0000-00-00 00:00:00', '2026-03-26 16:28:27'),
(200, 37, 12, 2.10, 1, '2025-09-01 14:02:25', NULL, NULL, '0000-00-00 00:00:00', '2026-03-26 16:28:27'),
(201, 37, 9, 57.00, 1, '2025-09-01 14:02:25', NULL, NULL, '0000-00-00 00:00:00', '2026-03-26 16:28:27'),
(202, 37, 13, 1.10, 1, '2025-09-01 14:02:25', NULL, NULL, '0000-00-00 00:00:00', '2026-03-26 16:28:27'),
(203, 37, 17, 88.00, 1, '2025-09-01 14:02:25', NULL, NULL, '0000-00-00 00:00:00', '2026-03-26 16:28:27'),
(204, 37, 18, 1.30, 1, '2025-09-01 14:02:25', NULL, NULL, '0000-00-00 00:00:00', '2026-03-26 16:28:27'),
(205, 37, 49, 4.80, 1, '2025-09-01 14:02:25', NULL, NULL, '0000-00-00 00:00:00', '2026-03-26 16:28:27'),
(210, 37, 9, 57.00, 2, '2026-03-26 16:28:27', NULL, NULL, '0000-00-00 00:00:00', '2026-03-26 16:36:09'),
(211, 37, 10, 1.80, 2, '2026-03-26 16:28:27', NULL, NULL, '0000-00-00 00:00:00', '2026-03-26 16:36:09'),
(212, 37, 12, 2.10, 2, '2026-03-26 16:28:27', NULL, NULL, '0000-00-00 00:00:00', '2026-03-26 16:36:09'),
(213, 37, 13, 1.10, 2, '2026-03-26 16:28:27', NULL, NULL, '0000-00-00 00:00:00', '2026-03-26 16:36:09'),
(214, 37, 17, 88.00, 2, '2026-03-26 16:28:27', NULL, NULL, '0000-00-00 00:00:00', '2026-03-26 16:36:09'),
(215, 37, 18, 1.30, 2, '2026-03-26 16:28:27', NULL, NULL, '0000-00-00 00:00:00', '2026-03-26 16:36:09'),
(216, 37, 49, 4.80, 2, '2026-03-26 16:28:27', NULL, NULL, '0000-00-00 00:00:00', '2026-03-26 16:36:09'),
(217, 37, 9, 57.00, 2, '2026-03-26 16:36:09', NULL, NULL, '0000-00-00 00:00:00', '2026-03-26 16:36:51'),
(218, 37, 10, 1.80, 2, '2026-03-26 16:36:09', NULL, NULL, '0000-00-00 00:00:00', '2026-03-26 16:36:51'),
(219, 37, 12, 2.10, 2, '2026-03-26 16:36:09', NULL, NULL, '0000-00-00 00:00:00', '2026-03-26 16:36:51'),
(220, 37, 13, 1.10, 2, '2026-03-26 16:36:09', NULL, NULL, '0000-00-00 00:00:00', '2026-03-26 16:36:51'),
(221, 37, 17, 88.00, 2, '2026-03-26 16:36:09', NULL, NULL, '0000-00-00 00:00:00', '2026-03-26 16:36:51'),
(222, 37, 18, 1.30, 2, '2026-03-26 16:36:09', NULL, NULL, '0000-00-00 00:00:00', '2026-03-26 16:36:51'),
(223, 37, 49, 4.80, 2, '2026-03-26 16:36:09', NULL, NULL, '0000-00-00 00:00:00', '2026-03-26 16:36:51');

-- --------------------------------------------------------

--
-- Table structure for table `item_nutrient_mapping_audit`
--

DROP TABLE IF EXISTS `item_nutrient_mapping_audit`;
CREATE TABLE IF NOT EXISTS `item_nutrient_mapping_audit` (
  `item_nutrient_mapping_id` int NOT NULL,
  `item_id` int NOT NULL,
  `nutrient_id` int NOT NULL,
  `value` decimal(10,2) NOT NULL,
  `created_by` int NOT NULL,
  `created_on` datetime NOT NULL,
  `updated_by` int DEFAULT NULL,
  `updated_on` datetime DEFAULT NULL,
  `status` varchar(20) CHARACTER SET utf8mb4 COLLATE utf8mb4_general_ci DEFAULT NULL
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_general_ci;

--
-- Dumping data for table `item_nutrient_mapping_audit`
--

INSERT INTO `item_nutrient_mapping_audit` (`item_nutrient_mapping_id`, `item_id`, `nutrient_id`, `value`, `created_by`, `created_on`, `updated_by`, `updated_on`, `status`) VALUES
(206, 38, 9, 1.00, 2, '2026-03-22 14:16:24', NULL, NULL, 'active'),
(207, 38, 10, 10.00, 2, '2026-03-22 14:16:24', NULL, NULL, 'active'),
(208, 38, 11, 10.00, 2, '2026-03-22 14:16:24', NULL, NULL, 'active'),
(209, 38, 12, 10.00, 2, '2026-03-22 14:16:24', NULL, NULL, 'active');

-- --------------------------------------------------------

--
-- Table structure for table `nutrients`
--

DROP TABLE IF EXISTS `nutrients`;
CREATE TABLE IF NOT EXISTS `nutrients` (
  `id` int NOT NULL AUTO_INCREMENT,
  `name` varchar(100) NOT NULL,
  `unit` varchar(50) NOT NULL,
  `created_by` int NOT NULL,
  `created_on` datetime NOT NULL,
  `updated_by` int DEFAULT NULL,
  `updated_on` datetime DEFAULT NULL,
  PRIMARY KEY (`id`)
) ENGINE=InnoDB AUTO_INCREMENT=52 DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;

--
-- Dumping data for table `nutrients`
--

INSERT INTO `nutrients` (`id`, `name`, `unit`, `created_by`, `created_on`, `updated_by`, `updated_on`) VALUES
(9, 'Calories', 'kcal', 1, '2025-08-25 02:34:31', 0, '0000-00-00 00:00:00'),
(10, 'Protein', 'g', 1, '2025-08-25 02:35:17', 0, '0000-00-00 00:00:00'),
(11, 'Cholesterol', 'mg', 1, '2025-08-25 02:38:33', 0, '0000-00-00 00:00:00'),
(12, 'Carbohydrates', 'g', 1, '2025-08-25 02:39:06', 0, '0000-00-00 00:00:00'),
(13, 'Fiber', 'g', 1, '2025-08-25 02:39:33', 0, '0000-00-00 00:00:00'),
(14, 'Sugars', 'g', 1, '2025-08-25 02:39:57', 0, '0000-00-00 00:00:00'),
(15, 'Sodium', 'mg', 1, '2025-08-25 02:40:22', 0, '0000-00-00 00:00:00'),
(16, 'Potassium', 'mg', 1, '2025-08-25 02:40:43', 0, '0000-00-00 00:00:00'),
(17, 'Calcium', 'mg', 1, '2025-08-25 02:41:08', 0, '0000-00-00 00:00:00'),
(18, 'Iron', 'mg', 1, '2025-08-25 02:41:30', 0, '0000-00-00 00:00:00'),
(19, 'Magnesium', 'mg', 1, '2025-08-25 02:41:52', 0, '0000-00-00 00:00:00'),
(20, 'Phosphorus', 'mg', 1, '2025-08-25 02:42:18', 0, '0000-00-00 00:00:00'),
(21, 'Zinc', 'mg', 1, '2025-08-25 02:42:44', 0, '0000-00-00 00:00:00'),
(22, 'Vitamin A', 'IU', 1, '2025-08-25 02:43:16', 0, '0000-00-00 00:00:00'),
(23, 'Vitamin B2 (Riboflavin)', 'mg', 1, '2025-08-25 02:57:46', 0, '0000-00-00 00:00:00'),
(24, 'Vitamin B12', 'µg', 1, '2025-08-25 02:58:25', 0, '0000-00-00 00:00:00'),
(25, 'Vitamin D', 'IU', 1, '2025-08-25 02:58:59', 0, '0000-00-00 00:00:00'),
(26, 'Folate (B9)', 'µg', 1, '2025-08-25 03:00:12', 0, '0000-00-00 00:00:00'),
(28, 'Choline', 'mg', 1, '2025-08-25 03:00:26', 0, '0000-00-00 00:00:00'),
(29, 'Vitamin B3', 'mg', 1, '2025-08-25 03:28:17', 0, '0000-00-00 00:00:00'),
(30, 'Vitamin B5 (Pantothenic Acid)', 'mg', 1, '2025-08-25 03:28:58', 0, '0000-00-00 00:00:00'),
(31, 'Vitamin B6 (Pyridoxine)', 'mg', 1, '2025-08-25 03:29:43', 0, '0000-00-00 00:00:00'),
(32, 'Vitamin B7 (Biotin)', 'µg', 1, '2025-08-25 03:30:08', 0, '0000-00-00 00:00:00'),
(33, 'Vitamin B9', 'µg', 1, '2025-08-25 03:30:36', 0, '0000-00-00 00:00:00'),
(34, 'Vitamin B9', 'µg', 1, '2025-08-25 03:30:36', 0, '0000-00-00 00:00:00'),
(35, 'Vitamin B12', 'µg', 1, '2025-08-25 03:31:04', 0, '0000-00-00 00:00:00'),
(36, 'Vitamin C', 'mg', 1, '2025-08-25 03:31:32', 0, '0000-00-00 00:00:00'),
(37, 'Vitamin D', 'IU', 1, '2025-08-25 03:31:51', 0, '0000-00-00 00:00:00'),
(38, 'Vitamin E', 'mg', 1, '2025-08-25 03:32:11', 0, '0000-00-00 00:00:00'),
(39, 'Vitamin K', 'µg', 1, '2025-08-25 03:32:34', 0, '0000-00-00 00:00:00'),
(40, 'Phosphorus', 'mg', 1, '2025-08-25 03:34:06', 0, '0000-00-00 00:00:00'),
(41, 'Bicarbonate', 'mg', 1, '2025-08-25 03:48:11', 0, '0000-00-00 00:00:00'),
(42, 'Sulfate', 'mg', 1, '2025-08-25 03:48:35', 0, '0000-00-00 00:00:00'),
(43, 'Nitrate', 'mg', 1, '2025-08-25 03:49:01', 0, '0000-00-00 00:00:00'),
(44, 'Copper', 'mg', 1, '2025-08-25 03:49:13', 0, '0000-00-00 00:00:00'),
(47, 'Vitamin B1 (Thiamine)', 'mg', 1, '2025-08-25 03:52:59', 0, '0000-00-00 00:00:00'),
(48, 'Vitamin B1 (Thiamine)', 'mg', 1, '2025-08-25 03:53:00', 0, '0000-00-00 00:00:00'),
(49, 'Fat', 'g', 1, '2025-08-29 11:02:30', 0, '0000-00-00 00:00:00');

--
-- Triggers `nutrients`
--
DROP TRIGGER IF EXISTS `t_nutrients_archive`;
DELIMITER $$
CREATE TRIGGER `t_nutrients_archive` BEFORE DELETE ON `nutrients` FOR EACH ROW INSERT INTO
  nutrients_archive (
    select
      *,
      now()
    from
      nutrients
    where
      nutrients.id = old.id
  )
$$
DELIMITER ;
DROP TRIGGER IF EXISTS `t_nutrients_audit`;
DELIMITER $$
CREATE TRIGGER `t_nutrients_audit` BEFORE UPDATE ON `nutrients` FOR EACH ROW INSERT INTO
  nutrients_audit (
    select
      *
    from
      nutrients
    where
      nutrients.id = old.id
  )
$$
DELIMITER ;

-- --------------------------------------------------------

--
-- Table structure for table `nutrients_archive`
--

DROP TABLE IF EXISTS `nutrients_archive`;
CREATE TABLE IF NOT EXISTS `nutrients_archive` (
  `id` int NOT NULL,
  `name` varchar(100) NOT NULL,
  `unit` varchar(50) NOT NULL,
  `created_by` int NOT NULL,
  `created_on` datetime NOT NULL,
  `updated_by` int DEFAULT NULL,
  `updated_on` datetime DEFAULT NULL,
  `deleted_on` datetime DEFAULT NULL
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;

--
-- Dumping data for table `nutrients_archive`
--

INSERT INTO `nutrients_archive` (`id`, `name`, `unit`, `created_by`, `created_on`, `updated_by`, `updated_on`, `deleted_on`) VALUES
(50, 'test', 'test', 2, '2026-02-17 17:32:40', NULL, NULL, '2026-02-17 17:39:07'),
(51, 'test', 'test', 2, '2026-02-17 17:39:21', NULL, NULL, '2026-03-22 13:24:23');

-- --------------------------------------------------------

--
-- Table structure for table `nutrients_audit`
--

DROP TABLE IF EXISTS `nutrients_audit`;
CREATE TABLE IF NOT EXISTS `nutrients_audit` (
  `id` int NOT NULL,
  `name` varchar(100) NOT NULL,
  `unit` varchar(50) NOT NULL,
  `value` int NOT NULL,
  `created_by` int NOT NULL,
  `created_on` datetime NOT NULL,
  `updated_by` int DEFAULT NULL,
  `updated_on` datetime DEFAULT NULL
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;

-- --------------------------------------------------------

--
-- Table structure for table `orders`
--

DROP TABLE IF EXISTS `orders`;
CREATE TABLE IF NOT EXISTS `orders` (
  `order_id` bigint NOT NULL AUTO_INCREMENT,
  `order_number` varchar(50) DEFAULT NULL,
  `user_id` bigint NOT NULL,
  `cart_id` bigint NOT NULL,
  `subtotal` decimal(10,2) DEFAULT '0.00',
  `discount` decimal(10,2) DEFAULT '0.00',
  `gst` decimal(10,2) DEFAULT '0.00',
  `delivery_charge` decimal(10,2) DEFAULT '0.00',
  `grand_total` decimal(10,2) NOT NULL,
  `status` enum('PENDING','CONFIRMED','PROCESSING','COMPLETED','CANCELLED') DEFAULT 'PENDING',
  `created_at` datetime DEFAULT CURRENT_TIMESTAMP,
  `created_on` bigint DEFAULT NULL,
  `updated_at` datetime DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
  `updated_on` bigint DEFAULT NULL,
  `plan_id` bigint NOT NULL,
  PRIMARY KEY (`order_id`),
  UNIQUE KEY `order_number` (`order_number`),
  KEY `idx_order_user` (`user_id`),
  KEY `idx_order_cart` (`cart_id`),
  KEY `idx_order_status` (`status`),
  KEY `idx_orders_created` (`created_at`),
  KEY `idx_orders_number` (`order_number`),
  KEY `idx_orders_plan_id` (`plan_id`)
) ENGINE=InnoDB AUTO_INCREMENT=19 DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;

--
-- Dumping data for table `orders`
--

INSERT INTO `orders` (`order_id`, `order_number`, `user_id`, `cart_id`, `subtotal`, `discount`, `gst`, `delivery_charge`, `grand_total`, `status`, `created_at`, `created_on`, `updated_at`, `updated_on`, `plan_id`) VALUES
(1, 'ZYEAT202606268518', 3, 2, 250.00, 0.00, 0.00, 0.00, 250.00, 'PENDING', '2026-06-26 16:49:03', 3, '2026-06-26 16:49:03', NULL, 0),
(2, 'ZYEAT202606281541', 3, 3, 32.00, 0.00, 0.00, 0.00, 32.00, 'PENDING', '2026-06-28 17:57:31', 3, '2026-06-28 17:57:31', NULL, 0),
(3, 'ZYEAT202606283908', 3, 4, 26.00, 0.00, 0.00, 0.00, 26.00, 'PENDING', '2026-06-28 18:32:10', 3, '2026-06-28 18:32:10', NULL, 0),
(4, 'ZYEAT202606292303', 3, 5, 14.00, 0.00, 0.00, 0.00, 14.00, 'PENDING', '2026-06-29 10:41:08', 3, '2026-06-29 10:41:08', NULL, 0),
(5, 'ZYEAT202607061335', 3, 6, 150.00, 0.00, 0.00, 0.00, 150.00, 'PENDING', '2026-07-06 12:55:46', 3, '2026-07-06 12:55:46', NULL, 0),
(6, 'ZYEAT202607069295', 3, 7, 2930.00, 0.00, 0.00, 0.00, 2930.00, 'CONFIRMED', '2026-07-06 13:11:43', 3, '2026-07-06 13:23:44', 3, 0),
(7, 'ZYEAT202607065842', 3, 8, 220.00, 0.00, 0.00, 0.00, 220.00, 'CONFIRMED', '2026-07-06 13:25:15', 3, '2026-07-06 13:25:23', 3, 0),
(8, 'ZYEAT202607067851', 3, 9, 220.00, 0.00, 0.00, 0.00, 220.00, 'CONFIRMED', '2026-07-06 13:36:34', 3, '2026-07-06 13:36:44', 3, 0),
(9, 'ZYEAT202607077169', 3, 10, 300.00, 0.00, 0.00, 0.00, 300.00, 'PENDING', '2026-07-07 10:55:57', 3, '2026-07-07 10:55:57', NULL, 1),
(10, 'ZYEAT202607071409', 3, 11, 2640.00, 0.00, 0.00, 0.00, 2640.00, 'CONFIRMED', '2026-07-07 11:01:24', 3, '2026-07-07 11:36:02', 3, 1),
(11, 'ZYEAT202607073115', 3, 12, 170.00, 0.00, 0.00, 0.00, 170.00, 'CONFIRMED', '2026-07-07 11:49:30', 3, '2026-07-07 11:49:35', 3, 1),
(12, 'ZYEAT202607071971', 3, 13, 220.00, 0.00, 0.00, 0.00, 220.00, 'CONFIRMED', '2026-07-07 12:26:48', 3, '2026-07-07 12:26:52', 3, 1),
(13, 'ZYEAT202607078459', 3, 14, 3660.00, 0.00, 0.00, 0.00, 3660.00, 'CONFIRMED', '2026-07-07 12:30:13', 3, '2026-07-07 12:30:21', 3, 1),
(14, 'ZYEAT202607073849', 3, 15, 170.00, 0.00, 0.00, 0.00, 170.00, 'CONFIRMED', '2026-07-07 12:33:37', 3, '2026-07-07 12:33:46', 3, 1),
(15, 'ZYEAT202607076498', 3, 16, 220.00, 0.00, 0.00, 0.00, 220.00, 'CONFIRMED', '2026-07-07 12:35:37', 3, '2026-07-07 12:35:48', 3, 1),
(16, 'ZYEAT202607079501', 3, 17, 220.00, 0.00, 0.00, 0.00, 220.00, 'CONFIRMED', '2026-07-07 13:18:25', 3, '2026-07-07 13:18:30', 3, 1),
(17, 'ZYEAT202607075236', 3, 18, 280.00, 0.00, 0.00, 0.00, 280.00, 'CONFIRMED', '2026-07-07 13:21:19', 3, '2026-07-07 13:21:27', 3, 1),
(18, 'ZYEAT202607075680', 3, 19, 380.00, 0.00, 0.00, 0.00, 380.00, 'CONFIRMED', '2026-07-07 15:13:24', 3, '2026-07-07 15:13:28', 3, 1);

--
-- Triggers `orders`
--
DROP TRIGGER IF EXISTS `trg_orders_delete`;
DELIMITER $$
CREATE TRIGGER `trg_orders_delete` BEFORE DELETE ON `orders` FOR EACH ROW BEGIN
 INSERT INTO orders_archive
 SELECT *,CURRENT_TIMESTAMP FROM orders WHERE order_id=OLD.order_id;
END
$$
DELIMITER ;
DROP TRIGGER IF EXISTS `trg_orders_insert`;
DELIMITER $$
CREATE TRIGGER `trg_orders_insert` AFTER INSERT ON `orders` FOR EACH ROW BEGIN
 INSERT INTO orders_audit(order_id,action_type,new_status,action_by)
 VALUES(NEW.order_id,'INSERT',NEW.status,NEW.created_on);
END
$$
DELIMITER ;
DROP TRIGGER IF EXISTS `trg_orders_update`;
DELIMITER $$
CREATE TRIGGER `trg_orders_update` AFTER UPDATE ON `orders` FOR EACH ROW BEGIN
 INSERT INTO orders_audit(order_id,action_type,old_status,new_status,action_by)
 VALUES(NEW.order_id,'UPDATE',OLD.status,NEW.status,NEW.updated_on);
END
$$
DELIMITER ;

-- --------------------------------------------------------

--
-- Table structure for table `orders_archive`
--

DROP TABLE IF EXISTS `orders_archive`;
CREATE TABLE IF NOT EXISTS `orders_archive` (
  `order_id` bigint NOT NULL AUTO_INCREMENT,
  `order_number` varchar(50) DEFAULT NULL,
  `user_id` bigint NOT NULL,
  `cart_id` bigint NOT NULL,
  `subtotal` decimal(10,2) DEFAULT '0.00',
  `discount` decimal(10,2) DEFAULT '0.00',
  `gst` decimal(10,2) DEFAULT '0.00',
  `delivery_charge` decimal(10,2) DEFAULT '0.00',
  `grand_total` decimal(10,2) NOT NULL,
  `status` enum('PENDING','CONFIRMED','PROCESSING','COMPLETED','CANCELLED') DEFAULT 'PENDING',
  `created_at` datetime DEFAULT CURRENT_TIMESTAMP,
  `created_on` bigint DEFAULT NULL,
  `updated_at` datetime DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
  `updated_on` bigint DEFAULT NULL,
  `archived_at` datetime DEFAULT CURRENT_TIMESTAMP,
  PRIMARY KEY (`order_id`),
  UNIQUE KEY `order_number` (`order_number`),
  KEY `idx_order_user` (`user_id`),
  KEY `idx_order_cart` (`cart_id`),
  KEY `idx_order_status` (`status`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;

-- --------------------------------------------------------

--
-- Table structure for table `orders_audit`
--

DROP TABLE IF EXISTS `orders_audit`;
CREATE TABLE IF NOT EXISTS `orders_audit` (
  `audit_id` bigint NOT NULL AUTO_INCREMENT,
  `order_id` bigint DEFAULT NULL,
  `action_type` varchar(20) DEFAULT NULL,
  `old_status` varchar(30) DEFAULT NULL,
  `new_status` varchar(30) DEFAULT NULL,
  `action_by` bigint DEFAULT NULL,
  `action_date` datetime DEFAULT CURRENT_TIMESTAMP,
  PRIMARY KEY (`audit_id`)
) ENGINE=InnoDB AUTO_INCREMENT=42 DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;

--
-- Dumping data for table `orders_audit`
--

INSERT INTO `orders_audit` (`audit_id`, `order_id`, `action_type`, `old_status`, `new_status`, `action_by`, `action_date`) VALUES
(1, 1, 'INSERT', NULL, 'PENDING', 3, '2026-06-26 16:49:03'),
(2, 2, 'INSERT', NULL, 'PENDING', 3, '2026-06-28 17:57:31'),
(3, 3, 'INSERT', NULL, 'PENDING', 3, '2026-06-28 18:32:10'),
(4, 4, 'INSERT', NULL, 'PENDING', 3, '2026-06-29 10:41:08'),
(5, 5, 'INSERT', NULL, 'PENDING', 3, '2026-07-06 12:55:46'),
(6, 6, 'INSERT', NULL, 'PENDING', 3, '2026-07-06 13:11:43'),
(7, 6, 'UPDATE', 'PENDING', 'CONFIRMED', 3, '2026-07-06 13:23:44'),
(8, 7, 'INSERT', NULL, 'PENDING', 3, '2026-07-06 13:25:15'),
(9, 7, 'UPDATE', 'PENDING', 'CONFIRMED', 3, '2026-07-06 13:25:23'),
(10, 8, 'INSERT', NULL, 'PENDING', 3, '2026-07-06 13:36:34'),
(11, 8, 'UPDATE', 'PENDING', 'CONFIRMED', 3, '2026-07-06 13:36:44'),
(12, 9, 'INSERT', NULL, 'PENDING', 3, '2026-07-07 10:55:57'),
(14, 10, 'INSERT', NULL, 'PENDING', 3, '2026-07-07 11:01:24'),
(25, 10, 'UPDATE', 'PENDING', 'CONFIRMED', 3, '2026-07-07 11:36:02'),
(26, 11, 'INSERT', NULL, 'PENDING', 3, '2026-07-07 11:49:30'),
(27, 11, 'UPDATE', 'PENDING', 'CONFIRMED', 3, '2026-07-07 11:49:35'),
(28, 12, 'INSERT', NULL, 'PENDING', 3, '2026-07-07 12:26:48'),
(29, 12, 'UPDATE', 'PENDING', 'CONFIRMED', 3, '2026-07-07 12:26:52'),
(30, 13, 'INSERT', NULL, 'PENDING', 3, '2026-07-07 12:30:13'),
(31, 13, 'UPDATE', 'PENDING', 'CONFIRMED', 3, '2026-07-07 12:30:21'),
(32, 14, 'INSERT', NULL, 'PENDING', 3, '2026-07-07 12:33:37'),
(33, 14, 'UPDATE', 'PENDING', 'CONFIRMED', 3, '2026-07-07 12:33:46'),
(34, 15, 'INSERT', NULL, 'PENDING', 3, '2026-07-07 12:35:37'),
(35, 15, 'UPDATE', 'PENDING', 'CONFIRMED', 3, '2026-07-07 12:35:48'),
(36, 16, 'INSERT', NULL, 'PENDING', 3, '2026-07-07 13:18:25'),
(37, 16, 'UPDATE', 'PENDING', 'CONFIRMED', 3, '2026-07-07 13:18:30'),
(38, 17, 'INSERT', NULL, 'PENDING', 3, '2026-07-07 13:21:19'),
(39, 17, 'UPDATE', 'PENDING', 'CONFIRMED', 3, '2026-07-07 13:21:27'),
(40, 18, 'INSERT', NULL, 'PENDING', 3, '2026-07-07 15:13:24'),
(41, 18, 'UPDATE', 'PENDING', 'CONFIRMED', 3, '2026-07-07 15:13:28');

-- --------------------------------------------------------

--
-- Table structure for table `payments`
--

DROP TABLE IF EXISTS `payments`;
CREATE TABLE IF NOT EXISTS `payments` (
  `payment_id` bigint NOT NULL AUTO_INCREMENT,
  `order_id` bigint NOT NULL,
  `transaction_id` varchar(150) DEFAULT NULL,
  `payment_gateway` varchar(100) DEFAULT NULL,
  `payment_method` varchar(100) DEFAULT NULL,
  `amount` decimal(10,2) NOT NULL,
  `payment_status` enum('PENDING','SUCCESS','FAILED','REFUNDED') DEFAULT 'PENDING',
  `paid_at` datetime DEFAULT NULL,
  `created_at` datetime DEFAULT CURRENT_TIMESTAMP,
  `created_on` bigint DEFAULT NULL,
  `updated_at` datetime DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
  `updated_on` bigint DEFAULT NULL,
  PRIMARY KEY (`payment_id`),
  KEY `idx_payment_order` (`order_id`),
  KEY `idx_payment_status` (`payment_status`),
  KEY `idx_payments_created` (`created_at`)
) ENGINE=InnoDB AUTO_INCREMENT=19 DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;

--
-- Dumping data for table `payments`
--

INSERT INTO `payments` (`payment_id`, `order_id`, `transaction_id`, `payment_gateway`, `payment_method`, `amount`, `payment_status`, `paid_at`, `created_at`, `created_on`, `updated_at`, `updated_on`) VALUES
(1, 1, NULL, NULL, NULL, 250.00, 'PENDING', NULL, '2026-06-26 16:49:03', 3, '2026-06-26 16:49:03', NULL),
(2, 2, NULL, 'COD', 'COD', 32.00, 'PENDING', NULL, '2026-06-28 17:57:31', 3, '2026-06-28 17:57:39', 3),
(3, 3, NULL, 'RAZORPAY', 'ONLINE', 26.00, 'PENDING', NULL, '2026-06-28 18:32:10', 3, '2026-06-28 18:32:14', 3),
(4, 4, NULL, 'RAZORPAY', 'ONLINE', 14.00, 'PENDING', NULL, '2026-06-29 10:41:08', 3, '2026-06-29 10:41:26', 3),
(5, 5, NULL, 'RAZORPAY', 'ONLINE', 150.00, 'PENDING', NULL, '2026-07-06 12:55:46', 3, '2026-07-06 12:58:46', 3),
(6, 6, 'COD-1783324424503', 'COD', 'COD', 2930.00, 'SUCCESS', '2026-07-06 13:23:44', '2026-07-06 13:11:44', 3, '2026-07-06 13:23:44', 3),
(7, 7, 'COD-1783324523079', 'COD', 'COD', 220.00, 'SUCCESS', '2026-07-06 13:25:23', '2026-07-06 13:25:15', 3, '2026-07-06 13:25:23', 3),
(8, 8, 'COD-1783325204888', 'COD', 'COD', 220.00, 'SUCCESS', '2026-07-06 13:36:44', '2026-07-06 13:36:34', 3, '2026-07-06 13:36:44', 3),
(9, 9, NULL, 'COD', 'COD', 300.00, 'PENDING', NULL, '2026-07-07 10:56:09', 3, '2026-07-07 10:56:09', NULL),
(10, 10, 'COD-1783404362571', 'COD', 'COD', 2640.00, 'SUCCESS', '2026-07-07 11:36:02', '2026-07-07 11:01:31', 3, '2026-07-07 11:36:02', 3),
(11, 11, 'TEST-1783405175917', 'RAZORPAY', 'ONLINE', 170.00, 'SUCCESS', '2026-07-07 11:49:35', '2026-07-07 11:49:35', 3, '2026-07-07 11:49:35', 3),
(12, 12, 'COD-1783407411993', 'COD', 'COD', 220.00, 'SUCCESS', '2026-07-07 12:26:52', '2026-07-07 12:26:51', 3, '2026-07-07 12:26:52', 3),
(13, 13, 'COD-1783407621454', 'COD', 'COD', 3660.00, 'SUCCESS', '2026-07-07 12:30:21', '2026-07-07 12:30:21', 3, '2026-07-07 12:30:21', 3),
(14, 14, 'COD-1783407826539', 'COD', 'COD', 170.00, 'SUCCESS', '2026-07-07 12:33:46', '2026-07-07 12:33:46', 3, '2026-07-07 12:33:46', 3),
(15, 15, 'COD-1783407948670', 'COD', 'COD', 220.00, 'SUCCESS', '2026-07-07 12:35:48', '2026-07-07 12:35:48', 3, '2026-07-07 12:35:48', 3),
(16, 16, 'COD-1783410510455', 'COD', 'COD', 220.00, 'SUCCESS', '2026-07-07 13:18:30', '2026-07-07 13:18:30', 3, '2026-07-07 13:18:30', 3),
(17, 17, 'TEST-1783410687254', 'RAZORPAY', 'ONLINE', 280.00, 'SUCCESS', '2026-07-07 13:21:27', '2026-07-07 13:21:27', 3, '2026-07-07 13:21:27', 3),
(18, 18, 'COD-1783417408519', 'COD', 'COD', 380.00, 'SUCCESS', '2026-07-07 15:13:28', '2026-07-07 15:13:28', 3, '2026-07-07 15:13:28', 3);

--
-- Triggers `payments`
--
DROP TRIGGER IF EXISTS `trg_payments_delete`;
DELIMITER $$
CREATE TRIGGER `trg_payments_delete` BEFORE DELETE ON `payments` FOR EACH ROW BEGIN
 INSERT INTO payments_archive
 SELECT *,CURRENT_TIMESTAMP FROM payments WHERE payment_id=OLD.payment_id;
END
$$
DELIMITER ;
DROP TRIGGER IF EXISTS `trg_payments_insert`;
DELIMITER $$
CREATE TRIGGER `trg_payments_insert` AFTER INSERT ON `payments` FOR EACH ROW BEGIN
 INSERT INTO payments_audit(payment_id,action_type,new_status,action_by)
 VALUES(NEW.payment_id,'INSERT',NEW.payment_status,NEW.created_on);
END
$$
DELIMITER ;
DROP TRIGGER IF EXISTS `trg_payments_update`;
DELIMITER $$
CREATE TRIGGER `trg_payments_update` AFTER UPDATE ON `payments` FOR EACH ROW BEGIN
 INSERT INTO payments_audit(payment_id,action_type,old_status,new_status,action_by)
 VALUES(NEW.payment_id,'UPDATE',OLD.payment_status,NEW.payment_status,NEW.updated_on);
END
$$
DELIMITER ;

-- --------------------------------------------------------

--
-- Table structure for table `payments_archive`
--

DROP TABLE IF EXISTS `payments_archive`;
CREATE TABLE IF NOT EXISTS `payments_archive` (
  `payment_id` bigint NOT NULL AUTO_INCREMENT,
  `order_id` bigint NOT NULL,
  `transaction_id` varchar(150) DEFAULT NULL,
  `payment_gateway` varchar(100) DEFAULT NULL,
  `payment_method` varchar(100) DEFAULT NULL,
  `amount` decimal(10,2) NOT NULL,
  `payment_status` enum('PENDING','SUCCESS','FAILED','REFUNDED') DEFAULT 'PENDING',
  `paid_at` datetime DEFAULT NULL,
  `created_at` datetime DEFAULT CURRENT_TIMESTAMP,
  `created_on` bigint DEFAULT NULL,
  `updated_at` datetime DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
  `updated_on` bigint DEFAULT NULL,
  `archived_at` datetime DEFAULT CURRENT_TIMESTAMP,
  PRIMARY KEY (`payment_id`),
  KEY `idx_payment_order` (`order_id`),
  KEY `idx_payment_status` (`payment_status`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;

-- --------------------------------------------------------

--
-- Table structure for table `payments_audit`
--

DROP TABLE IF EXISTS `payments_audit`;
CREATE TABLE IF NOT EXISTS `payments_audit` (
  `audit_id` bigint NOT NULL AUTO_INCREMENT,
  `payment_id` bigint DEFAULT NULL,
  `action_type` varchar(20) DEFAULT NULL,
  `old_status` varchar(30) DEFAULT NULL,
  `new_status` varchar(30) DEFAULT NULL,
  `action_by` bigint DEFAULT NULL,
  `action_date` datetime DEFAULT CURRENT_TIMESTAMP,
  PRIMARY KEY (`audit_id`)
) ENGINE=InnoDB AUTO_INCREMENT=61 DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;

--
-- Dumping data for table `payments_audit`
--

INSERT INTO `payments_audit` (`audit_id`, `payment_id`, `action_type`, `old_status`, `new_status`, `action_by`, `action_date`) VALUES
(1, 1, 'INSERT', NULL, 'PENDING', 3, '2026-06-26 16:49:03'),
(2, 2, 'INSERT', NULL, 'PENDING', 3, '2026-06-28 17:57:31'),
(3, 2, 'UPDATE', 'PENDING', 'PENDING', 3, '2026-06-28 17:57:39'),
(4, 3, 'INSERT', NULL, 'PENDING', 3, '2026-06-28 18:32:10'),
(5, 3, 'UPDATE', 'PENDING', 'PENDING', 3, '2026-06-28 18:32:14'),
(6, 4, 'INSERT', NULL, 'PENDING', 3, '2026-06-29 10:41:08'),
(7, 4, 'UPDATE', 'PENDING', 'PENDING', 3, '2026-06-29 10:41:26'),
(8, 5, 'INSERT', NULL, 'PENDING', 3, '2026-07-06 12:55:46'),
(9, 5, 'UPDATE', 'PENDING', 'PENDING', 3, '2026-07-06 12:58:46'),
(10, 6, 'INSERT', NULL, 'PENDING', 3, '2026-07-06 13:11:44'),
(11, 6, 'UPDATE', 'PENDING', 'PENDING', 3, '2026-07-06 13:11:49'),
(12, 6, 'UPDATE', 'PENDING', 'PENDING', 3, '2026-07-06 13:23:44'),
(13, 6, 'UPDATE', 'PENDING', 'SUCCESS', 3, '2026-07-06 13:23:44'),
(14, 7, 'INSERT', NULL, 'PENDING', 3, '2026-07-06 13:25:15'),
(15, 7, 'UPDATE', 'PENDING', 'PENDING', 3, '2026-07-06 13:25:22'),
(16, 7, 'UPDATE', 'PENDING', 'SUCCESS', 3, '2026-07-06 13:25:23'),
(17, 8, 'INSERT', NULL, 'PENDING', 3, '2026-07-06 13:36:34'),
(18, 8, 'UPDATE', 'PENDING', 'PENDING', 3, '2026-07-06 13:36:44'),
(19, 8, 'UPDATE', 'PENDING', 'SUCCESS', 3, '2026-07-06 13:36:44'),
(20, 9, 'INSERT', NULL, 'PENDING', 3, '2026-07-07 10:56:09'),
(22, 10, 'INSERT', NULL, 'PENDING', 3, '2026-07-07 11:01:31'),
(24, 10, 'UPDATE', 'PENDING', 'PENDING', 3, '2026-07-07 11:01:47'),
(26, 10, 'UPDATE', 'PENDING', 'PENDING', 3, '2026-07-07 11:04:27'),
(28, 10, 'UPDATE', 'PENDING', 'PENDING', 3, '2026-07-07 11:05:12'),
(30, 10, 'UPDATE', 'PENDING', 'PENDING', 3, '2026-07-07 11:11:51'),
(32, 10, 'UPDATE', 'PENDING', 'PENDING', 3, '2026-07-07 11:17:52'),
(34, 10, 'UPDATE', 'PENDING', 'PENDING', 3, '2026-07-07 11:18:41'),
(36, 10, 'UPDATE', 'PENDING', 'PENDING', 3, '2026-07-07 11:27:11'),
(38, 10, 'UPDATE', 'PENDING', 'PENDING', 3, '2026-07-07 11:27:32'),
(39, 10, 'UPDATE', 'PENDING', 'PENDING', 3, '2026-07-07 11:30:24'),
(41, 10, 'UPDATE', 'PENDING', 'PENDING', 3, '2026-07-07 11:32:41'),
(43, 10, 'UPDATE', 'PENDING', 'PENDING', 3, '2026-07-07 11:36:02'),
(44, 10, 'UPDATE', 'PENDING', 'SUCCESS', 3, '2026-07-07 11:36:02'),
(45, 11, 'INSERT', NULL, 'PENDING', 3, '2026-07-07 11:49:35'),
(46, 11, 'UPDATE', 'PENDING', 'SUCCESS', 3, '2026-07-07 11:49:35'),
(47, 12, 'INSERT', NULL, 'PENDING', 3, '2026-07-07 12:26:51'),
(48, 12, 'UPDATE', 'PENDING', 'SUCCESS', 3, '2026-07-07 12:26:52'),
(49, 13, 'INSERT', NULL, 'PENDING', 3, '2026-07-07 12:30:21'),
(50, 13, 'UPDATE', 'PENDING', 'SUCCESS', 3, '2026-07-07 12:30:21'),
(51, 14, 'INSERT', NULL, 'PENDING', 3, '2026-07-07 12:33:46'),
(52, 14, 'UPDATE', 'PENDING', 'SUCCESS', 3, '2026-07-07 12:33:46'),
(53, 15, 'INSERT', NULL, 'PENDING', 3, '2026-07-07 12:35:48'),
(54, 15, 'UPDATE', 'PENDING', 'SUCCESS', 3, '2026-07-07 12:35:48'),
(55, 16, 'INSERT', NULL, 'PENDING', 3, '2026-07-07 13:18:30'),
(56, 16, 'UPDATE', 'PENDING', 'SUCCESS', 3, '2026-07-07 13:18:30'),
(57, 17, 'INSERT', NULL, 'PENDING', 3, '2026-07-07 13:21:27'),
(58, 17, 'UPDATE', 'PENDING', 'SUCCESS', 3, '2026-07-07 13:21:27'),
(59, 18, 'INSERT', NULL, 'PENDING', 3, '2026-07-07 15:13:28'),
(60, 18, 'UPDATE', 'PENDING', 'SUCCESS', 3, '2026-07-07 15:13:28');

-- --------------------------------------------------------

--
-- Table structure for table `plans`
--

DROP TABLE IF EXISTS `plans`;
CREATE TABLE IF NOT EXISTS `plans` (
  `plan_id` bigint NOT NULL AUTO_INCREMENT,
  `plan_name` varchar(100) NOT NULL,
  `description` text,
  `total_days` int NOT NULL,
  `price` decimal(10,2) NOT NULL DEFAULT '0.00',
  `image` varchar(255) DEFAULT NULL,
  `is_active` tinyint(1) DEFAULT '1',
  `status` enum('ACTIVE','INACTIVE') DEFAULT 'ACTIVE',
  `created_at` datetime DEFAULT CURRENT_TIMESTAMP,
  `created_on` bigint DEFAULT NULL,
  `updated_at` datetime DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
  `updated_on` bigint DEFAULT NULL,
  PRIMARY KEY (`plan_id`),
  KEY `idx_plan_status` (`status`),
  KEY `idx_plan_days` (`total_days`)
) ENGINE=InnoDB AUTO_INCREMENT=9 DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;

--
-- Dumping data for table `plans`
--

INSERT INTO `plans` (`plan_id`, `plan_name`, `description`, `total_days`, `price`, `image`, `is_active`, `status`, `created_at`, `created_on`, `updated_at`, `updated_on`) VALUES
(1, '3 Days', 'Starter Plan', 3, 499.00, NULL, 1, 'ACTIVE', '2026-06-26 12:04:01', 1, '2026-06-26 12:04:01', NULL),
(2, '7 Days', 'Weekly Plan', 7, 999.00, NULL, 1, 'ACTIVE', '2026-06-26 12:04:01', 1, '2026-06-26 12:04:01', NULL);

--
-- Triggers `plans`
--
DROP TRIGGER IF EXISTS `trg_plans_delete`;
DELIMITER $$
CREATE TRIGGER `trg_plans_delete` BEFORE DELETE ON `plans` FOR EACH ROW BEGIN

INSERT INTO plans_archive
SELECT *,
CURRENT_TIMESTAMP
FROM plans
WHERE plan_id=OLD.plan_id;

INSERT INTO plans_audit
(
plan_id,
action_type,
old_plan_name,
old_price,
action_by
)
VALUES
(
OLD.plan_id,
'DELETE',
OLD.plan_name,
OLD.price,
OLD.updated_on
);

END
$$
DELIMITER ;
DROP TRIGGER IF EXISTS `trg_plans_insert`;
DELIMITER $$
CREATE TRIGGER `trg_plans_insert` AFTER INSERT ON `plans` FOR EACH ROW BEGIN

INSERT INTO plans_audit
(
plan_id,
action_type,
new_plan_name,
new_price,
action_by
)
VALUES
(
NEW.plan_id,
'INSERT',
NEW.plan_name,
NEW.price,
NEW.created_on
);

END
$$
DELIMITER ;
DROP TRIGGER IF EXISTS `trg_plans_update`;
DELIMITER $$
CREATE TRIGGER `trg_plans_update` AFTER UPDATE ON `plans` FOR EACH ROW BEGIN

INSERT INTO plans_audit
(
plan_id,
action_type,
old_plan_name,
new_plan_name,
old_price,
new_price,
action_by
)
VALUES
(
NEW.plan_id,
'UPDATE',
OLD.plan_name,
NEW.plan_name,
OLD.price,
NEW.price,
NEW.updated_on
);

END
$$
DELIMITER ;

-- --------------------------------------------------------

--
-- Table structure for table `plans_archive`
--

DROP TABLE IF EXISTS `plans_archive`;
CREATE TABLE IF NOT EXISTS `plans_archive` (
  `plan_id` bigint NOT NULL AUTO_INCREMENT,
  `plan_name` varchar(100) NOT NULL,
  `description` text,
  `total_days` int NOT NULL,
  `price` decimal(10,2) NOT NULL,
  `image` varchar(255) DEFAULT NULL,
  `is_active` tinyint(1) DEFAULT '1',
  `status` enum('ACTIVE','INACTIVE') DEFAULT 'ACTIVE',
  `created_at` datetime DEFAULT CURRENT_TIMESTAMP,
  `created_on` bigint DEFAULT NULL,
  `updated_at` datetime DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
  `updated_on` bigint DEFAULT NULL,
  `archived_at` datetime DEFAULT CURRENT_TIMESTAMP,
  PRIMARY KEY (`plan_id`)
) ENGINE=InnoDB AUTO_INCREMENT=9 DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;

--
-- Dumping data for table `plans_archive`
--

INSERT INTO `plans_archive` (`plan_id`, `plan_name`, `description`, `total_days`, `price`, `image`, `is_active`, `status`, `created_at`, `created_on`, `updated_at`, `updated_on`, `archived_at`) VALUES
(3, '15 Days', 'Half Month Plan', 15, 1999.00, NULL, 1, 'ACTIVE', '2026-06-26 12:04:01', 1, '2026-06-26 12:04:01', NULL, '2026-07-01 18:17:10'),
(4, '30 Days', 'Monthly Plan', 30, 3499.00, NULL, 1, 'ACTIVE', '2026-06-26 12:04:01', 1, '2026-06-26 12:04:01', NULL, '2026-07-01 18:17:10'),
(5, '3 Days', 'Starter', 3, 499.00, NULL, 1, 'ACTIVE', '2026-06-26 12:16:30', 1, '2026-06-26 12:16:30', NULL, '2026-06-28 17:50:00'),
(6, '7 Days', 'Weekly', 7, 999.00, NULL, 1, 'ACTIVE', '2026-06-26 12:16:30', 1, '2026-06-26 12:16:30', NULL, '2026-06-28 17:50:00'),
(7, '15 Days', 'Half Month', 15, 1999.00, NULL, 1, 'ACTIVE', '2026-06-26 12:16:30', 1, '2026-06-26 12:16:30', NULL, '2026-06-28 17:50:00'),
(8, '30 Days', 'Monthly', 30, 3499.00, NULL, 1, 'ACTIVE', '2026-06-26 12:16:30', 1, '2026-06-26 12:16:30', NULL, '2026-06-28 17:50:00');

-- --------------------------------------------------------

--
-- Table structure for table `plans_audit`
--

DROP TABLE IF EXISTS `plans_audit`;
CREATE TABLE IF NOT EXISTS `plans_audit` (
  `audit_id` bigint NOT NULL AUTO_INCREMENT,
  `plan_id` bigint DEFAULT NULL,
  `action_type` varchar(30) DEFAULT NULL,
  `old_plan_name` varchar(100) DEFAULT NULL,
  `new_plan_name` varchar(100) DEFAULT NULL,
  `old_price` decimal(10,2) DEFAULT NULL,
  `new_price` decimal(10,2) DEFAULT NULL,
  `action_by` bigint DEFAULT NULL,
  `action_date` datetime DEFAULT CURRENT_TIMESTAMP,
  PRIMARY KEY (`audit_id`)
) ENGINE=InnoDB AUTO_INCREMENT=17 DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;

--
-- Dumping data for table `plans_audit`
--

INSERT INTO `plans_audit` (`audit_id`, `plan_id`, `action_type`, `old_plan_name`, `new_plan_name`, `old_price`, `new_price`, `action_by`, `action_date`) VALUES
(1, 1, 'INSERT', NULL, '3 Days', NULL, 499.00, 1, '2026-06-26 12:04:01'),
(2, 2, 'INSERT', NULL, '7 Days', NULL, 999.00, 1, '2026-06-26 12:04:01'),
(3, 3, 'INSERT', NULL, '15 Days', NULL, 1999.00, 1, '2026-06-26 12:04:01'),
(4, 4, 'INSERT', NULL, '30 Days', NULL, 3499.00, 1, '2026-06-26 12:04:01'),
(5, 5, 'INSERT', NULL, '3 Days', NULL, 499.00, 1, '2026-06-26 12:16:30'),
(6, 6, 'INSERT', NULL, '7 Days', NULL, 999.00, 1, '2026-06-26 12:16:30'),
(7, 7, 'INSERT', NULL, '15 Days', NULL, 1999.00, 1, '2026-06-26 12:16:30'),
(8, 8, 'INSERT', NULL, '30 Days', NULL, 3499.00, 1, '2026-06-26 12:16:30'),
(9, 5, 'DELETE', '3 Days', NULL, 499.00, NULL, NULL, '2026-06-28 17:50:00'),
(10, 6, 'DELETE', '7 Days', NULL, 999.00, NULL, NULL, '2026-06-28 17:50:00'),
(11, 7, 'DELETE', '15 Days', NULL, 1999.00, NULL, NULL, '2026-06-28 17:50:00'),
(12, 8, 'DELETE', '30 Days', NULL, 3499.00, NULL, NULL, '2026-06-28 17:50:00'),
(15, 3, 'DELETE', '15 Days', NULL, 1999.00, NULL, NULL, '2026-07-01 18:17:10'),
(16, 4, 'DELETE', '30 Days', NULL, 3499.00, NULL, NULL, '2026-07-01 18:17:10');

-- --------------------------------------------------------

--
-- Table structure for table `products`
--

DROP TABLE IF EXISTS `products`;
CREATE TABLE IF NOT EXISTS `products` (
  `product_id` bigint NOT NULL AUTO_INCREMENT,
  `product_name` varchar(200) NOT NULL,
  `product_unit` varchar(50) NOT NULL,
  `quantity` int NOT NULL,
  `image` varchar(255) DEFAULT NULL,
  `product_category` enum('veg','non-veg') DEFAULT NULL,
  `description` text,
  `cost_price` decimal(10,2) DEFAULT NULL,
  `selling_price` decimal(10,2) DEFAULT NULL,
  `status` varchar(50) NOT NULL DEFAULT 'active',
  `created_by` int NOT NULL,
  `created_on` datetime NOT NULL,
  `updated_by` int DEFAULT NULL,
  `updated_on` datetime DEFAULT NULL,
  PRIMARY KEY (`product_id`)
) ENGINE=InnoDB AUTO_INCREMENT=39 DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;

--
-- Dumping data for table `products`
--

INSERT INTO `products` (`product_id`, `product_name`, `product_unit`, `quantity`, `image`, `product_category`, `description`, `cost_price`, `selling_price`, `status`, `created_by`, `created_on`, `updated_by`, `updated_on`) VALUES
(2, 'Dates', 'grams', 10, '1756463241_937482440547973a7a0e.png', 'veg', 'gj\r\n', 4.00, 5.60, 'active', 1, '2025-08-29 15:57:21', 2, '2026-03-25 14:49:39'),
(3, 'Black Raisins', 'grams', 10, '1756466098_a5c7d48959af60844842.png', 'veg', 'Black seeds', 6.00, 8.40, 'active', 1, '2025-08-29 16:44:58', NULL, NULL),
(4, 'Walnuts', 'grams', 10, '1756466582_9ac67bea063f6433b82c.png', 'veg', 'Walnuts ', 18.00, 25.00, 'active', 1, '2025-08-29 16:53:02', NULL, NULL),
(5, 'Almonds', 'grams', 10, '1756466787_4d667899e3a43e8a7ade.png', 'veg', 'Almonds', 18.00, 25.00, 'active', 1, '2025-08-29 16:56:27', NULL, NULL),
(6, 'Chicken', 'grams', 10, '1756468103_4acc0b15f9d24ea6e21e.jpeg', 'non-veg', 'chicken', 2.50, 4.00, 'active', 1, '2025-08-29 17:18:23', NULL, NULL),
(7, 'Mung Bean Sprouts', 'grams', 100, '1756479738_cfa7f840a9d64b49fcac.jpg', 'veg', 'Mung Bean Sprouts', 30.00, 35.00, 'active', 1, '2025-08-29 20:32:18', NULL, NULL),
(8, 'Green Gram(Moong)', 'grams', 100, '1756482341_e7c6346ec54a81602286.jpg', 'veg', 'Green Gram(Moong)', 10.00, 15.00, 'active', 1, '2025-08-29 21:15:41', NULL, NULL),
(9, 'Bengal Gram(Chana)', 'grams', 100, '1756482544_3c23e0192fb4e47cb55e.jpg', 'veg', 'Bengal Gram(Chana)', 8.00, 12.00, 'active', 1, '2025-08-29 21:19:04', NULL, NULL),
(10, 'Black Gram (Urad)', 'grams', 100, '1756482737_3f4b1540ebfd99ddf057.jpg', 'veg', 'Black Gram( Urad) ', 12.00, 18.00, 'active', 1, '2025-08-29 21:22:17', NULL, NULL),
(11, 'Horse Gram (kulthi)', 'grams', 100, '1756482881_612871f3ded8b960a8eb.jpg', 'veg', 'Horse Gram (kulthi)', 10.00, 14.00, 'active', 1, '2025-08-29 21:24:41', NULL, NULL),
(12, 'Moth Beans (Matki)', 'grams', 100, '1756482994_f513bf4fed4f1f808772.jpg', 'veg', 'Moth Beans (Matki)', 12.00, 16.00, 'active', 1, '2025-08-29 21:26:34', NULL, NULL),
(14, 'Cowpea (Chawil/ Alasanda)', 'grams', 100, '1756483186_156c6e536a6105879d33.jpg', 'veg', 'Cowpea (Chawil/ Alasanda)', 12.00, 18.00, 'active', 1, '2025-08-29 21:29:46', NULL, NULL),
(15, 'Fenugreek (Methi)', 'grams', 100, '1756483309_81f7040abbcb6200a63a.jpg', 'veg', 'Fenugreek (Methi)', 15.00, 20.00, 'active', 1, '2025-08-29 21:31:49', NULL, NULL),
(16, 'Wheat Sprouts', 'grams', 100, '1756483416_506fd49420acb58bca8f.jpg', 'veg', 'Wheat Sprouts', 8.00, 12.00, 'active', 1, '2025-08-29 21:33:36', NULL, NULL),
(17, 'Alfalfa Sprouts', 'grams', 100, '1756483548_63cf4a42731ab9bd64ec.jpg', 'veg', 'Alfalfa Sprouts', 25.00, 40.00, 'active', 1, '2025-08-29 21:35:48', NULL, NULL),
(18, 'Pea Sprouts (Batani)', 'grams', 100, '1756483747_29bd21ffcb7375b5d614.jpg', 'veg', 'Pea Sprouts (Batani)', 12.00, 18.00, 'active', 1, '2025-08-29 21:39:07', NULL, NULL),
(19, 'Sunflower Sprouts ', 'grams', 100, '1756483860_7964ab88627c2ba2847b.jpg', 'veg', 'Sunflower Sprouts ', 25.00, 40.00, 'active', 1, '2025-08-29 21:41:00', NULL, NULL),
(20, 'Radish Sprouts', 'grams', 100, '1756483951_5900de9ed84d6d6e063e.jpg', 'veg', 'Radish Sprouts', 25.00, 40.00, 'active', 1, '2025-08-29 21:42:31', NULL, NULL),
(21, 'Mustard Sprouts', 'grams', 100, '1756484039_76c50a03b3d3fd77d3d1.jpg', 'veg', 'Mustard Sprouts', 20.00, 30.00, 'active', 1, '2025-08-29 21:43:59', NULL, NULL),
(22, 'Lentil Sprouts', 'grams', 100, '1756484170_67d7a6922c7c43bae6b5.jpg', 'veg', 'Lentil Sprouts', 12.00, 16.00, 'active', 1, '2025-08-29 21:46:10', NULL, NULL),
(23, 'Groundnut Sprouts (Peanut)', 'grams', 100, '1756484327_4e73eb5501530bf98b2d.jpg', 'veg', 'Groundnut Sprouts (Peanut)', 10.00, 15.00, 'active', 1, '2025-08-29 21:48:47', NULL, NULL),
(24, 'Sesame Sprouts (Nuvvulu)', 'grams', 100, '1756484452_59934d056a64dd0e9035.jpg', 'veg', 'Sesame Sprouts (Nuvvulu)', 20.00, 30.00, 'active', 1, '2025-08-29 21:50:52', NULL, NULL),
(25, 'Rajma Sprouts (Kidney Beans)', 'grams', 100, '1756484570_2c1cfc3c498b2a65d95e.jpg', 'veg', 'Rajma Sprouts (Kidney Beans)', 15.00, 25.00, 'active', 1, '2025-08-29 21:52:50', NULL, NULL),
(26, 'Black - Eyed Pea Sprouts', 'grams', 100, '1756484677_caa98630fc52a2989dc9.jpg', 'veg', 'Black - Eyed Pea Sprouts', 15.00, 22.00, 'active', 1, '2025-08-29 21:54:37', NULL, NULL),
(27, 'Pumpkin Seed Sprouts', 'grams', 100, '1756484790_3127b8664ac02d1059aa.jpg', 'veg', 'Pumpkin Seed Sprouts', 30.00, 50.00, 'active', 1, '2025-08-29 21:56:30', NULL, NULL),
(28, 'Chickpea Black (Kala Chana) Sprouts', 'grams', 100, '1756485430_b38244faefdab946e0da.jpg', 'veg', 'Chickpea Black (Kala Chana) Sprouts', 12.00, 18.00, 'active', 1, '2025-08-29 22:07:10', NULL, NULL),
(29, 'Green Pea Sprouts', 'grams', 100, '1756485591_d9aacded9f9daa411004.jpg', 'veg', 'Green Pea Sprouts', 12.00, 18.00, 'active', 1, '2025-08-29 22:09:51', NULL, NULL),
(30, 'Corn Sprouts (Mokka Jonna)', 'grams', 100, '1756485717_267f7b398aa1caf04ede.jpg', 'veg', 'Corn Sprouts (Mokka Jonna)', 15.00, 25.00, 'active', 1, '2025-08-29 22:11:57', NULL, NULL),
(31, 'Chia Seeds', 'grams', 10, '1756714021_92661fff3376aeb8400a.jpg', 'veg', 'Chia Seeds\r\nOmega-3(ALA)--1.8g', 2.00, 3.00, 'active', 1, '2025-09-01 13:37:01', NULL, NULL),
(34, 'Flax Seeds', 'grams', 10, '1756714729_34f6aeb212e6ca09cbce.jpg', 'veg', 'Flax Seeds  \r\n Omeag - 3(ALA) ---2.3g', 6.00, 8.00, 'active', 1, '2025-09-01 13:48:49', NULL, NULL),
(35, 'Pumpkin Seeds', 'grams', 10, '1756715001_2ecb693b5a11fec04b8f.jpg', 'veg', 'Pumpkin Seeds\r\n   ', 4.00, 8.00, 'active', 1, '2025-09-01 13:53:21', NULL, NULL),
(36, 'Sunflower Seeds', 'grams', 10, '1756715253_86f27db8c84b4db6a760.jpg', 'veg', 'Sunflower seeds', 5.00, 8.00, 'active', 1, '2025-09-01 13:57:33', NULL, NULL),
(37, 'sesame Seeds ', 'grams', 10, '1774523211_e50db10570c94cd12b2e.png', 'veg', 'Sesame Seeds', 2.00, 6.00, 'active', 2, '2026-03-26 16:36:51', NULL, NULL),
(38, 'boiled egg test', 'pieces', 1, '1774169184_0cf3372e82afca4ea476.png', 'non-veg', 'tets', 7.00, 12.00, 'deleted', 2, '2026-03-22 14:16:24', 2, '2026-03-25 15:29:39');

--
-- Triggers `products`
--
DROP TRIGGER IF EXISTS `t_products_archive`;
DELIMITER $$
CREATE TRIGGER `t_products_archive` BEFORE DELETE ON `products` FOR EACH ROW INSERT INTO
  products_archive (
    select
      *,
      now()
    from
      products
    where
      products.product_id = old.product_id
  )
$$
DELIMITER ;
DROP TRIGGER IF EXISTS `t_products_audit`;
DELIMITER $$
CREATE TRIGGER `t_products_audit` BEFORE UPDATE ON `products` FOR EACH ROW INSERT INTO
  products_audit (
    select
      *
    from
      products
    where
      products.product_id = old.product_id
  )
$$
DELIMITER ;

-- --------------------------------------------------------

--
-- Table structure for table `products_archive`
--

DROP TABLE IF EXISTS `products_archive`;
CREATE TABLE IF NOT EXISTS `products_archive` (
  `product_id` int NOT NULL,
  `product_name` varchar(200) NOT NULL,
  `product_unit` varchar(50) NOT NULL,
  `quantity` int NOT NULL,
  `image` varchar(255) DEFAULT NULL,
  `product_category` enum('veg','non-veg') DEFAULT NULL,
  `description` text,
  `cost_price` decimal(10,2) DEFAULT NULL,
  `selling_price` decimal(10,2) DEFAULT NULL,
  `status` varchar(50) NOT NULL DEFAULT 'active',
  `created_by` int NOT NULL,
  `created_on` datetime NOT NULL,
  `updated_by` int DEFAULT NULL,
  `updated_on` datetime DEFAULT NULL,
  `deleted_on` datetime DEFAULT NULL
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;

-- --------------------------------------------------------

--
-- Table structure for table `products_audit`
--

DROP TABLE IF EXISTS `products_audit`;
CREATE TABLE IF NOT EXISTS `products_audit` (
  `product_id` int NOT NULL,
  `product_name` varchar(200) NOT NULL,
  `product_unit` varchar(50) NOT NULL,
  `quantity` int NOT NULL,
  `image` varchar(255) DEFAULT NULL,
  `product_category` enum('veg','non-veg') DEFAULT NULL,
  `description` text,
  `cost_price` decimal(10,2) DEFAULT NULL,
  `selling_price` decimal(10,2) DEFAULT NULL,
  `status` varchar(50) NOT NULL DEFAULT 'active',
  `created_by` int NOT NULL,
  `created_on` datetime NOT NULL,
  `updated_by` int DEFAULT NULL,
  `updated_on` datetime DEFAULT NULL
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;

--
-- Dumping data for table `products_audit`
--

INSERT INTO `products_audit` (`product_id`, `product_name`, `product_unit`, `quantity`, `image`, `product_category`, `description`, `cost_price`, `selling_price`, `status`, `created_by`, `created_on`, `updated_by`, `updated_on`) VALUES
(2, 'Dates', 'grams', 10, '1756463241_937482440547973a7a0e.png', 'veg', 'gj\r\n', 4.00, 5.60, 'active', 1, '2025-08-29 15:57:21', NULL, NULL),
(2, 'Dates', 'grams', 10, '1756463241_937482440547973a7a0e.png', 'veg', 'gj\r\n', 4.00, 5.60, 'inactive', 1, '2025-08-29 15:57:21', 2, '2026-03-25 14:47:12'),
(2, 'Dates', 'grams', 10, '1756463241_937482440547973a7a0e.png', 'veg', 'gj\r\n', 4.00, 5.60, 'active', 1, '2025-08-29 15:57:21', 2, '2026-03-25 14:47:37'),
(2, 'Dates', 'grams', 10, '1756463241_937482440547973a7a0e.png', 'veg', 'gj\r\n', 4.00, 5.60, 'inactive', 1, '2025-08-29 15:57:21', 2, '2026-03-25 14:48:27'),
(38, 'boiled egg test', 'pieces', 1, '1774169184_0cf3372e82afca4ea476.png', 'non-veg', 'tets', 7.00, 12.00, 'active', 2, '2026-03-22 14:16:24', NULL, NULL),
(38, 'boiled egg test', 'pieces', 1, '1774169184_0cf3372e82afca4ea476.png', 'non-veg', 'tets', 7.00, 12.00, 'inactive', 2, '2026-03-22 14:16:24', 2, '2026-03-25 15:29:22'),
(38, 'boiled egg test', 'pieces', 1, '1774169184_0cf3372e82afca4ea476.png', 'non-veg', 'tets', 7.00, 12.00, 'active', 2, '2026-03-22 14:16:24', 2, '2026-03-25 15:29:30'),
(37, 'sesame Seeds ', 'grams', 10, '1756715545_328ecf5ac6bc01151273.jpg', 'veg', 'Sesame Seeds', 2.00, 5.00, 'active', 1, '2025-09-01 14:02:25', NULL, NULL),
(37, 'sesame Seeds ', 'pieces', 10, '1774522707_f076a020f5ad1713a2b6.png', 'veg', 'Sesame Seeds', 2.00, 5.00, 'active', 2, '2026-03-26 16:28:27', NULL, NULL),
(37, 'sesame Seeds ', 'grams', 100, '1774523169_80ce3ba18bdf88cee9f5.png', 'veg', 'Sesame Seeds', 2.00, 5.00, 'active', 2, '2026-03-26 16:36:09', NULL, NULL);

-- --------------------------------------------------------

--
-- Table structure for table `roles`
--

DROP TABLE IF EXISTS `roles`;
CREATE TABLE IF NOT EXISTS `roles` (
  `role_id` int UNSIGNED NOT NULL AUTO_INCREMENT,
  `role_name` varchar(100) CHARACTER SET utf8mb4 COLLATE utf8mb4_general_ci NOT NULL,
  `created_by` varchar(255) CHARACTER SET utf8mb4 COLLATE utf8mb4_general_ci DEFAULT 'admin',
  `created_on` timestamp NULL DEFAULT CURRENT_TIMESTAMP,
  `updated_by` varchar(255) CHARACTER SET utf8mb4 COLLATE utf8mb4_general_ci DEFAULT 'admin',
  `updated_on` timestamp NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
  PRIMARY KEY (`role_id`),
  UNIQUE KEY `roles_role_name_unique` (`role_name`)
) ENGINE=MyISAM AUTO_INCREMENT=6 DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_general_ci;

--
-- Dumping data for table `roles`
--

INSERT INTO `roles` (`role_id`, `role_name`, `created_by`, `created_on`, `updated_by`, `updated_on`) VALUES
(1, 'super admin', 'admin', '2025-07-09 05:22:06', 'admin', '2025-08-28 11:32:28'),
(2, 'admin', 'admin', '2025-07-09 07:35:32', 'admin', '2025-08-28 11:32:33');

-- --------------------------------------------------------

--
-- Table structure for table `subscriptions`
--

DROP TABLE IF EXISTS `subscriptions`;
CREATE TABLE IF NOT EXISTS `subscriptions` (
  `subscription_id` bigint NOT NULL AUTO_INCREMENT,
  `subscription_no` varchar(50) DEFAULT NULL,
  `user_id` bigint NOT NULL,
  `plan_id` bigint NOT NULL,
  `order_id` bigint NOT NULL,
  `start_date` date NOT NULL,
  `end_date` date NOT NULL,
  `total_days` int NOT NULL,
  `completed_days` int DEFAULT '0',
  `remaining_days` int NOT NULL,
  `status` enum('ACTIVE','PAUSED','COMPLETED','CANCELLED','EXPIRED') DEFAULT 'ACTIVE',
  `created_at` datetime DEFAULT CURRENT_TIMESTAMP,
  `created_on` bigint DEFAULT NULL,
  `updated_at` datetime DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
  `updated_on` bigint DEFAULT NULL,
  PRIMARY KEY (`subscription_id`),
  UNIQUE KEY `subscription_no` (`subscription_no`),
  KEY `idx_sub_user` (`user_id`),
  KEY `idx_sub_plan` (`plan_id`),
  KEY `idx_sub_order` (`order_id`),
  KEY `idx_sub_status` (`status`),
  KEY `idx_sub_end_date` (`end_date`),
  KEY `idx_sub_number` (`subscription_no`)
) ENGINE=InnoDB AUTO_INCREMENT=19 DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;

--
-- Dumping data for table `subscriptions`
--

INSERT INTO `subscriptions` (`subscription_id`, `subscription_no`, `user_id`, `plan_id`, `order_id`, `start_date`, `end_date`, `total_days`, `completed_days`, `remaining_days`, `status`, `created_at`, `created_on`, `updated_at`, `updated_on`) VALUES
(10, NULL, 3, 1, 10, '2026-07-07', '2026-07-09', 0, 0, 0, 'ACTIVE', '2026-07-07 11:36:02', 3, '2026-07-07 11:36:02', NULL),
(11, NULL, 3, 1, 11, '2026-07-07', '2026-07-09', 0, 0, 0, 'ACTIVE', '2026-07-07 11:49:35', 3, '2026-07-07 11:49:35', NULL),
(12, NULL, 3, 1, 12, '2026-07-07', '2026-07-09', 0, 0, 0, 'ACTIVE', '2026-07-07 12:26:52', 3, '2026-07-07 12:26:52', NULL),
(13, NULL, 3, 1, 13, '2026-07-07', '2026-07-09', 0, 0, 0, 'ACTIVE', '2026-07-07 12:30:21', 3, '2026-07-07 12:30:21', NULL),
(14, NULL, 3, 1, 14, '2026-07-07', '2026-07-09', 0, 0, 0, 'ACTIVE', '2026-07-07 12:33:46', 3, '2026-07-07 12:33:46', NULL),
(15, NULL, 3, 1, 15, '2026-07-07', '2026-07-09', 0, 0, 0, 'ACTIVE', '2026-07-07 12:35:48', 3, '2026-07-07 12:35:48', NULL),
(16, NULL, 3, 1, 16, '2026-07-07', '2026-07-10', 0, 0, 0, 'ACTIVE', '2026-07-07 13:18:30', 3, '2026-07-07 13:18:51', 3),
(17, NULL, 3, 1, 17, '2026-07-07', '2026-07-09', 0, 0, 0, 'ACTIVE', '2026-07-07 13:21:27', 3, '2026-07-07 13:21:27', NULL),
(18, NULL, 3, 1, 18, '2026-07-07', '2026-07-09', 0, 0, 0, 'ACTIVE', '2026-07-07 15:13:28', 3, '2026-07-07 15:13:28', NULL);

--
-- Triggers `subscriptions`
--
DROP TRIGGER IF EXISTS `trg_subscription_delete`;
DELIMITER $$
CREATE TRIGGER `trg_subscription_delete` BEFORE DELETE ON `subscriptions` FOR EACH ROW BEGIN

INSERT INTO subscriptions_archive
SELECT *,
CURRENT_TIMESTAMP
FROM subscriptions
WHERE subscription_id=OLD.subscription_id;

END
$$
DELIMITER ;
DROP TRIGGER IF EXISTS `trg_subscription_insert`;
DELIMITER $$
CREATE TRIGGER `trg_subscription_insert` AFTER INSERT ON `subscriptions` FOR EACH ROW BEGIN
 INSERT INTO subscriptions_audit
(subscription_id,action_type,new_status,completed_days,remaining_days,action_by)
VALUES
(NEW.subscription_id,'INSERT',NEW.status,NEW.completed_days,NEW.remaining_days,NEW.created_on);
END
$$
DELIMITER ;
DROP TRIGGER IF EXISTS `trg_subscription_update`;
DELIMITER $$
CREATE TRIGGER `trg_subscription_update` AFTER UPDATE ON `subscriptions` FOR EACH ROW BEGIN
 INSERT INTO subscriptions_audit
(subscription_id,action_type,old_status,new_status,completed_days,remaining_days,action_by)
VALUES
(NEW.subscription_id,'UPDATE',OLD.status,NEW.status,NEW.completed_days,NEW.remaining_days,NEW.updated_on);
END
$$
DELIMITER ;

-- --------------------------------------------------------

--
-- Table structure for table `subscriptions_archive`
--

DROP TABLE IF EXISTS `subscriptions_archive`;
CREATE TABLE IF NOT EXISTS `subscriptions_archive` (
  `subscription_id` bigint NOT NULL AUTO_INCREMENT,
  `subscription_no` varchar(50) DEFAULT NULL,
  `user_id` bigint NOT NULL,
  `plan_id` bigint NOT NULL,
  `order_id` bigint NOT NULL,
  `start_date` date NOT NULL,
  `end_date` date NOT NULL,
  `total_days` int NOT NULL,
  `completed_days` int DEFAULT '0',
  `remaining_days` int NOT NULL,
  `status` enum('ACTIVE','PAUSED','COMPLETED','CANCELLED','EXPIRED') DEFAULT 'ACTIVE',
  `created_at` datetime DEFAULT CURRENT_TIMESTAMP,
  `created_on` bigint DEFAULT NULL,
  `updated_at` datetime DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
  `updated_on` bigint DEFAULT NULL,
  `archived_at` datetime DEFAULT CURRENT_TIMESTAMP,
  PRIMARY KEY (`subscription_id`),
  UNIQUE KEY `subscription_no` (`subscription_no`),
  KEY `idx_sub_user` (`user_id`),
  KEY `idx_sub_plan` (`plan_id`),
  KEY `idx_sub_order` (`order_id`),
  KEY `idx_sub_status` (`status`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;

-- --------------------------------------------------------

--
-- Table structure for table `subscriptions_audit`
--

DROP TABLE IF EXISTS `subscriptions_audit`;
CREATE TABLE IF NOT EXISTS `subscriptions_audit` (
  `audit_id` bigint NOT NULL AUTO_INCREMENT,
  `subscription_id` bigint DEFAULT NULL,
  `action_type` varchar(20) DEFAULT NULL,
  `old_status` varchar(30) DEFAULT NULL,
  `new_status` varchar(30) DEFAULT NULL,
  `completed_days` int DEFAULT NULL,
  `remaining_days` int DEFAULT NULL,
  `action_by` bigint DEFAULT NULL,
  `action_date` datetime DEFAULT CURRENT_TIMESTAMP,
  PRIMARY KEY (`audit_id`)
) ENGINE=InnoDB AUTO_INCREMENT=20 DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;

--
-- Dumping data for table `subscriptions_audit`
--

INSERT INTO `subscriptions_audit` (`audit_id`, `subscription_id`, `action_type`, `old_status`, `new_status`, `completed_days`, `remaining_days`, `action_by`, `action_date`) VALUES
(10, 10, 'INSERT', NULL, 'ACTIVE', 0, 0, 3, '2026-07-07 11:36:02'),
(11, 11, 'INSERT', NULL, 'ACTIVE', 0, 0, 3, '2026-07-07 11:49:35'),
(12, 12, 'INSERT', NULL, 'ACTIVE', 0, 0, 3, '2026-07-07 12:26:52'),
(13, 13, 'INSERT', NULL, 'ACTIVE', 0, 0, 3, '2026-07-07 12:30:21'),
(14, 14, 'INSERT', NULL, 'ACTIVE', 0, 0, 3, '2026-07-07 12:33:46'),
(15, 15, 'INSERT', NULL, 'ACTIVE', 0, 0, 3, '2026-07-07 12:35:48'),
(16, 16, 'INSERT', NULL, 'ACTIVE', 0, 0, 3, '2026-07-07 13:18:30'),
(17, 16, 'UPDATE', 'ACTIVE', 'ACTIVE', 0, 0, 3, '2026-07-07 13:18:51'),
(18, 17, 'INSERT', NULL, 'ACTIVE', 0, 0, 3, '2026-07-07 13:21:27'),
(19, 18, 'INSERT', NULL, 'ACTIVE', 0, 0, 3, '2026-07-07 15:13:28');

-- --------------------------------------------------------

--
-- Table structure for table `subscription_activity`
--

DROP TABLE IF EXISTS `subscription_activity`;
CREATE TABLE IF NOT EXISTS `subscription_activity` (
  `activity_id` bigint NOT NULL AUTO_INCREMENT,
  `subscription_product_mapping_id` bigint NOT NULL,
  `activity_type` enum('CONSUMED','SKIPPED','MISSED','EXTENDED') NOT NULL,
  `remarks` text,
  `created_at` timestamp NULL DEFAULT CURRENT_TIMESTAMP,
  `created_on` bigint DEFAULT NULL,
  PRIMARY KEY (`activity_id`),
  KEY `idx_activity_mapping` (`subscription_product_mapping_id`)
) ENGINE=MyISAM DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;

-- --------------------------------------------------------

--
-- Table structure for table `subscription_product_history`
--

DROP TABLE IF EXISTS `subscription_product_history`;
CREATE TABLE IF NOT EXISTS `subscription_product_history` (
  `history_id` int NOT NULL AUTO_INCREMENT,
  `subscription_product_mapping_id` int NOT NULL,
  `old_status` varchar(20) DEFAULT NULL,
  `new_status` varchar(20) DEFAULT NULL,
  `remarks` varchar(255) DEFAULT NULL,
  `changed_by` int NOT NULL,
  `changed_on` datetime DEFAULT CURRENT_TIMESTAMP,
  PRIMARY KEY (`history_id`),
  KEY `idx_spm_history` (`subscription_product_mapping_id`)
) ENGINE=InnoDB AUTO_INCREMENT=3 DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;

--
-- Dumping data for table `subscription_product_history`
--

INSERT INTO `subscription_product_history` (`history_id`, `subscription_product_mapping_id`, `old_status`, `new_status`, `remarks`, `changed_by`, `changed_on`) VALUES
(1, 16, 'PENDING', 'CONSUMED', 'Meal consumed by user', 3, '2026-07-07 13:17:29'),
(2, 19, 'PENDING', 'SKIPPED', 'Meal skipped by user', 3, '2026-07-07 13:18:51');

-- --------------------------------------------------------

--
-- Table structure for table `subscription_product_mapping`
--

DROP TABLE IF EXISTS `subscription_product_mapping`;
CREATE TABLE IF NOT EXISTS `subscription_product_mapping` (
  `mapping_id` bigint NOT NULL AUTO_INCREMENT,
  `subscription_id` bigint NOT NULL,
  `cart_mapping_id` bigint DEFAULT NULL,
  `product_id` bigint NOT NULL,
  `plan_id` bigint NOT NULL,
  `delivery_date` date NOT NULL,
  `period` enum('PRE_WORKOUT','POST_WORKOUT') NOT NULL,
  `quantity` int NOT NULL DEFAULT '1',
  `unit_price` decimal(10,2) NOT NULL,
  `total_amount` decimal(10,2) NOT NULL,
  `status` enum('PENDING','DELIVERED','CONSUMED','SKIPPED','MISSED') DEFAULT 'PENDING',
  `created_at` datetime DEFAULT CURRENT_TIMESTAMP,
  `created_on` bigint DEFAULT NULL,
  `updated_at` datetime DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
  `updated_on` bigint DEFAULT NULL,
  PRIMARY KEY (`mapping_id`),
  KEY `idx_spm_subscription` (`subscription_id`),
  KEY `idx_spm_product` (`product_id`),
  KEY `idx_spm_date` (`delivery_date`),
  KEY `idx_spm_status` (`status`),
  KEY `idx_sub_delivery_date` (`delivery_date`),
  KEY `idx_subscription_period` (`period`),
  KEY `idx_subscription_cart_mapping` (`cart_mapping_id`)
) ENGINE=InnoDB AUTO_INCREMENT=31 DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;

--
-- Dumping data for table `subscription_product_mapping`
--

INSERT INTO `subscription_product_mapping` (`mapping_id`, `subscription_id`, `cart_mapping_id`, `product_id`, `plan_id`, `delivery_date`, `period`, `quantity`, `unit_price`, `total_amount`, `status`, `created_at`, `created_on`, `updated_at`, `updated_on`) VALUES
(1, 10, NULL, 30, 1, '2026-07-07', 'PRE_WORKOUT', 100, 0.00, 0.00, 'PENDING', '2026-07-07 11:36:02', 3, '2026-07-07 11:36:02', NULL),
(2, 10, NULL, 37, 1, '2026-07-08', 'PRE_WORKOUT', 10, 0.00, 0.00, 'PENDING', '2026-07-07 11:36:02', 3, '2026-07-07 11:36:02', NULL),
(3, 10, NULL, 34, 1, '2026-07-09', 'PRE_WORKOUT', 10, 0.00, 0.00, 'PENDING', '2026-07-07 11:36:02', 3, '2026-07-07 11:36:02', NULL),
(4, 11, NULL, 37, 1, '2026-07-07', 'PRE_WORKOUT', 10, 0.00, 0.00, 'PENDING', '2026-07-07 11:49:35', 3, '2026-07-07 11:49:35', NULL),
(5, 11, NULL, 36, 1, '2026-07-08', 'PRE_WORKOUT', 10, 0.00, 0.00, 'PENDING', '2026-07-07 11:49:35', 3, '2026-07-07 11:49:35', NULL),
(6, 11, NULL, 31, 1, '2026-07-09', 'PRE_WORKOUT', 10, 0.00, 0.00, 'PENDING', '2026-07-07 11:49:35', 3, '2026-07-07 11:49:35', NULL),
(7, 12, 70, 37, 1, '2026-07-07', 'PRE_WORKOUT', 10, 6.00, 60.00, 'PENDING', '2026-07-07 12:26:52', 3, '2026-07-07 12:26:52', NULL),
(8, 12, 71, 36, 1, '2026-07-08', 'PRE_WORKOUT', 10, 8.00, 80.00, 'PENDING', '2026-07-07 12:26:52', 3, '2026-07-07 12:26:52', NULL),
(9, 12, 72, 35, 1, '2026-07-09', 'PRE_WORKOUT', 10, 8.00, 80.00, 'PENDING', '2026-07-07 12:26:52', 3, '2026-07-07 12:26:52', NULL),
(10, 13, 73, 37, 1, '2026-07-07', 'PRE_WORKOUT', 10, 6.00, 60.00, 'PENDING', '2026-07-07 12:30:21', 3, '2026-07-07 12:30:21', NULL),
(11, 13, 74, 29, 1, '2026-07-08', 'PRE_WORKOUT', 100, 18.00, 1800.00, 'PENDING', '2026-07-07 12:30:21', 3, '2026-07-07 12:30:21', NULL),
(12, 13, 75, 29, 1, '2026-07-09', 'PRE_WORKOUT', 100, 18.00, 1800.00, 'PENDING', '2026-07-07 12:30:21', 3, '2026-07-07 12:30:21', NULL),
(13, 14, 76, 37, 1, '2026-07-07', 'PRE_WORKOUT', 10, 6.00, 60.00, 'CONSUMED', '2026-07-07 12:33:46', 3, '2026-07-07 13:14:53', 3),
(14, 14, 77, 36, 1, '2026-07-08', 'PRE_WORKOUT', 10, 8.00, 80.00, 'PENDING', '2026-07-07 12:33:46', 3, '2026-07-07 12:33:46', NULL),
(15, 14, 78, 31, 1, '2026-07-09', 'PRE_WORKOUT', 10, 3.00, 30.00, 'PENDING', '2026-07-07 12:33:46', 3, '2026-07-07 12:33:46', NULL),
(16, 15, 79, 37, 1, '2026-07-07', 'PRE_WORKOUT', 10, 6.00, 60.00, 'CONSUMED', '2026-07-07 12:35:48', 3, '2026-07-07 13:17:29', 3),
(17, 15, 80, 36, 1, '2026-07-08', 'PRE_WORKOUT', 10, 8.00, 80.00, 'PENDING', '2026-07-07 12:35:48', 3, '2026-07-07 12:35:48', NULL),
(18, 15, 81, 34, 1, '2026-07-09', 'PRE_WORKOUT', 10, 8.00, 80.00, 'PENDING', '2026-07-07 12:35:48', 3, '2026-07-07 12:35:48', NULL),
(19, 16, 82, 37, 1, '2026-07-07', 'PRE_WORKOUT', 10, 6.00, 60.00, 'SKIPPED', '2026-07-07 13:18:30', 3, '2026-07-07 13:18:51', 3),
(20, 16, 83, 36, 1, '2026-07-08', 'PRE_WORKOUT', 10, 8.00, 80.00, 'PENDING', '2026-07-07 13:18:30', 3, '2026-07-07 13:18:30', NULL),
(21, 16, 84, 35, 1, '2026-07-09', 'PRE_WORKOUT', 10, 8.00, 80.00, 'PENDING', '2026-07-07 13:18:30', 3, '2026-07-07 13:18:30', NULL),
(22, 16, 82, 37, 1, '2026-07-10', 'PRE_WORKOUT', 10, 6.00, 60.00, 'PENDING', '2026-07-07 13:18:51', 3, '2026-07-07 13:18:51', NULL),
(23, 17, 85, 37, 1, '2026-07-07', 'POST_WORKOUT', 10, 6.00, 60.00, 'PENDING', '2026-07-07 13:21:27', 3, '2026-07-07 13:21:27', NULL),
(24, 17, 86, 36, 1, '2026-07-08', 'PRE_WORKOUT', 10, 8.00, 80.00, 'PENDING', '2026-07-07 13:21:27', 3, '2026-07-07 13:21:27', NULL),
(25, 17, 87, 37, 1, '2026-07-08', 'POST_WORKOUT', 10, 6.00, 60.00, 'PENDING', '2026-07-07 13:21:27', 3, '2026-07-07 13:21:27', NULL),
(26, 17, 88, 35, 1, '2026-07-09', 'POST_WORKOUT', 10, 8.00, 80.00, 'PENDING', '2026-07-07 13:21:27', 3, '2026-07-07 13:21:27', NULL),
(27, 18, 89, 36, 1, '2026-07-07', 'PRE_WORKOUT', 10, 8.00, 80.00, 'PENDING', '2026-07-07 15:13:28', 3, '2026-07-07 15:13:28', NULL),
(28, 18, 90, 36, 1, '2026-07-08', 'PRE_WORKOUT', 10, 8.00, 80.00, 'PENDING', '2026-07-07 15:13:28', 3, '2026-07-07 15:13:28', NULL),
(29, 18, 92, 37, 1, '2026-07-08', 'PRE_WORKOUT', 10, 6.00, 60.00, 'PENDING', '2026-07-07 15:13:28', 3, '2026-07-07 15:13:28', NULL),
(30, 18, 91, 35, 1, '2026-07-09', 'PRE_WORKOUT', 20, 8.00, 160.00, 'PENDING', '2026-07-07 15:13:28', 3, '2026-07-07 15:13:28', NULL);

--
-- Triggers `subscription_product_mapping`
--
DROP TRIGGER IF EXISTS `trg_subscription_product_delete`;
DELIMITER $$
CREATE TRIGGER `trg_subscription_product_delete` BEFORE DELETE ON `subscription_product_mapping` FOR EACH ROW BEGIN

INSERT INTO subscription_product_mapping_archive
SELECT *,
CURRENT_TIMESTAMP
FROM subscription_product_mapping
WHERE mapping_id=OLD.mapping_id;

END
$$
DELIMITER ;
DROP TRIGGER IF EXISTS `trg_subscription_product_insert`;
DELIMITER $$
CREATE TRIGGER `trg_subscription_product_insert` AFTER INSERT ON `subscription_product_mapping` FOR EACH ROW BEGIN
 INSERT INTO subscription_product_mapping_audit
(mapping_id,subscription_id,product_id,action_type,new_status,action_by)
VALUES
(NEW.mapping_id,NEW.subscription_id,NEW.product_id,'INSERT',NEW.status,NEW.created_on);
END
$$
DELIMITER ;

-- --------------------------------------------------------

--
-- Table structure for table `subscription_product_mapping_archive`
--

DROP TABLE IF EXISTS `subscription_product_mapping_archive`;
CREATE TABLE IF NOT EXISTS `subscription_product_mapping_archive` (
  `mapping_id` bigint NOT NULL AUTO_INCREMENT,
  `subscription_id` bigint NOT NULL,
  `product_id` bigint NOT NULL,
  `delivery_date` date NOT NULL,
  `period` enum('PRE_WORKOUT','POST_WORKOUT') NOT NULL,
  `quantity` int DEFAULT '1',
  `unit_price` decimal(10,2) NOT NULL,
  `total_amount` decimal(10,2) NOT NULL,
  `status` enum('PENDING','DELIVERED','CONSUMED','SKIPPED','MISSED') DEFAULT 'PENDING',
  `created_at` datetime DEFAULT CURRENT_TIMESTAMP,
  `created_on` bigint DEFAULT NULL,
  `updated_at` datetime DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
  `updated_on` bigint DEFAULT NULL,
  `archived_at` datetime DEFAULT CURRENT_TIMESTAMP,
  PRIMARY KEY (`mapping_id`),
  KEY `idx_spm_subscription` (`subscription_id`),
  KEY `idx_spm_product` (`product_id`),
  KEY `idx_spm_date` (`delivery_date`),
  KEY `idx_spm_status` (`status`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;

-- --------------------------------------------------------

--
-- Table structure for table `subscription_product_mapping_audit`
--

DROP TABLE IF EXISTS `subscription_product_mapping_audit`;
CREATE TABLE IF NOT EXISTS `subscription_product_mapping_audit` (
  `audit_id` bigint NOT NULL AUTO_INCREMENT,
  `mapping_id` bigint DEFAULT NULL,
  `subscription_id` bigint DEFAULT NULL,
  `product_id` bigint DEFAULT NULL,
  `action_type` varchar(20) DEFAULT NULL,
  `old_status` varchar(30) DEFAULT NULL,
  `new_status` varchar(30) DEFAULT NULL,
  `action_by` bigint DEFAULT NULL,
  `action_date` datetime DEFAULT CURRENT_TIMESTAMP,
  PRIMARY KEY (`audit_id`)
) ENGINE=MyISAM AUTO_INCREMENT=52 DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;

--
-- Dumping data for table `subscription_product_mapping_audit`
--

INSERT INTO `subscription_product_mapping_audit` (`audit_id`, `mapping_id`, `subscription_id`, `product_id`, `action_type`, `old_status`, `new_status`, `action_by`, `action_date`) VALUES
(1, 1, 10, 30, 'INSERT', NULL, 'PENDING', 3, '2026-07-07 11:36:02'),
(2, 2, 10, 37, 'INSERT', NULL, 'PENDING', 3, '2026-07-07 11:36:02'),
(3, 3, 10, 34, 'INSERT', NULL, 'PENDING', 3, '2026-07-07 11:36:02'),
(4, 4, 11, 37, 'INSERT', NULL, 'PENDING', 3, '2026-07-07 11:49:35'),
(5, 5, 11, 36, 'INSERT', NULL, 'PENDING', 3, '2026-07-07 11:49:35'),
(6, 6, 11, 31, 'INSERT', NULL, 'PENDING', 3, '2026-07-07 11:49:35'),
(7, 4, 11, 37, 'UPDATE', 'PENDING', 'CONSUMED', 3, '2026-07-07 11:49:50'),
(8, 4, 11, 37, 'UPDATE', 'PENDING', 'SKIPPED', 3, '2026-07-07 11:50:01'),
(9, 7, 12, 37, 'INSERT', NULL, 'PENDING', 3, '2026-07-07 12:26:52'),
(10, 8, 12, 36, 'INSERT', NULL, 'PENDING', 3, '2026-07-07 12:26:52'),
(11, 9, 12, 35, 'INSERT', NULL, 'PENDING', 3, '2026-07-07 12:26:52'),
(12, 10, 13, 37, 'INSERT', NULL, 'PENDING', 3, '2026-07-07 12:30:21'),
(13, 11, 13, 29, 'INSERT', NULL, 'PENDING', 3, '2026-07-07 12:30:21'),
(14, 12, 13, 29, 'INSERT', NULL, 'PENDING', 3, '2026-07-07 12:30:21'),
(15, 13, 14, 37, 'INSERT', NULL, 'PENDING', 3, '2026-07-07 12:33:46'),
(16, 14, 14, 36, 'INSERT', NULL, 'PENDING', 3, '2026-07-07 12:33:46'),
(17, 15, 14, 31, 'INSERT', NULL, 'PENDING', 3, '2026-07-07 12:33:46'),
(18, 16, 15, 37, 'INSERT', NULL, 'PENDING', 3, '2026-07-07 12:35:48'),
(19, 17, 15, 36, 'INSERT', NULL, 'PENDING', 3, '2026-07-07 12:35:48'),
(20, 18, 15, 34, 'INSERT', NULL, 'PENDING', 3, '2026-07-07 12:35:48'),
(21, 1, 10, 30, 'UPDATE', 'PENDING', 'CONSUMED', 3, '2026-07-07 12:46:02'),
(22, 1, 10, 30, 'UPDATE', 'PENDING', 'SKIPPED', 3, '2026-07-07 12:46:40'),
(23, 16, 15, 37, 'UPDATE', 'PENDING', 'CONSUMED', 3, '2026-07-07 12:47:16'),
(24, 13, 14, 37, 'UPDATE', 'PENDING', 'CONSUMED', 3, '2026-07-07 12:47:20'),
(25, 1, 10, 30, 'UPDATE', 'PENDING', 'CONSUMED', 3, '2026-07-07 12:51:30'),
(26, 4, 11, 37, 'UPDATE', 'PENDING', 'CONSUMED', 3, '2026-07-07 12:52:02'),
(27, 4, 11, 37, 'UPDATE', 'PENDING', 'SKIPPED', 3, '2026-07-07 12:53:30'),
(28, 7, 12, 37, 'UPDATE', 'PENDING', 'SKIPPED', 3, '2026-07-07 12:53:34'),
(29, 10, 13, 37, 'UPDATE', 'PENDING', 'SKIPPED', 3, '2026-07-07 12:53:39'),
(30, 16, 15, 37, 'UPDATE', 'PENDING', 'CONSUMED', 3, '2026-07-07 13:03:11'),
(31, 1, 10, 30, 'UPDATE', 'PENDING', 'CONSUMED', 3, '2026-07-07 13:03:18'),
(32, 16, 15, 37, 'UPDATE', 'PENDING', 'SKIPPED', 3, '2026-07-07 13:03:22'),
(33, 10, 13, 37, 'UPDATE', 'PENDING', 'CONSUMED', 3, '2026-07-07 13:03:35'),
(34, 13, 14, 37, 'UPDATE', 'PENDING', 'CONSUMED', 3, '2026-07-07 13:03:38'),
(35, 7, 12, 37, 'UPDATE', 'PENDING', 'SKIPPED', 3, '2026-07-07 13:04:04'),
(36, 7, 12, 37, 'UPDATE', 'PENDING', 'CONSUMED', 3, '2026-07-07 13:06:36'),
(37, 16, 15, 37, 'UPDATE', 'PENDING', 'SKIPPED', 3, '2026-07-07 13:06:57'),
(38, 16, 15, 37, 'UPDATE', 'PENDING', 'CONSUMED', 3, '2026-07-07 13:07:09'),
(39, 13, 14, 37, 'UPDATE', 'PENDING', 'CONSUMED', 3, '2026-07-07 13:08:23'),
(40, 19, 16, 37, 'INSERT', NULL, 'PENDING', 3, '2026-07-07 13:18:30'),
(41, 20, 16, 36, 'INSERT', NULL, 'PENDING', 3, '2026-07-07 13:18:30'),
(42, 21, 16, 35, 'INSERT', NULL, 'PENDING', 3, '2026-07-07 13:18:30'),
(43, 22, 16, 37, 'INSERT', NULL, 'PENDING', 3, '2026-07-07 13:18:51'),
(44, 23, 17, 37, 'INSERT', NULL, 'PENDING', 3, '2026-07-07 13:21:27'),
(45, 24, 17, 36, 'INSERT', NULL, 'PENDING', 3, '2026-07-07 13:21:27'),
(46, 25, 17, 37, 'INSERT', NULL, 'PENDING', 3, '2026-07-07 13:21:27'),
(47, 26, 17, 35, 'INSERT', NULL, 'PENDING', 3, '2026-07-07 13:21:27'),
(48, 27, 18, 36, 'INSERT', NULL, 'PENDING', 3, '2026-07-07 15:13:28'),
(49, 28, 18, 36, 'INSERT', NULL, 'PENDING', 3, '2026-07-07 15:13:28'),
(50, 29, 18, 37, 'INSERT', NULL, 'PENDING', 3, '2026-07-07 15:13:28'),
(51, 30, 18, 35, 'INSERT', NULL, 'PENDING', 3, '2026-07-07 15:13:28');

-- --------------------------------------------------------

--
-- Table structure for table `users`
--

DROP TABLE IF EXISTS `users`;
CREATE TABLE IF NOT EXISTS `users` (
  `user_id` bigint NOT NULL AUTO_INCREMENT,
  `name` varchar(100) DEFAULT NULL,
  `mobile` varchar(15) NOT NULL,
  `email` varchar(100) DEFAULT NULL,
  `password` varchar(150) DEFAULT NULL,
  `status` tinyint(1) DEFAULT '1',
  `otp` varchar(6) NOT NULL,
  `otp_expires_at` datetime DEFAULT NULL,
  `created_on` datetime NOT NULL DEFAULT CURRENT_TIMESTAMP,
  `created_by` int DEFAULT NULL,
  `updated_on` datetime DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
  `updated_by` int DEFAULT NULL,
  `diet` varchar(20) DEFAULT NULL,
  PRIMARY KEY (`user_id`),
  UNIQUE KEY `mobile` (`mobile`)
) ENGINE=InnoDB AUTO_INCREMENT=8 DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;

--
-- Dumping data for table `users`
--

INSERT INTO `users` (`user_id`, `name`, `mobile`, `email`, `password`, `status`, `otp`, `otp_expires_at`, `created_on`, `created_by`, `updated_on`, `updated_by`, `diet`) VALUES
(1, NULL, '8686643403', NULL, NULL, 1, '', NULL, '2026-01-21 16:32:32', NULL, '2026-06-17 16:40:47', NULL, NULL),
(2, 'super admin', '9988776655', 'zyeatadmin@gmail.com', '$2y$12$9Dw7FPu4BW/X0rzv4wq0NuTNQ1ku9vK6DBEFAVRtBw7E/kv/MxBtO', 1, '', NULL, '2026-01-21 16:38:51', NULL, '2026-01-21 16:38:51', NULL, NULL),
(3, 'srikar', '8897515440', 'srikar@gmail.com', NULL, 1, '', NULL, '2026-06-22 11:09:23', NULL, '2026-07-06 13:33:58', NULL, 'Non-Veg'),
(4, 'praveen', '8897530271', 'praveen@gmail.com', NULL, 1, '', NULL, '2026-06-22 13:46:37', NULL, '2026-06-22 13:47:10', NULL, 'Non-Veg'),
(5, 'srikar aleti', '8897515540', 'srikar@gmail.com', NULL, 1, '', NULL, '2026-06-22 13:48:03', NULL, '2026-06-22 13:48:48', NULL, 'Veg'),
(6, 'abhilash', '9875451587', 'abhilash@gmail.com', NULL, 1, '', NULL, '2026-06-22 14:11:52', NULL, '2026-06-22 14:12:30', NULL, 'Non-Veg'),
(7, 'Ashis', '8897515555', 'ashish@gmail.com', NULL, 1, '', NULL, '2026-07-02 12:01:49', NULL, '2026-07-02 12:02:32', NULL, 'Veg');

--
-- Triggers `users`
--
DROP TRIGGER IF EXISTS `t_users_audit`;
DELIMITER $$
CREATE TRIGGER `t_users_audit` BEFORE UPDATE ON `users` FOR EACH ROW INSERT INTO
  users_audit (
    select
      *
    from
      users
    where
      users.user_id = old.user_id
  )
$$
DELIMITER ;

-- --------------------------------------------------------

--
-- Table structure for table `users_archive`
--

DROP TABLE IF EXISTS `users_archive`;
CREATE TABLE IF NOT EXISTS `users_archive` (
  `user_id` int NOT NULL,
  `name` varchar(100) DEFAULT NULL,
  `mobile` varchar(15) NOT NULL,
  `email` varchar(100) DEFAULT NULL,
  `password` varchar(150) DEFAULT NULL,
  `status` tinyint(1) DEFAULT '1',
  `otp` varchar(6) NOT NULL,
  `otp_expires_at` datetime DEFAULT NULL,
  `created_on` datetime NOT NULL,
  `created_by` int DEFAULT NULL,
  `updated_on` datetime DEFAULT NULL ON UPDATE CURRENT_TIMESTAMP,
  `updated_by` int DEFAULT NULL,
  `deleted_on` datetime DEFAULT NULL,
  `diet` varchar(20) DEFAULT NULL
) ENGINE=MyISAM DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;

--
-- Triggers `users_archive`
--
DROP TRIGGER IF EXISTS `t_users_archive`;
DELIMITER $$
CREATE TRIGGER `t_users_archive` BEFORE DELETE ON `users_archive` FOR EACH ROW INSERT INTO
  users_archive (
    select
      *,
      now ()
    from
      users
    where
      users.user_id = old.user_id
  )
$$
DELIMITER ;

-- --------------------------------------------------------

--
-- Table structure for table `users_audit`
--

DROP TABLE IF EXISTS `users_audit`;
CREATE TABLE IF NOT EXISTS `users_audit` (
  `user_id` int NOT NULL,
  `name` varchar(100) DEFAULT NULL,
  `mobile` varchar(15) NOT NULL,
  `email` varchar(100) DEFAULT NULL,
  `password` varchar(150) DEFAULT NULL,
  `status` tinyint(1) DEFAULT '1',
  `otp` varchar(6) NOT NULL,
  `otp_expires_at` datetime DEFAULT NULL,
  `created_on` datetime NOT NULL,
  `created_by` int DEFAULT NULL,
  `updated_on` datetime DEFAULT NULL ON UPDATE CURRENT_TIMESTAMP,
  `updated_by` int DEFAULT NULL,
  `diet` varchar(20) DEFAULT NULL
) ENGINE=MyISAM DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;

--
-- Dumping data for table `users_audit`
--

INSERT INTO `users_audit` (`user_id`, `name`, `mobile`, `email`, `password`, `status`, `otp`, `otp_expires_at`, `created_on`, `created_by`, `updated_on`, `updated_by`, `diet`) VALUES
(1, NULL, '8686643403', NULL, NULL, 1, '264244', '2026-01-21 16:37:33', '2026-01-21 16:32:32', NULL, '2026-01-21 16:32:32', NULL, NULL),
(1, NULL, '8686643403', NULL, NULL, 1, '', NULL, '2026-01-21 16:32:32', NULL, '2026-01-21 16:32:58', NULL, NULL),
(1, NULL, '8686643403', NULL, NULL, 1, '557496', '2026-03-22 13:19:36', '2026-01-21 16:32:32', NULL, '2026-03-22 13:14:35', NULL, NULL),
(1, NULL, '8686643403', NULL, NULL, 1, '', NULL, '2026-01-21 16:32:32', NULL, '2026-03-22 13:14:55', NULL, NULL),
(1, NULL, '8686643403', NULL, NULL, 1, '836468', '2026-06-17 16:44:57', '2026-01-21 16:32:32', NULL, '2026-06-17 16:39:57', NULL, NULL),
(3, NULL, '8897515440', NULL, NULL, 1, '624996', '2026-06-22 11:14:24', '2026-06-22 11:09:23', NULL, '2026-06-22 11:09:23', NULL, NULL),
(3, NULL, '8897515440', NULL, NULL, 1, '', NULL, '2026-06-22 11:09:23', NULL, '2026-06-22 11:09:37', NULL, NULL),
(3, NULL, '8897515440', NULL, NULL, 1, '415105', '2026-06-22 11:20:01', '2026-06-22 11:09:23', NULL, '2026-06-22 11:15:00', NULL, NULL),
(3, NULL, '8897515440', NULL, NULL, 1, '', NULL, '2026-06-22 11:09:23', NULL, '2026-06-22 11:15:10', NULL, NULL),
(3, NULL, '8897515440', NULL, NULL, 1, '114893', '2026-06-22 12:19:15', '2026-06-22 11:09:23', NULL, '2026-06-22 12:14:14', NULL, NULL),
(3, NULL, '8897515440', NULL, NULL, 1, '', NULL, '2026-06-22 11:09:23', NULL, '2026-06-22 12:14:24', NULL, NULL),
(3, 'srikar', '8897515440', NULL, NULL, 1, '', NULL, '2026-06-22 11:09:23', NULL, '2026-06-22 12:23:21', NULL, NULL),
(3, 'srikar', '8897515440', NULL, NULL, 1, '', NULL, '2026-06-22 11:09:23', NULL, '2026-06-22 12:23:21', NULL, NULL),
(3, 'srikar', '8897515440', NULL, NULL, 1, '644004', '2026-06-22 12:47:52', '2026-06-22 11:09:23', NULL, '2026-06-22 12:42:51', NULL, NULL),
(3, 'srikar', '8897515440', NULL, NULL, 1, '', NULL, '2026-06-22 11:09:23', NULL, '2026-06-22 12:43:11', NULL, NULL),
(3, 'srikar aleti', '8897515440', NULL, NULL, 1, '', NULL, '2026-06-22 11:09:23', NULL, '2026-06-22 12:43:38', NULL, NULL),
(3, 'srikar', '8897515440', 'srikar@gmail.com', NULL, 1, '', NULL, '2026-06-22 11:09:23', NULL, '2026-06-22 12:51:08', NULL, 'Non-Veg'),
(3, 'srikar aleti', '8897515440', 'srikar@gmail.com', NULL, 1, '', NULL, '2026-06-22 11:09:23', NULL, '2026-06-22 12:54:40', NULL, 'Veg'),
(3, 'srikar aleti', '8897515440', 'srikar@gmail.com', NULL, 1, '', NULL, '2026-06-22 11:09:23', NULL, '2026-06-22 12:55:28', NULL, 'Non-Veg'),
(3, 'srikar aleti', '8897515440', 'srikar@gmail.com', NULL, 1, '570710', '2026-06-22 13:01:07', '2026-06-22 11:09:23', NULL, '2026-06-22 12:56:07', NULL, 'Non-Veg'),
(3, 'srikar aleti', '8897515440', 'srikar@gmail.com', NULL, 1, '', NULL, '2026-06-22 11:09:23', NULL, '2026-06-22 12:56:28', NULL, 'Non-Veg'),
(3, 'srikar', '8897515440', 'srikar123@gmail.com', NULL, 1, '', NULL, '2026-06-22 11:09:23', NULL, '2026-06-22 13:02:27', NULL, 'Veg'),
(3, 'srikar', '8897515440', 'srikar123@gmail.com', NULL, 1, '974560', '2026-06-22 13:08:04', '2026-06-22 11:09:23', NULL, '2026-06-22 13:03:04', NULL, 'Veg'),
(3, 'srikar', '8897515440', 'srikar123@gmail.com', NULL, 1, '', NULL, '2026-06-22 11:09:23', NULL, '2026-06-22 13:03:15', NULL, 'Veg'),
(3, 'srikar', '8897515440', 'srikar123@gmail.com', NULL, 1, '767309', '2026-06-22 13:17:56', '2026-06-22 11:09:23', NULL, '2026-06-22 13:12:56', NULL, 'Veg'),
(3, 'srikar', '8897515440', 'srikar123@gmail.com', NULL, 1, '', NULL, '2026-06-22 11:09:23', NULL, '2026-06-22 13:13:30', NULL, 'Veg'),
(3, 'srikat', '8897515440', NULL, NULL, 1, '', NULL, '2026-06-22 11:09:23', NULL, '2026-06-22 13:30:32', NULL, 'Veg'),
(3, 'srikat', '8897515440', NULL, NULL, 1, '632837', '2026-06-22 13:45:20', '2026-06-22 11:09:23', NULL, '2026-06-22 13:40:20', NULL, 'Veg'),
(3, 'srikat', '8897515440', NULL, NULL, 1, '', NULL, '2026-06-22 11:09:23', NULL, '2026-06-22 13:40:34', NULL, 'Veg'),
(4, NULL, '8897530271', NULL, NULL, 1, '546071', '2026-06-22 13:51:38', '2026-06-22 13:46:37', NULL, '2026-06-22 13:46:37', NULL, NULL),
(4, NULL, '8897530271', NULL, NULL, 1, '', NULL, '2026-06-22 13:46:37', NULL, '2026-06-22 13:46:45', NULL, NULL),
(5, NULL, '8897515540', NULL, NULL, 1, '659523', '2026-06-22 13:53:03', '2026-06-22 13:48:03', NULL, '2026-06-22 13:48:03', NULL, NULL),
(5, NULL, '8897515540', NULL, NULL, 1, '', NULL, '2026-06-22 13:48:03', NULL, '2026-06-22 13:48:15', NULL, NULL),
(3, 'srikar', '8897515440', 'srikar@gmail.com', NULL, 1, '', NULL, '2026-06-22 11:09:23', NULL, '2026-06-22 13:43:32', NULL, 'Non-Veg'),
(3, 'srikar', '8897515440', 'srikar@gmail.com', NULL, 1, '800740', '2026-06-22 13:54:10', '2026-06-22 11:09:23', NULL, '2026-06-22 13:49:10', NULL, 'Non-Veg'),
(6, NULL, '9875451587', NULL, NULL, 1, '667256', '2026-06-22 14:16:53', '2026-06-22 14:11:52', NULL, '2026-06-22 14:11:52', NULL, NULL),
(6, NULL, '9875451587', NULL, NULL, 1, '', NULL, '2026-06-22 14:11:52', NULL, '2026-06-22 14:12:03', NULL, NULL),
(3, 'srikar', '8897515440', 'srikar@gmail.com', NULL, 1, '', NULL, '2026-06-22 11:09:23', NULL, '2026-06-22 13:49:23', NULL, 'Non-Veg'),
(3, 'srikar', '8897515440', 'srikar@gmail.com', NULL, 1, '579736', '2026-06-23 17:41:20', '2026-06-22 11:09:23', NULL, '2026-06-23 17:36:20', NULL, 'Non-Veg'),
(3, 'srikar', '8897515440', 'srikar@gmail.com', NULL, 1, '610768', '2026-06-23 17:41:54', '2026-06-22 11:09:23', NULL, '2026-06-23 17:36:54', NULL, 'Non-Veg'),
(3, 'srikar', '8897515440', 'srikar@gmail.com', NULL, 1, '', NULL, '2026-06-22 11:09:23', NULL, '2026-06-23 17:37:04', NULL, 'Non-Veg'),
(3, 'srikar', '8897515440', 'srikar@gmail.com', NULL, 1, '373654', '2026-06-26 10:39:15', '2026-06-22 11:09:23', NULL, '2026-06-26 10:34:15', NULL, 'Non-Veg'),
(3, 'srikar', '8897515440', 'srikar@gmail.com', NULL, 1, '', NULL, '2026-06-22 11:09:23', NULL, '2026-06-26 10:34:31', NULL, 'Non-Veg'),
(3, 'srikar', '8897515440', 'srikar@gmail.com', NULL, 1, '307816', '2026-06-26 16:13:49', '2026-06-22 11:09:23', NULL, '2026-06-26 16:08:49', NULL, 'Non-Veg'),
(3, 'srikar', '8897515440', 'srikar@gmail.com', NULL, 1, '', NULL, '2026-06-22 11:09:23', NULL, '2026-06-26 16:09:03', NULL, 'Non-Veg'),
(3, 'srikar', '8897515440', 'srikar@gmail.com', NULL, 1, '520169', '2026-06-26 16:18:17', '2026-06-22 11:09:23', NULL, '2026-06-26 16:13:17', NULL, 'Non-Veg'),
(3, 'srikar', '8897515440', 'srikar@gmail.com', NULL, 1, '', NULL, '2026-06-22 11:09:23', NULL, '2026-06-26 16:13:27', NULL, 'Non-Veg'),
(3, 'srikar', '8897515440', 'srikar@gmail.com', NULL, 1, '240077', '2026-06-28 01:00:14', '2026-06-22 11:09:23', NULL, '2026-06-28 00:55:13', NULL, 'Non-Veg'),
(3, 'srikar', '8897515440', 'srikar@gmail.com', NULL, 1, '', NULL, '2026-06-22 11:09:23', NULL, '2026-06-28 00:55:34', NULL, 'Non-Veg'),
(3, 'srikar', '8897515440', 'srikar@gmail.com', NULL, 1, '253872', '2026-06-28 11:14:58', '2026-06-22 11:09:23', NULL, '2026-06-28 11:09:58', NULL, 'Non-Veg'),
(3, 'srikar', '8897515440', 'srikar@gmail.com', NULL, 1, '', NULL, '2026-06-22 11:09:23', NULL, '2026-06-28 11:10:36', NULL, 'Non-Veg'),
(3, 'srikar', '8897515440', 'srikar@gmail.com', NULL, 1, '495179', '2026-06-28 14:45:11', '2026-06-22 11:09:23', NULL, '2026-06-28 14:40:10', NULL, 'Non-Veg'),
(3, 'srikar', '8897515440', 'srikar@gmail.com', NULL, 1, '', NULL, '2026-06-22 11:09:23', NULL, '2026-06-28 14:40:38', NULL, 'Non-Veg'),
(3, 'srikar', '8897515440', 'srikar@gmail.com', NULL, 1, '944951', '2026-06-28 17:38:07', '2026-06-22 11:09:23', NULL, '2026-06-28 17:33:06', NULL, 'Non-Veg'),
(3, 'srikar', '8897515440', 'srikar@gmail.com', NULL, 1, '', NULL, '2026-06-22 11:09:23', NULL, '2026-06-28 17:33:20', NULL, 'Non-Veg'),
(3, 'srikar', '8897515440', 'srikar@gmail.com', NULL, 1, '604645', '2026-06-28 20:28:08', '2026-06-22 11:09:23', NULL, '2026-06-28 20:23:08', NULL, 'Non-Veg'),
(3, 'srikar', '8897515440', 'srikar@gmail.com', NULL, 1, '', NULL, '2026-06-22 11:09:23', NULL, '2026-06-28 20:23:31', NULL, 'Non-Veg'),
(3, 'srikar', '8897515440', 'srikar@gmail.com', NULL, 1, '888783', '2026-06-28 23:39:00', '2026-06-22 11:09:23', NULL, '2026-06-28 23:34:00', NULL, 'Non-Veg'),
(3, 'srikar', '8897515440', 'srikar@gmail.com', NULL, 1, '', NULL, '2026-06-22 11:09:23', NULL, '2026-06-28 23:34:17', NULL, 'Non-Veg'),
(3, 'srikar', '8897515440', 'srikar@gmail.com', NULL, 1, '517389', '2026-06-29 10:10:22', '2026-06-22 11:09:23', NULL, '2026-06-29 10:05:22', NULL, 'Non-Veg'),
(3, 'srikar', '8897515440', 'srikar@gmail.com', NULL, 1, '', NULL, '2026-06-22 11:09:23', NULL, '2026-06-29 10:05:40', NULL, 'Non-Veg'),
(3, 'srikar', '8897515440', 'srikar@gmail.com', NULL, 1, '250212', '2026-06-29 11:41:33', '2026-06-22 11:09:23', NULL, '2026-06-29 11:36:32', NULL, 'Non-Veg'),
(3, 'srikar', '8897515440', 'srikar@gmail.com', NULL, 1, '', NULL, '2026-06-22 11:09:23', NULL, '2026-06-29 11:37:26', NULL, 'Non-Veg'),
(3, 'srikar', '8897515440', 'srikar@gmail.com', NULL, 1, '635702', '2026-06-29 12:51:55', '2026-06-22 11:09:23', NULL, '2026-06-29 12:46:55', NULL, 'Non-Veg'),
(3, 'srikar', '8897515440', 'srikar@gmail.com', NULL, 1, '', NULL, '2026-06-22 11:09:23', NULL, '2026-06-29 12:47:08', NULL, 'Non-Veg'),
(3, 'srikar', '8897515440', 'srikar@gmail.com', NULL, 1, '134091', '2026-06-29 14:26:22', '2026-06-22 11:09:23', NULL, '2026-06-29 14:21:21', NULL, 'Non-Veg'),
(3, 'srikar', '8897515440', 'srikar@gmail.com', NULL, 1, '', NULL, '2026-06-22 11:09:23', NULL, '2026-06-29 14:21:30', NULL, 'Non-Veg'),
(3, 'srikar', '8897515440', 'srikar@gmail.com', NULL, 1, '269337', '2026-06-29 14:59:28', '2026-06-22 11:09:23', NULL, '2026-06-29 14:54:28', NULL, 'Non-Veg'),
(3, 'srikar', '8897515440', 'srikar@gmail.com', NULL, 1, '', NULL, '2026-06-22 11:09:23', NULL, '2026-06-29 14:54:43', NULL, 'Non-Veg'),
(3, 'srikar', '8897515440', 'srikar@gmail.com', NULL, 1, '349626', '2026-06-29 15:12:17', '2026-06-22 11:09:23', NULL, '2026-06-29 15:07:17', NULL, 'Non-Veg'),
(3, 'srikar', '8897515440', 'srikar@gmail.com', NULL, 1, '', NULL, '2026-06-22 11:09:23', NULL, '2026-06-29 15:07:35', NULL, 'Non-Veg'),
(3, 'srikar', '8897515440', 'srikar@gmail.com', NULL, 1, '817065', '2026-06-29 20:31:30', '2026-06-22 11:09:23', NULL, '2026-06-29 20:26:30', NULL, 'Non-Veg'),
(3, 'srikar', '8897515440', 'srikar@gmail.com', NULL, 1, '', NULL, '2026-06-22 11:09:23', NULL, '2026-06-29 20:26:54', NULL, 'Non-Veg'),
(3, 'srikar', '8897515440', 'srikar@gmail.com', NULL, 1, '200427', '2026-06-29 22:54:20', '2026-06-22 11:09:23', NULL, '2026-06-29 22:49:20', NULL, 'Non-Veg'),
(3, 'srikar', '8897515440', 'srikar@gmail.com', NULL, 1, '804105', '2026-06-29 22:54:48', '2026-06-22 11:09:23', NULL, '2026-06-29 22:49:48', NULL, 'Non-Veg'),
(3, 'srikar', '8897515440', 'srikar@gmail.com', NULL, 1, '', NULL, '2026-06-22 11:09:23', NULL, '2026-06-29 22:50:00', NULL, 'Non-Veg'),
(3, 'srikar', '8897515440', 'srikar@gmail.com', NULL, 1, '102210', '2026-07-01 17:33:35', '2026-06-22 11:09:23', NULL, '2026-07-01 17:28:35', NULL, 'Non-Veg'),
(3, 'srikar', '8897515440', 'srikar@gmail.com', NULL, 1, '', NULL, '2026-06-22 11:09:23', NULL, '2026-07-01 17:29:09', NULL, 'Non-Veg'),
(3, 'srikar', '8897515440', 'srikar@gmail.com', NULL, 1, '120300', '2026-07-02 10:34:11', '2026-06-22 11:09:23', NULL, '2026-07-02 10:29:10', NULL, 'Non-Veg'),
(3, 'srikar', '8897515440', 'srikar@gmail.com', NULL, 1, '', NULL, '2026-06-22 11:09:23', NULL, '2026-07-02 10:29:26', NULL, 'Non-Veg'),
(7, NULL, '8897515555', NULL, NULL, 1, '838907', '2026-07-02 12:06:49', '2026-07-02 12:01:49', NULL, '2026-07-02 12:01:49', NULL, NULL),
(7, NULL, '8897515555', NULL, NULL, 1, '', NULL, '2026-07-02 12:01:49', NULL, '2026-07-02 12:02:07', NULL, NULL),
(3, 'srikar', '8897515440', 'srikar@gmail.com', NULL, 1, '', NULL, '2026-06-22 11:09:23', NULL, '2026-07-02 10:29:26', NULL, 'Non-Veg'),
(3, 'srikar', '8897515440', 'srikar@gmail.com', NULL, 1, '260638', '2026-07-02 14:27:22', '2026-06-22 11:09:23', NULL, '2026-07-02 14:22:22', NULL, 'Non-Veg'),
(3, 'srikar', '8897515440', 'srikar@gmail.com', NULL, 1, '', NULL, '2026-06-22 11:09:23', NULL, '2026-07-02 14:22:33', NULL, 'Non-Veg'),
(3, 'srikar', '8897515440', 'srikar@gmail.com', NULL, 1, '671457', '2026-07-04 16:43:25', '2026-06-22 11:09:23', NULL, '2026-07-04 16:38:24', NULL, 'Non-Veg'),
(3, 'srikar', '8897515440', 'srikar@gmail.com', NULL, 1, '', NULL, '2026-06-22 11:09:23', NULL, '2026-07-04 16:38:45', NULL, 'Non-Veg'),
(3, 'srikar', '8897515440', 'srikar@gmail.com', NULL, 1, '927938', '2026-07-04 17:28:33', '2026-06-22 11:09:23', NULL, '2026-07-04 17:23:33', NULL, 'Non-Veg'),
(3, 'srikar', '8897515440', 'srikar@gmail.com', NULL, 1, '', NULL, '2026-06-22 11:09:23', NULL, '2026-07-04 17:24:00', NULL, 'Non-Veg'),
(3, 'srikar', '8897515440', 'srikar@gmail.com', NULL, 1, '173477', '2026-07-04 18:52:38', '2026-06-22 11:09:23', NULL, '2026-07-04 18:47:38', NULL, 'Non-Veg'),
(3, 'srikar', '8897515440', 'srikar@gmail.com', NULL, 1, '', NULL, '2026-06-22 11:09:23', NULL, '2026-07-04 18:47:59', NULL, 'Non-Veg'),
(3, 'srikar', '8897515440', 'srikar@gmail.com', NULL, 1, '321597', '2026-07-05 00:48:40', '2026-06-22 11:09:23', NULL, '2026-07-05 00:43:40', NULL, 'Non-Veg'),
(3, 'srikar', '8897515440', 'srikar@gmail.com', NULL, 1, '', NULL, '2026-06-22 11:09:23', NULL, '2026-07-05 00:44:01', NULL, 'Non-Veg'),
(3, 'srikar', '8897515440', 'srikar@gmail.com', NULL, 1, '818817', '2026-07-05 17:14:28', '2026-06-22 11:09:23', NULL, '2026-07-05 17:09:28', NULL, 'Non-Veg'),
(3, 'srikar', '8897515440', 'srikar@gmail.com', NULL, 1, '', NULL, '2026-06-22 11:09:23', NULL, '2026-07-05 17:09:55', NULL, 'Non-Veg'),
(3, 'srikar', '8897515440', 'srikar@gmail.com', NULL, 1, '597094', '2026-07-06 10:34:02', '2026-06-22 11:09:23', NULL, '2026-07-06 10:29:02', NULL, 'Non-Veg'),
(3, 'srikar', '8897515440', 'srikar@gmail.com', NULL, 1, '', NULL, '2026-06-22 11:09:23', NULL, '2026-07-06 10:29:27', NULL, 'Non-Veg'),
(3, 'srikar', '8897515440', 'srikar@gmail.com', NULL, 1, '407965', '2026-07-06 13:38:47', '2026-06-22 11:09:23', NULL, '2026-07-06 13:33:47', NULL, 'Non-Veg');

-- --------------------------------------------------------

--
-- Table structure for table `user_roles`
--

DROP TABLE IF EXISTS `user_roles`;
CREATE TABLE IF NOT EXISTS `user_roles` (
  `user_role_id` int NOT NULL AUTO_INCREMENT,
  `user_id` int NOT NULL,
  `role_id` int NOT NULL,
  `created_by` int NOT NULL,
  `created_on` datetime NOT NULL,
  `updated_by` int DEFAULT NULL,
  `updated_on` datetime DEFAULT NULL,
  PRIMARY KEY (`user_role_id`)
) ENGINE=MyISAM AUTO_INCREMENT=695 DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_general_ci;

--
-- Dumping data for table `user_roles`
--

INSERT INTO `user_roles` (`user_role_id`, `user_id`, `role_id`, `created_by`, `created_on`, `updated_by`, `updated_on`) VALUES
(2, 1, 1, 1, '2025-06-30 06:01:14', NULL, NULL);

--
-- Triggers `user_roles`
--
DROP TRIGGER IF EXISTS `t_user_roles_archive`;
DELIMITER $$
CREATE TRIGGER `t_user_roles_archive` BEFORE DELETE ON `user_roles` FOR EACH ROW INSERT INTO
  user_roles_archive (
    select
      *,
      now()
    from
      user_roles
    where
      user_roles.user_role_id = old.user_role_id
  )
$$
DELIMITER ;
DROP TRIGGER IF EXISTS `t_user_roles_audit`;
DELIMITER $$
CREATE TRIGGER `t_user_roles_audit` BEFORE UPDATE ON `user_roles` FOR EACH ROW INSERT INTO
  user_roles_audit (
    select
      *
    from
      user_roles
    where
      user_roles.user_role_id = old.user_role_id
  )
$$
DELIMITER ;

-- --------------------------------------------------------

--
-- Table structure for table `user_roles_archive`
--

DROP TABLE IF EXISTS `user_roles_archive`;
CREATE TABLE IF NOT EXISTS `user_roles_archive` (
  `user_role_id` int NOT NULL,
  `role_id` int NOT NULL,
  `user_id` int NOT NULL,
  `created_by` int NOT NULL,
  `created_on` datetime NOT NULL,
  `updated_by` int DEFAULT NULL,
  `updated_on` datetime DEFAULT NULL,
  `deleted_on` datetime DEFAULT NULL
) ENGINE=MyISAM DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_general_ci;

--
-- Dumping data for table `user_roles_archive`
--

INSERT INTO `user_roles_archive` (`user_role_id`, `role_id`, `user_id`, `created_by`, `created_on`, `updated_by`, `updated_on`, `deleted_on`) VALUES
(1, 1, 1, 0, '2025-06-27 08:27:01', NULL, NULL, '2025-06-30 11:08:27'),
(3, 10, 2, 1, '2025-06-30 11:47:24', NULL, NULL, '2025-06-30 14:34:12'),
(4, 11, 3, 1, '2025-06-30 11:47:24', NULL, NULL, '2025-06-30 14:34:12'),
(5, 12, 3, 1, '2025-06-30 11:51:12', NULL, NULL, '2025-06-30 14:34:12'),
(6, 13, 2, 1, '2025-06-30 12:44:17', NULL, NULL, '2025-06-30 14:34:12'),
(7, 14, 3, 1, '2025-06-30 12:44:17', NULL, NULL, '2025-06-30 14:34:12'),
(9, 16, 3, 1, '2025-06-30 14:40:20', NULL, NULL, '2025-06-30 14:41:44'),
(8, 15, 2, 1, '2025-06-30 14:40:20', NULL, NULL, '2025-06-30 14:41:44'),
(14, 21, 3, 1, '2025-07-01 12:24:37', NULL, NULL, '2025-07-03 17:07:45'),
(13, 20, 2, 1, '2025-07-01 12:24:37', NULL, NULL, '2025-07-03 17:07:45'),
(12, 19, 3, 1, '2025-06-30 15:30:56', NULL, NULL, '2025-07-03 17:07:45'),
(11, 18, 3, 1, '2025-06-30 14:43:59', NULL, NULL, '2025-07-03 17:07:45'),
(10, 17, 2, 1, '2025-06-30 14:43:59', NULL, NULL, '2025-07-03 17:07:45'),
(15, 22, 3, 1, '2025-07-02 17:01:50', NULL, NULL, '2025-07-03 17:07:45'),
(16, 23, 3, 1, '2025-07-02 17:28:15', NULL, NULL, '2025-07-03 17:07:45'),
(17, 24, 3, 1, '2025-07-03 16:27:50', NULL, NULL, '2025-07-03 17:07:45'),
(18, 25, 2, 1, '2025-07-03 16:29:39', NULL, NULL, '2025-07-03 17:07:45'),
(19, 26, 3, 1, '2025-07-03 16:29:39', NULL, NULL, '2025-07-03 17:07:45'),
(20, 27, 3, 1, '2025-07-03 16:47:27', NULL, NULL, '2025-07-03 17:07:45'),
(24, 31, 3, 1, '2025-07-04 09:36:19', NULL, NULL, '2025-07-04 11:30:41'),
(23, 30, 3, 1, '2025-07-04 09:34:03', NULL, NULL, '2025-07-04 11:30:41'),
(22, 29, 3, 1, '2025-07-03 17:19:48', NULL, NULL, '2025-07-04 11:30:41'),
(21, 28, 2, 1, '2025-07-03 17:19:48', NULL, NULL, '2025-07-04 11:30:41'),
(35, 42, 3, 1, '2025-07-04 11:39:39', NULL, NULL, '2025-07-04 15:40:27'),
(34, 41, 3, 1, '2025-07-04 11:39:39', NULL, NULL, '2025-07-04 15:40:27'),
(33, 40, 3, 1, '2025-07-04 11:39:39', NULL, NULL, '2025-07-04 15:40:27'),
(32, 39, 3, 1, '2025-07-04 11:39:39', NULL, NULL, '2025-07-04 15:40:27'),
(31, 38, 3, 1, '2025-07-04 11:39:39', NULL, NULL, '2025-07-04 15:40:27'),
(30, 37, 3, 1, '2025-07-04 11:39:39', NULL, NULL, '2025-07-04 15:40:27'),
(29, 36, 3, 1, '2025-07-04 11:39:39', NULL, NULL, '2025-07-04 15:40:27'),
(28, 35, 3, 1, '2025-07-04 11:39:39', NULL, NULL, '2025-07-04 15:40:27'),
(27, 34, 3, 1, '2025-07-04 11:39:39', NULL, NULL, '2025-07-04 15:40:27'),
(26, 33, 3, 1, '2025-07-04 11:37:17', NULL, NULL, '2025-07-04 15:40:27'),
(25, 32, 2, 1, '2025-07-04 11:37:17', NULL, NULL, '2025-07-04 15:40:27'),
(36, 43, 3, 1, '2025-07-04 11:39:39', NULL, NULL, '2025-07-04 15:40:27'),
(37, 44, 3, 1, '2025-07-04 11:39:39', NULL, NULL, '2025-07-04 15:40:27'),
(38, 45, 3, 1, '2025-07-04 11:39:39', NULL, NULL, '2025-07-04 15:40:27'),
(39, 46, 3, 1, '2025-07-04 11:39:39', NULL, NULL, '2025-07-04 15:40:27'),
(40, 47, 3, 1, '2025-07-04 11:39:39', NULL, NULL, '2025-07-04 15:40:27'),
(41, 48, 3, 1, '2025-07-04 11:39:39', NULL, NULL, '2025-07-04 15:40:27'),
(42, 49, 3, 1, '2025-07-04 11:39:39', NULL, NULL, '2025-07-04 15:40:27'),
(43, 50, 3, 1, '2025-07-04 11:39:39', NULL, NULL, '2025-07-04 15:40:27'),
(44, 51, 3, 1, '2025-07-04 11:39:39', NULL, NULL, '2025-07-04 15:40:27'),
(45, 52, 3, 1, '2025-07-04 11:39:39', NULL, NULL, '2025-07-04 15:40:27'),
(46, 53, 3, 1, '2025-07-04 11:39:39', NULL, NULL, '2025-07-04 15:40:27'),
(47, 54, 3, 1, '2025-07-04 11:39:39', NULL, NULL, '2025-07-04 15:40:27'),
(48, 55, 3, 1, '2025-07-04 11:39:39', NULL, NULL, '2025-07-04 15:40:27'),
(49, 56, 3, 1, '2025-07-04 11:39:39', NULL, NULL, '2025-07-04 15:40:27'),
(50, 57, 3, 1, '2025-07-04 11:39:39', NULL, NULL, '2025-07-04 15:40:27'),
(51, 58, 3, 1, '2025-07-04 11:39:39', NULL, NULL, '2025-07-04 15:40:27'),
(52, 59, 3, 1, '2025-07-04 11:39:39', NULL, NULL, '2025-07-04 15:40:27'),
(53, 60, 3, 1, '2025-07-04 11:39:39', NULL, NULL, '2025-07-04 15:40:27'),
(54, 61, 3, 1, '2025-07-04 11:39:39', NULL, NULL, '2025-07-04 15:40:27'),
(55, 62, 3, 1, '2025-07-04 11:39:39', NULL, NULL, '2025-07-04 15:40:27'),
(56, 63, 3, 1, '2025-07-04 11:39:39', NULL, NULL, '2025-07-04 15:40:27'),
(57, 64, 3, 1, '2025-07-04 11:39:39', NULL, NULL, '2025-07-04 15:40:27'),
(58, 65, 3, 1, '2025-07-04 11:39:39', NULL, NULL, '2025-07-04 15:40:27'),
(59, 66, 3, 1, '2025-07-04 11:39:39', NULL, NULL, '2025-07-04 15:40:27'),
(60, 67, 3, 1, '2025-07-04 11:39:39', NULL, NULL, '2025-07-04 15:40:27'),
(61, 68, 3, 1, '2025-07-04 11:39:39', NULL, NULL, '2025-07-04 15:40:27'),
(62, 69, 3, 1, '2025-07-04 11:39:39', NULL, NULL, '2025-07-04 15:40:27'),
(63, 70, 3, 1, '2025-07-04 11:39:39', NULL, NULL, '2025-07-04 15:40:27'),
(64, 71, 3, 1, '2025-07-04 11:39:39', NULL, NULL, '2025-07-04 15:40:27'),
(65, 72, 3, 1, '2025-07-04 11:39:39', NULL, NULL, '2025-07-04 15:40:27'),
(66, 73, 3, 1, '2025-07-04 11:39:39', NULL, NULL, '2025-07-04 15:40:27'),
(67, 74, 3, 1, '2025-07-04 11:39:39', NULL, NULL, '2025-07-04 15:40:27'),
(68, 75, 3, 1, '2025-07-04 11:39:39', NULL, NULL, '2025-07-04 15:40:27'),
(69, 76, 3, 1, '2025-07-04 11:39:39', NULL, NULL, '2025-07-04 15:40:27'),
(70, 77, 3, 1, '2025-07-04 11:39:39', NULL, NULL, '2025-07-04 15:40:27'),
(71, 78, 3, 1, '2025-07-04 11:39:39', NULL, NULL, '2025-07-04 15:40:27'),
(72, 79, 3, 1, '2025-07-04 11:39:39', NULL, NULL, '2025-07-04 15:40:27'),
(73, 80, 3, 1, '2025-07-04 11:39:39', NULL, NULL, '2025-07-04 15:40:27'),
(74, 81, 3, 1, '2025-07-04 11:39:39', NULL, NULL, '2025-07-04 15:40:27'),
(75, 82, 3, 1, '2025-07-04 11:39:39', NULL, NULL, '2025-07-04 15:40:27'),
(76, 83, 3, 1, '2025-07-04 11:39:39', NULL, NULL, '2025-07-04 15:40:27'),
(77, 84, 3, 1, '2025-07-04 11:39:39', NULL, NULL, '2025-07-04 15:40:27'),
(78, 85, 3, 1, '2025-07-04 11:39:39', NULL, NULL, '2025-07-04 15:40:27'),
(79, 86, 3, 1, '2025-07-04 11:39:39', NULL, NULL, '2025-07-04 15:40:27'),
(80, 87, 3, 1, '2025-07-04 11:39:39', NULL, NULL, '2025-07-04 15:40:27'),
(81, 88, 3, 1, '2025-07-04 11:39:39', NULL, NULL, '2025-07-04 15:40:27'),
(82, 89, 3, 1, '2025-07-04 11:39:39', NULL, NULL, '2025-07-04 15:40:27'),
(83, 90, 3, 1, '2025-07-04 11:39:39', NULL, NULL, '2025-07-04 15:40:27'),
(84, 91, 3, 1, '2025-07-04 11:39:39', NULL, NULL, '2025-07-04 15:40:27'),
(85, 92, 3, 1, '2025-07-04 11:39:39', NULL, NULL, '2025-07-04 15:40:27'),
(86, 93, 3, 1, '2025-07-04 11:39:39', NULL, NULL, '2025-07-04 15:40:27'),
(87, 94, 3, 1, '2025-07-04 11:39:39', NULL, NULL, '2025-07-04 15:40:27'),
(88, 95, 3, 1, '2025-07-04 11:39:39', NULL, NULL, '2025-07-04 15:40:27'),
(89, 96, 3, 1, '2025-07-04 11:39:39', NULL, NULL, '2025-07-04 15:40:27'),
(90, 97, 3, 1, '2025-07-04 11:39:39', NULL, NULL, '2025-07-04 15:40:27'),
(91, 98, 3, 1, '2025-07-04 11:39:39', NULL, NULL, '2025-07-04 15:40:27'),
(92, 99, 3, 1, '2025-07-04 11:39:39', NULL, NULL, '2025-07-04 15:40:27'),
(93, 100, 3, 1, '2025-07-04 11:39:39', NULL, NULL, '2025-07-04 15:40:27'),
(94, 101, 3, 1, '2025-07-04 11:39:39', NULL, NULL, '2025-07-04 15:40:27'),
(95, 102, 3, 1, '2025-07-04 11:39:39', NULL, NULL, '2025-07-04 15:40:27'),
(96, 103, 3, 1, '2025-07-04 11:39:39', NULL, NULL, '2025-07-04 15:40:27'),
(97, 104, 3, 1, '2025-07-04 11:39:39', NULL, NULL, '2025-07-04 15:40:27'),
(98, 105, 3, 1, '2025-07-04 11:39:39', NULL, NULL, '2025-07-04 15:40:27'),
(99, 106, 3, 1, '2025-07-04 11:39:39', NULL, NULL, '2025-07-04 15:40:27'),
(100, 107, 3, 1, '2025-07-04 11:39:39', NULL, NULL, '2025-07-04 15:40:27'),
(101, 108, 3, 1, '2025-07-04 11:39:39', NULL, NULL, '2025-07-04 15:40:27'),
(102, 109, 3, 1, '2025-07-04 11:39:39', NULL, NULL, '2025-07-04 15:40:27'),
(103, 110, 3, 1, '2025-07-04 11:39:39', NULL, NULL, '2025-07-04 15:40:27'),
(104, 111, 3, 1, '2025-07-04 11:39:39', NULL, NULL, '2025-07-04 15:40:27'),
(105, 112, 3, 1, '2025-07-04 11:39:39', NULL, NULL, '2025-07-04 15:40:27'),
(106, 113, 3, 1, '2025-07-04 11:39:39', NULL, NULL, '2025-07-04 15:40:27'),
(107, 114, 3, 1, '2025-07-04 11:39:39', NULL, NULL, '2025-07-04 15:40:27'),
(108, 115, 3, 1, '2025-07-04 11:39:39', NULL, NULL, '2025-07-04 15:40:27'),
(109, 116, 3, 1, '2025-07-04 11:39:39', NULL, NULL, '2025-07-04 15:40:27'),
(110, 117, 3, 1, '2025-07-04 11:39:39', NULL, NULL, '2025-07-04 15:40:27'),
(111, 118, 3, 1, '2025-07-04 11:39:39', NULL, NULL, '2025-07-04 15:40:27'),
(112, 119, 3, 1, '2025-07-04 11:39:39', NULL, NULL, '2025-07-04 15:40:27'),
(113, 120, 3, 1, '2025-07-04 11:39:39', NULL, NULL, '2025-07-04 15:40:27'),
(114, 121, 3, 1, '2025-07-04 11:39:39', NULL, NULL, '2025-07-04 15:40:27'),
(115, 122, 3, 1, '2025-07-04 11:39:39', NULL, NULL, '2025-07-04 15:40:27'),
(116, 123, 3, 1, '2025-07-04 11:39:39', NULL, NULL, '2025-07-04 15:40:27'),
(117, 124, 3, 1, '2025-07-04 11:39:39', NULL, NULL, '2025-07-04 15:40:27'),
(118, 125, 3, 1, '2025-07-04 11:39:39', NULL, NULL, '2025-07-04 15:40:27'),
(119, 126, 3, 1, '2025-07-04 11:39:39', NULL, NULL, '2025-07-04 15:40:27'),
(120, 127, 3, 1, '2025-07-04 11:39:39', NULL, NULL, '2025-07-04 15:40:27'),
(121, 128, 3, 1, '2025-07-04 11:39:39', NULL, NULL, '2025-07-04 15:40:27'),
(122, 129, 3, 1, '2025-07-04 11:39:39', NULL, NULL, '2025-07-04 15:40:27'),
(123, 130, 3, 1, '2025-07-04 11:39:39', NULL, NULL, '2025-07-04 15:40:27'),
(124, 131, 3, 1, '2025-07-04 11:39:39', NULL, NULL, '2025-07-04 15:40:27'),
(125, 132, 3, 1, '2025-07-04 11:39:39', NULL, NULL, '2025-07-04 15:40:27'),
(126, 133, 3, 1, '2025-07-04 11:39:39', NULL, NULL, '2025-07-04 15:40:27'),
(127, 134, 3, 1, '2025-07-04 11:39:39', NULL, NULL, '2025-07-04 15:40:27'),
(128, 135, 3, 1, '2025-07-04 11:39:39', NULL, NULL, '2025-07-04 15:40:27'),
(129, 136, 3, 1, '2025-07-04 11:39:39', NULL, NULL, '2025-07-04 15:40:27'),
(130, 137, 3, 1, '2025-07-04 11:39:39', NULL, NULL, '2025-07-04 15:40:27'),
(131, 138, 3, 1, '2025-07-04 11:39:39', NULL, NULL, '2025-07-04 15:40:27'),
(132, 139, 3, 1, '2025-07-04 11:39:39', NULL, NULL, '2025-07-04 15:40:27'),
(133, 140, 3, 1, '2025-07-04 11:39:39', NULL, NULL, '2025-07-04 15:40:27'),
(134, 141, 3, 1, '2025-07-04 11:39:39', NULL, NULL, '2025-07-04 15:40:27'),
(135, 142, 3, 1, '2025-07-04 11:39:39', NULL, NULL, '2025-07-04 15:40:27'),
(136, 143, 3, 1, '2025-07-04 11:39:39', NULL, NULL, '2025-07-04 15:40:27'),
(137, 144, 3, 1, '2025-07-04 11:39:39', NULL, NULL, '2025-07-04 15:40:27'),
(138, 145, 3, 1, '2025-07-04 11:39:39', NULL, NULL, '2025-07-04 15:40:27'),
(139, 146, 3, 1, '2025-07-04 11:39:39', NULL, NULL, '2025-07-04 15:40:27'),
(140, 147, 3, 1, '2025-07-04 11:39:39', NULL, NULL, '2025-07-04 15:40:27'),
(141, 148, 3, 1, '2025-07-04 11:39:39', NULL, NULL, '2025-07-04 15:40:27'),
(142, 149, 3, 1, '2025-07-04 11:39:39', NULL, NULL, '2025-07-04 15:40:27'),
(143, 150, 3, 1, '2025-07-04 11:39:39', NULL, NULL, '2025-07-04 15:40:27'),
(144, 151, 3, 1, '2025-07-04 11:39:39', NULL, NULL, '2025-07-04 15:40:27'),
(145, 152, 3, 1, '2025-07-04 11:39:39', NULL, NULL, '2025-07-04 15:40:27'),
(146, 153, 3, 1, '2025-07-04 11:39:39', NULL, NULL, '2025-07-04 15:40:27'),
(147, 154, 3, 1, '2025-07-04 11:39:39', NULL, NULL, '2025-07-04 15:40:27'),
(148, 155, 3, 1, '2025-07-04 11:39:39', NULL, NULL, '2025-07-04 15:40:27'),
(149, 156, 3, 1, '2025-07-04 11:39:39', NULL, NULL, '2025-07-04 15:40:27'),
(150, 157, 3, 1, '2025-07-04 11:39:39', NULL, NULL, '2025-07-04 15:40:27'),
(151, 158, 3, 1, '2025-07-04 11:39:39', NULL, NULL, '2025-07-04 15:40:27'),
(152, 159, 3, 1, '2025-07-04 11:39:39', NULL, NULL, '2025-07-04 15:40:27'),
(153, 160, 3, 1, '2025-07-04 11:39:39', NULL, NULL, '2025-07-04 15:40:27'),
(154, 161, 3, 1, '2025-07-04 11:39:39', NULL, NULL, '2025-07-04 15:40:27'),
(155, 162, 3, 1, '2025-07-04 11:39:39', NULL, NULL, '2025-07-04 15:40:27'),
(156, 163, 3, 1, '2025-07-04 11:39:39', NULL, NULL, '2025-07-04 15:40:27'),
(157, 164, 3, 1, '2025-07-04 11:39:39', NULL, NULL, '2025-07-04 15:40:27'),
(158, 165, 3, 1, '2025-07-04 11:39:39', NULL, NULL, '2025-07-04 15:40:27'),
(159, 166, 3, 1, '2025-07-04 11:39:39', NULL, NULL, '2025-07-04 15:40:27'),
(160, 167, 3, 1, '2025-07-04 11:39:39', NULL, NULL, '2025-07-04 15:40:27'),
(161, 168, 3, 1, '2025-07-04 11:39:39', NULL, NULL, '2025-07-04 15:40:27'),
(162, 169, 3, 1, '2025-07-04 11:39:39', NULL, NULL, '2025-07-04 15:40:27'),
(163, 170, 3, 1, '2025-07-04 11:39:39', NULL, NULL, '2025-07-04 15:40:27'),
(164, 171, 3, 1, '2025-07-04 11:39:39', NULL, NULL, '2025-07-04 15:40:27'),
(165, 172, 3, 1, '2025-07-04 11:39:39', NULL, NULL, '2025-07-04 15:40:27'),
(166, 173, 3, 1, '2025-07-04 11:39:39', NULL, NULL, '2025-07-04 15:40:27'),
(167, 174, 3, 1, '2025-07-04 11:39:39', NULL, NULL, '2025-07-04 15:40:27'),
(168, 175, 3, 1, '2025-07-04 11:39:39', NULL, NULL, '2025-07-04 15:40:27'),
(169, 176, 3, 1, '2025-07-04 11:39:39', NULL, NULL, '2025-07-04 15:40:27'),
(170, 177, 3, 1, '2025-07-04 11:39:39', NULL, NULL, '2025-07-04 15:40:27'),
(171, 178, 3, 1, '2025-07-04 11:39:39', NULL, NULL, '2025-07-04 15:40:27'),
(172, 179, 3, 1, '2025-07-04 11:39:39', NULL, NULL, '2025-07-04 15:40:27'),
(173, 180, 3, 1, '2025-07-04 11:39:39', NULL, NULL, '2025-07-04 15:40:27'),
(174, 181, 3, 1, '2025-07-04 11:39:39', NULL, NULL, '2025-07-04 15:40:27'),
(175, 182, 3, 1, '2025-07-04 11:39:39', NULL, NULL, '2025-07-04 15:40:27'),
(176, 183, 3, 1, '2025-07-04 11:39:39', NULL, NULL, '2025-07-04 15:40:27'),
(177, 184, 3, 1, '2025-07-04 11:39:39', NULL, NULL, '2025-07-04 15:40:27'),
(178, 185, 3, 1, '2025-07-04 11:39:39', NULL, NULL, '2025-07-04 15:40:27'),
(179, 186, 3, 1, '2025-07-04 11:39:39', NULL, NULL, '2025-07-04 15:40:27'),
(180, 187, 3, 1, '2025-07-04 11:39:39', NULL, NULL, '2025-07-04 15:40:27'),
(181, 188, 3, 1, '2025-07-04 11:39:39', NULL, NULL, '2025-07-04 15:40:27'),
(182, 189, 3, 1, '2025-07-04 11:39:39', NULL, NULL, '2025-07-04 15:40:27'),
(183, 190, 3, 1, '2025-07-04 11:39:39', NULL, NULL, '2025-07-04 15:40:27'),
(184, 191, 3, 1, '2025-07-04 11:39:39', NULL, NULL, '2025-07-04 15:40:27'),
(185, 192, 3, 1, '2025-07-04 11:39:39', NULL, NULL, '2025-07-04 15:40:27'),
(186, 193, 3, 1, '2025-07-04 11:39:39', NULL, NULL, '2025-07-04 15:40:27'),
(187, 194, 3, 1, '2025-07-04 11:39:39', NULL, NULL, '2025-07-04 15:40:27'),
(188, 195, 3, 1, '2025-07-04 11:39:39', NULL, NULL, '2025-07-04 15:40:27'),
(189, 196, 3, 1, '2025-07-04 11:39:39', NULL, NULL, '2025-07-04 15:40:27'),
(190, 197, 3, 1, '2025-07-04 11:39:39', NULL, NULL, '2025-07-04 15:40:27'),
(191, 198, 3, 1, '2025-07-04 11:39:39', NULL, NULL, '2025-07-04 15:40:27'),
(192, 199, 3, 1, '2025-07-04 11:39:39', NULL, NULL, '2025-07-04 15:40:27'),
(193, 200, 3, 1, '2025-07-04 11:39:39', NULL, NULL, '2025-07-04 15:40:27'),
(194, 201, 3, 1, '2025-07-04 11:39:39', NULL, NULL, '2025-07-04 15:40:27'),
(195, 202, 3, 1, '2025-07-04 11:39:39', NULL, NULL, '2025-07-04 15:40:27'),
(196, 203, 3, 1, '2025-07-04 11:39:39', NULL, NULL, '2025-07-04 15:40:27'),
(197, 204, 3, 1, '2025-07-04 11:39:39', NULL, NULL, '2025-07-04 15:40:27'),
(198, 205, 3, 1, '2025-07-04 11:39:39', NULL, NULL, '2025-07-04 15:40:27'),
(199, 206, 3, 1, '2025-07-04 11:39:39', NULL, NULL, '2025-07-04 15:40:27'),
(200, 207, 3, 1, '2025-07-04 11:39:39', NULL, NULL, '2025-07-04 15:40:27'),
(201, 208, 3, 1, '2025-07-04 11:39:39', NULL, NULL, '2025-07-04 15:40:27'),
(202, 209, 3, 1, '2025-07-04 11:39:39', NULL, NULL, '2025-07-04 15:40:27'),
(203, 210, 3, 1, '2025-07-04 11:39:39', NULL, NULL, '2025-07-04 15:40:27'),
(204, 211, 3, 1, '2025-07-04 11:39:39', NULL, NULL, '2025-07-04 15:40:27'),
(205, 212, 3, 1, '2025-07-04 11:39:39', NULL, NULL, '2025-07-04 15:40:27'),
(206, 213, 3, 1, '2025-07-04 11:39:39', NULL, NULL, '2025-07-04 15:40:27'),
(207, 214, 3, 1, '2025-07-04 11:39:39', NULL, NULL, '2025-07-04 15:40:27'),
(208, 215, 3, 1, '2025-07-04 11:39:39', NULL, NULL, '2025-07-04 15:40:27'),
(209, 216, 3, 1, '2025-07-04 11:39:39', NULL, NULL, '2025-07-04 15:40:27'),
(210, 217, 3, 1, '2025-07-04 11:39:39', NULL, NULL, '2025-07-04 15:40:27'),
(211, 218, 3, 1, '2025-07-04 11:39:39', NULL, NULL, '2025-07-04 15:40:27'),
(212, 219, 3, 1, '2025-07-04 11:39:39', NULL, NULL, '2025-07-04 15:40:27'),
(213, 220, 3, 1, '2025-07-04 11:39:39', NULL, NULL, '2025-07-04 15:40:27'),
(214, 221, 3, 1, '2025-07-04 11:39:39', NULL, NULL, '2025-07-04 15:40:27'),
(215, 222, 3, 1, '2025-07-04 11:39:39', NULL, NULL, '2025-07-04 15:40:27'),
(216, 223, 3, 1, '2025-07-04 11:39:39', NULL, NULL, '2025-07-04 15:40:27'),
(217, 224, 3, 1, '2025-07-04 11:39:39', NULL, NULL, '2025-07-04 15:40:27'),
(218, 225, 3, 1, '2025-07-04 11:39:39', NULL, NULL, '2025-07-04 15:40:27'),
(219, 226, 3, 1, '2025-07-04 11:39:39', NULL, NULL, '2025-07-04 15:40:27'),
(220, 227, 3, 1, '2025-07-04 11:39:39', NULL, NULL, '2025-07-04 15:40:27'),
(221, 228, 3, 1, '2025-07-04 11:39:39', NULL, NULL, '2025-07-04 15:40:27'),
(222, 229, 3, 1, '2025-07-04 11:39:39', NULL, NULL, '2025-07-04 15:40:27'),
(223, 230, 3, 1, '2025-07-04 11:39:39', NULL, NULL, '2025-07-04 15:40:27'),
(224, 231, 3, 1, '2025-07-04 11:39:40', NULL, NULL, '2025-07-04 15:40:27'),
(225, 232, 3, 1, '2025-07-04 11:39:40', NULL, NULL, '2025-07-04 15:40:27'),
(226, 233, 3, 1, '2025-07-04 11:39:40', NULL, NULL, '2025-07-04 15:40:27'),
(227, 234, 3, 1, '2025-07-04 11:39:40', NULL, NULL, '2025-07-04 15:40:27'),
(228, 235, 3, 1, '2025-07-04 11:39:40', NULL, NULL, '2025-07-04 15:40:27'),
(229, 236, 3, 1, '2025-07-04 11:39:40', NULL, NULL, '2025-07-04 15:40:27'),
(230, 237, 3, 1, '2025-07-04 11:39:40', NULL, NULL, '2025-07-04 15:40:27'),
(231, 238, 3, 1, '2025-07-04 11:39:40', NULL, NULL, '2025-07-04 15:40:27'),
(232, 239, 3, 1, '2025-07-04 11:39:40', NULL, NULL, '2025-07-04 15:40:27'),
(233, 240, 3, 1, '2025-07-04 11:39:40', NULL, NULL, '2025-07-04 15:40:27'),
(234, 241, 3, 1, '2025-07-04 11:39:40', NULL, NULL, '2025-07-04 15:40:27'),
(235, 242, 3, 1, '2025-07-04 11:39:40', NULL, NULL, '2025-07-04 15:40:27'),
(236, 243, 3, 1, '2025-07-04 11:39:40', NULL, NULL, '2025-07-04 15:40:27'),
(237, 244, 3, 1, '2025-07-04 11:39:40', NULL, NULL, '2025-07-04 15:40:27'),
(238, 245, 3, 1, '2025-07-04 11:39:40', NULL, NULL, '2025-07-04 15:40:27'),
(239, 246, 3, 1, '2025-07-04 11:39:40', NULL, NULL, '2025-07-04 15:40:27'),
(240, 247, 3, 1, '2025-07-04 11:39:40', NULL, NULL, '2025-07-04 15:40:27'),
(241, 248, 3, 1, '2025-07-04 11:39:40', NULL, NULL, '2025-07-04 15:40:27'),
(242, 249, 3, 1, '2025-07-04 11:39:40', NULL, NULL, '2025-07-04 15:40:27'),
(243, 250, 3, 1, '2025-07-04 11:39:40', NULL, NULL, '2025-07-04 15:40:27'),
(244, 251, 3, 1, '2025-07-04 11:39:40', NULL, NULL, '2025-07-04 15:40:27'),
(245, 252, 3, 1, '2025-07-04 11:39:40', NULL, NULL, '2025-07-04 15:40:27'),
(246, 253, 3, 1, '2025-07-04 11:39:40', NULL, NULL, '2025-07-04 15:40:27'),
(247, 254, 3, 1, '2025-07-04 11:39:40', NULL, NULL, '2025-07-04 15:40:27'),
(248, 255, 3, 1, '2025-07-04 11:39:40', NULL, NULL, '2025-07-04 15:40:27'),
(249, 256, 3, 1, '2025-07-04 11:39:40', NULL, NULL, '2025-07-04 15:40:27'),
(250, 257, 3, 1, '2025-07-04 11:39:40', NULL, NULL, '2025-07-04 15:40:27'),
(251, 258, 3, 1, '2025-07-04 11:39:40', NULL, NULL, '2025-07-04 15:40:27'),
(252, 259, 3, 1, '2025-07-04 11:39:40', NULL, NULL, '2025-07-04 15:40:27'),
(253, 260, 3, 1, '2025-07-04 11:39:40', NULL, NULL, '2025-07-04 15:40:27'),
(254, 261, 3, 1, '2025-07-04 11:39:40', NULL, NULL, '2025-07-04 15:40:27'),
(255, 262, 3, 1, '2025-07-04 11:39:40', NULL, NULL, '2025-07-04 15:40:27'),
(256, 263, 3, 1, '2025-07-04 11:39:40', NULL, NULL, '2025-07-04 15:40:27'),
(257, 264, 3, 1, '2025-07-04 11:39:40', NULL, NULL, '2025-07-04 15:40:27'),
(258, 265, 3, 1, '2025-07-04 11:39:40', NULL, NULL, '2025-07-04 15:40:27'),
(259, 266, 3, 1, '2025-07-04 11:39:40', NULL, NULL, '2025-07-04 15:40:27'),
(260, 267, 3, 1, '2025-07-04 11:39:40', NULL, NULL, '2025-07-04 15:40:27'),
(261, 268, 3, 1, '2025-07-04 11:39:40', NULL, NULL, '2025-07-04 15:40:27'),
(262, 269, 3, 1, '2025-07-04 11:39:40', NULL, NULL, '2025-07-04 15:40:27'),
(263, 270, 3, 1, '2025-07-04 11:39:40', NULL, NULL, '2025-07-04 15:40:27'),
(264, 271, 3, 1, '2025-07-04 11:39:40', NULL, NULL, '2025-07-04 15:40:27'),
(265, 272, 3, 1, '2025-07-04 11:39:40', NULL, NULL, '2025-07-04 15:40:27'),
(266, 273, 3, 1, '2025-07-04 11:39:40', NULL, NULL, '2025-07-04 15:40:27'),
(267, 274, 3, 1, '2025-07-04 11:39:40', NULL, NULL, '2025-07-04 15:40:27'),
(268, 275, 3, 1, '2025-07-04 11:39:40', NULL, NULL, '2025-07-04 15:40:27'),
(269, 276, 3, 1, '2025-07-04 11:39:40', NULL, NULL, '2025-07-04 15:40:27'),
(270, 277, 3, 1, '2025-07-04 11:39:40', NULL, NULL, '2025-07-04 15:40:27'),
(271, 278, 3, 1, '2025-07-04 11:39:40', NULL, NULL, '2025-07-04 15:40:27'),
(272, 279, 3, 1, '2025-07-04 11:39:40', NULL, NULL, '2025-07-04 15:40:27'),
(273, 280, 3, 1, '2025-07-04 11:39:40', NULL, NULL, '2025-07-04 15:40:27'),
(274, 281, 3, 1, '2025-07-04 11:39:40', NULL, NULL, '2025-07-04 15:40:27'),
(275, 282, 3, 1, '2025-07-04 11:39:40', NULL, NULL, '2025-07-04 15:40:27'),
(276, 283, 3, 1, '2025-07-04 11:39:40', NULL, NULL, '2025-07-04 15:40:27'),
(277, 284, 3, 1, '2025-07-04 11:39:40', NULL, NULL, '2025-07-04 15:40:27'),
(278, 285, 3, 1, '2025-07-04 11:39:40', NULL, NULL, '2025-07-04 15:40:27'),
(279, 286, 3, 1, '2025-07-04 11:39:40', NULL, NULL, '2025-07-04 15:40:27'),
(280, 287, 3, 1, '2025-07-04 11:39:40', NULL, NULL, '2025-07-04 15:40:27'),
(281, 288, 3, 1, '2025-07-04 11:39:40', NULL, NULL, '2025-07-04 15:40:27'),
(282, 289, 3, 1, '2025-07-04 11:39:40', NULL, NULL, '2025-07-04 15:40:27'),
(283, 290, 3, 1, '2025-07-04 11:39:40', NULL, NULL, '2025-07-04 15:40:27'),
(284, 291, 3, 1, '2025-07-04 11:39:40', NULL, NULL, '2025-07-04 15:40:27'),
(285, 292, 3, 1, '2025-07-04 11:39:40', NULL, NULL, '2025-07-04 15:40:27'),
(286, 293, 3, 1, '2025-07-04 11:39:40', NULL, NULL, '2025-07-04 15:40:27'),
(287, 294, 3, 1, '2025-07-04 11:39:40', NULL, NULL, '2025-07-04 15:40:27'),
(288, 295, 3, 1, '2025-07-04 11:39:40', NULL, NULL, '2025-07-04 15:40:27'),
(289, 296, 3, 1, '2025-07-04 11:39:40', NULL, NULL, '2025-07-04 15:40:27'),
(290, 297, 3, 1, '2025-07-04 11:39:40', NULL, NULL, '2025-07-04 15:40:27'),
(291, 298, 3, 1, '2025-07-04 11:39:40', NULL, NULL, '2025-07-04 15:40:27'),
(292, 299, 3, 1, '2025-07-04 11:39:40', NULL, NULL, '2025-07-04 15:40:27'),
(293, 300, 3, 1, '2025-07-04 11:39:40', NULL, NULL, '2025-07-04 15:40:27'),
(294, 301, 3, 1, '2025-07-04 11:39:40', NULL, NULL, '2025-07-04 15:40:27'),
(295, 302, 3, 1, '2025-07-04 11:39:40', NULL, NULL, '2025-07-04 15:40:27'),
(296, 303, 3, 1, '2025-07-04 11:39:40', NULL, NULL, '2025-07-04 15:40:27'),
(297, 304, 3, 1, '2025-07-04 11:39:40', NULL, NULL, '2025-07-04 15:40:27'),
(298, 305, 3, 1, '2025-07-04 11:39:40', NULL, NULL, '2025-07-04 15:40:27'),
(299, 306, 3, 1, '2025-07-04 11:39:40', NULL, NULL, '2025-07-04 15:40:27'),
(300, 307, 3, 1, '2025-07-04 11:39:40', NULL, NULL, '2025-07-04 15:40:27'),
(301, 308, 3, 1, '2025-07-04 11:39:40', NULL, NULL, '2025-07-04 15:40:27'),
(302, 309, 3, 1, '2025-07-04 11:39:40', NULL, NULL, '2025-07-04 15:40:27'),
(303, 310, 3, 1, '2025-07-04 11:39:40', NULL, NULL, '2025-07-04 15:40:27'),
(304, 311, 3, 1, '2025-07-04 11:39:40', NULL, NULL, '2025-07-04 15:40:27'),
(305, 312, 3, 1, '2025-07-04 11:39:40', NULL, NULL, '2025-07-04 15:40:27'),
(306, 313, 3, 1, '2025-07-04 11:39:40', NULL, NULL, '2025-07-04 15:40:27'),
(307, 314, 3, 1, '2025-07-04 11:39:40', NULL, NULL, '2025-07-04 15:40:27'),
(308, 315, 3, 1, '2025-07-04 11:39:40', NULL, NULL, '2025-07-04 15:40:27'),
(309, 316, 3, 1, '2025-07-04 11:39:40', NULL, NULL, '2025-07-04 15:40:27'),
(310, 317, 3, 1, '2025-07-04 11:39:40', NULL, NULL, '2025-07-04 15:40:27'),
(311, 318, 3, 1, '2025-07-04 11:39:40', NULL, NULL, '2025-07-04 15:40:27'),
(312, 319, 3, 1, '2025-07-04 11:39:40', NULL, NULL, '2025-07-04 15:40:27'),
(313, 320, 3, 1, '2025-07-04 11:39:40', NULL, NULL, '2025-07-04 15:40:27'),
(314, 321, 3, 1, '2025-07-04 11:39:40', NULL, NULL, '2025-07-04 15:40:27'),
(315, 322, 3, 1, '2025-07-04 11:39:40', NULL, NULL, '2025-07-04 15:40:27'),
(316, 323, 3, 1, '2025-07-04 11:39:40', NULL, NULL, '2025-07-04 15:40:27'),
(317, 324, 3, 1, '2025-07-04 11:39:40', NULL, NULL, '2025-07-04 15:40:27'),
(318, 325, 3, 1, '2025-07-04 11:39:40', NULL, NULL, '2025-07-04 15:40:27'),
(319, 326, 3, 1, '2025-07-04 11:39:40', NULL, NULL, '2025-07-04 15:40:27'),
(320, 327, 3, 1, '2025-07-04 11:39:40', NULL, NULL, '2025-07-04 15:40:27'),
(321, 328, 3, 1, '2025-07-04 11:39:40', NULL, NULL, '2025-07-04 15:40:27'),
(322, 329, 3, 1, '2025-07-04 11:39:40', NULL, NULL, '2025-07-04 15:40:27'),
(323, 330, 3, 1, '2025-07-04 11:39:40', NULL, NULL, '2025-07-04 15:40:27'),
(324, 331, 3, 1, '2025-07-04 11:39:40', NULL, NULL, '2025-07-04 15:40:27'),
(325, 332, 3, 1, '2025-07-04 11:39:40', NULL, NULL, '2025-07-04 15:40:27'),
(326, 333, 3, 1, '2025-07-04 11:39:40', NULL, NULL, '2025-07-04 15:40:27'),
(327, 334, 3, 1, '2025-07-04 11:39:40', NULL, NULL, '2025-07-04 15:40:27'),
(328, 335, 3, 1, '2025-07-04 11:39:40', NULL, NULL, '2025-07-04 15:40:27'),
(329, 336, 3, 1, '2025-07-04 11:39:40', NULL, NULL, '2025-07-04 15:40:27'),
(330, 337, 3, 1, '2025-07-04 11:39:40', NULL, NULL, '2025-07-04 15:40:27'),
(331, 338, 3, 1, '2025-07-04 11:39:40', NULL, NULL, '2025-07-04 15:40:27'),
(332, 339, 3, 1, '2025-07-04 11:39:40', NULL, NULL, '2025-07-04 15:40:27'),
(333, 340, 3, 1, '2025-07-04 11:39:40', NULL, NULL, '2025-07-04 15:40:27'),
(334, 341, 3, 1, '2025-07-04 11:39:40', NULL, NULL, '2025-07-04 15:40:27'),
(335, 342, 3, 1, '2025-07-04 11:39:40', NULL, NULL, '2025-07-04 15:40:27'),
(336, 343, 3, 1, '2025-07-04 11:39:40', NULL, NULL, '2025-07-04 15:40:27'),
(337, 344, 3, 1, '2025-07-04 11:39:40', NULL, NULL, '2025-07-04 15:40:27'),
(338, 345, 3, 1, '2025-07-04 11:39:40', NULL, NULL, '2025-07-04 15:40:27'),
(339, 346, 3, 1, '2025-07-04 11:39:40', NULL, NULL, '2025-07-04 15:40:27'),
(340, 347, 3, 1, '2025-07-04 11:39:40', NULL, NULL, '2025-07-04 15:40:27'),
(341, 348, 3, 1, '2025-07-04 11:39:40', NULL, NULL, '2025-07-04 15:40:27'),
(342, 349, 3, 1, '2025-07-04 11:39:40', NULL, NULL, '2025-07-04 15:40:27'),
(343, 350, 3, 1, '2025-07-04 11:39:40', NULL, NULL, '2025-07-04 15:40:27'),
(344, 351, 3, 1, '2025-07-04 11:39:40', NULL, NULL, '2025-07-04 15:40:27'),
(345, 352, 3, 1, '2025-07-04 11:39:40', NULL, NULL, '2025-07-04 15:40:27'),
(346, 353, 3, 1, '2025-07-04 11:39:40', NULL, NULL, '2025-07-04 15:40:27'),
(347, 354, 3, 1, '2025-07-04 11:39:40', NULL, NULL, '2025-07-04 15:40:27'),
(348, 355, 3, 1, '2025-07-04 11:39:40', NULL, NULL, '2025-07-04 15:40:27'),
(349, 356, 3, 1, '2025-07-04 11:39:40', NULL, NULL, '2025-07-04 15:40:27'),
(350, 357, 3, 1, '2025-07-04 11:39:40', NULL, NULL, '2025-07-04 15:40:27'),
(351, 358, 3, 1, '2025-07-04 11:39:40', NULL, NULL, '2025-07-04 15:40:27'),
(352, 359, 3, 1, '2025-07-04 11:39:40', NULL, NULL, '2025-07-04 15:40:27'),
(353, 360, 3, 1, '2025-07-04 11:39:40', NULL, NULL, '2025-07-04 15:40:27'),
(359, 366, 2, 1, '2025-07-08 14:14:17', NULL, NULL, '2025-07-08 14:16:44'),
(358, 365, 3, 1, '2025-07-04 18:25:46', NULL, NULL, '2025-07-08 14:16:44'),
(357, 364, 2, 1, '2025-07-04 18:25:46', NULL, NULL, '2025-07-08 14:16:44'),
(356, 363, 3, 1, '2025-07-04 15:43:23', NULL, NULL, '2025-07-08 14:16:44'),
(355, 362, 3, 1, '2025-07-04 15:41:07', NULL, NULL, '2025-07-08 14:16:44'),
(354, 361, 2, 1, '2025-07-04 15:41:07', NULL, NULL, '2025-07-08 14:16:44'),
(688, 695, 3, 1, '2025-07-08 15:07:57', NULL, NULL, '2025-08-28 17:04:19'),
(687, 694, 3, 1, '2025-07-08 15:07:57', NULL, NULL, '2025-08-28 17:04:19'),
(686, 693, 3, 1, '2025-07-08 15:07:57', NULL, NULL, '2025-08-28 17:04:19'),
(685, 692, 3, 1, '2025-07-08 15:07:57', NULL, NULL, '2025-08-28 17:04:19'),
(684, 691, 3, 1, '2025-07-08 15:07:57', NULL, NULL, '2025-08-28 17:04:19'),
(683, 690, 3, 1, '2025-07-08 15:07:57', NULL, NULL, '2025-08-28 17:04:19'),
(682, 689, 3, 1, '2025-07-08 15:07:57', NULL, NULL, '2025-08-28 17:04:19'),
(681, 688, 3, 1, '2025-07-08 15:07:57', NULL, NULL, '2025-08-28 17:04:19'),
(680, 687, 3, 1, '2025-07-08 15:07:57', NULL, NULL, '2025-08-28 17:04:19'),
(679, 686, 3, 1, '2025-07-08 15:07:57', NULL, NULL, '2025-08-28 17:04:19'),
(678, 685, 3, 1, '2025-07-08 15:07:57', NULL, NULL, '2025-08-28 17:04:19'),
(677, 684, 3, 1, '2025-07-08 15:07:57', NULL, NULL, '2025-08-28 17:04:19'),
(676, 683, 3, 1, '2025-07-08 15:07:57', NULL, NULL, '2025-08-28 17:04:19'),
(675, 682, 3, 1, '2025-07-08 15:07:57', NULL, NULL, '2025-08-28 17:04:19'),
(674, 681, 3, 1, '2025-07-08 15:07:57', NULL, NULL, '2025-08-28 17:04:19'),
(673, 680, 3, 1, '2025-07-08 15:07:57', NULL, NULL, '2025-08-28 17:04:19'),
(672, 679, 3, 1, '2025-07-08 15:07:57', NULL, NULL, '2025-08-28 17:04:19'),
(671, 678, 3, 1, '2025-07-08 15:07:57', NULL, NULL, '2025-08-28 17:04:19'),
(670, 677, 3, 1, '2025-07-08 15:07:57', NULL, NULL, '2025-08-28 17:04:19'),
(669, 676, 3, 1, '2025-07-08 15:07:57', NULL, NULL, '2025-08-28 17:04:19'),
(668, 675, 3, 1, '2025-07-08 15:07:57', NULL, NULL, '2025-08-28 17:04:19'),
(667, 674, 3, 1, '2025-07-08 15:07:57', NULL, NULL, '2025-08-28 17:04:19'),
(666, 673, 3, 1, '2025-07-08 15:07:57', NULL, NULL, '2025-08-28 17:04:19'),
(665, 672, 3, 1, '2025-07-08 15:07:57', NULL, NULL, '2025-08-28 17:04:19'),
(664, 671, 3, 1, '2025-07-08 15:07:57', NULL, NULL, '2025-08-28 17:04:19'),
(663, 670, 3, 1, '2025-07-08 15:07:57', NULL, NULL, '2025-08-28 17:04:19'),
(662, 669, 3, 1, '2025-07-08 15:07:57', NULL, NULL, '2025-08-28 17:04:19'),
(661, 668, 3, 1, '2025-07-08 15:07:57', NULL, NULL, '2025-08-28 17:04:19'),
(660, 667, 3, 1, '2025-07-08 15:07:57', NULL, NULL, '2025-08-28 17:04:19'),
(659, 666, 3, 1, '2025-07-08 15:07:57', NULL, NULL, '2025-08-28 17:04:19'),
(658, 665, 3, 1, '2025-07-08 15:07:57', NULL, NULL, '2025-08-28 17:04:19'),
(657, 664, 3, 1, '2025-07-08 15:07:57', NULL, NULL, '2025-08-28 17:04:19'),
(656, 663, 3, 1, '2025-07-08 15:07:57', NULL, NULL, '2025-08-28 17:04:19'),
(655, 662, 3, 1, '2025-07-08 15:07:57', NULL, NULL, '2025-08-28 17:04:19'),
(654, 661, 3, 1, '2025-07-08 15:07:57', NULL, NULL, '2025-08-28 17:04:19'),
(653, 660, 3, 1, '2025-07-08 15:07:57', NULL, NULL, '2025-08-28 17:04:19'),
(652, 659, 3, 1, '2025-07-08 15:07:57', NULL, NULL, '2025-08-28 17:04:19'),
(651, 658, 3, 1, '2025-07-08 15:07:57', NULL, NULL, '2025-08-28 17:04:19'),
(650, 657, 3, 1, '2025-07-08 15:07:57', NULL, NULL, '2025-08-28 17:04:19'),
(649, 656, 3, 1, '2025-07-08 15:07:57', NULL, NULL, '2025-08-28 17:04:19'),
(648, 655, 3, 1, '2025-07-08 15:07:57', NULL, NULL, '2025-08-28 17:04:19'),
(647, 654, 3, 1, '2025-07-08 15:07:57', NULL, NULL, '2025-08-28 17:04:19'),
(646, 653, 3, 1, '2025-07-08 15:07:57', NULL, NULL, '2025-08-28 17:04:19'),
(645, 652, 3, 1, '2025-07-08 15:07:57', NULL, NULL, '2025-08-28 17:04:19'),
(644, 651, 3, 1, '2025-07-08 15:07:57', NULL, NULL, '2025-08-28 17:04:19'),
(643, 650, 3, 1, '2025-07-08 15:07:57', NULL, NULL, '2025-08-28 17:04:19'),
(642, 649, 3, 1, '2025-07-08 15:07:57', NULL, NULL, '2025-08-28 17:04:19'),
(641, 648, 3, 1, '2025-07-08 15:07:57', NULL, NULL, '2025-08-28 17:04:19'),
(640, 647, 3, 1, '2025-07-08 15:07:57', NULL, NULL, '2025-08-28 17:04:19'),
(639, 646, 3, 1, '2025-07-08 15:07:57', NULL, NULL, '2025-08-28 17:04:19'),
(638, 645, 3, 1, '2025-07-08 15:07:57', NULL, NULL, '2025-08-28 17:04:19'),
(637, 644, 3, 1, '2025-07-08 15:07:57', NULL, NULL, '2025-08-28 17:04:19'),
(636, 643, 3, 1, '2025-07-08 15:07:57', NULL, NULL, '2025-08-28 17:04:19'),
(635, 642, 3, 1, '2025-07-08 15:07:57', NULL, NULL, '2025-08-28 17:04:19'),
(634, 641, 3, 1, '2025-07-08 15:07:57', NULL, NULL, '2025-08-28 17:04:19'),
(633, 640, 3, 1, '2025-07-08 15:07:57', NULL, NULL, '2025-08-28 17:04:19'),
(632, 639, 3, 1, '2025-07-08 15:07:57', NULL, NULL, '2025-08-28 17:04:19'),
(631, 638, 3, 1, '2025-07-08 15:07:57', NULL, NULL, '2025-08-28 17:04:19'),
(630, 637, 3, 1, '2025-07-08 15:07:57', NULL, NULL, '2025-08-28 17:04:19'),
(629, 636, 3, 1, '2025-07-08 15:07:57', NULL, NULL, '2025-08-28 17:04:19'),
(628, 635, 3, 1, '2025-07-08 15:07:57', NULL, NULL, '2025-08-28 17:04:19'),
(627, 634, 3, 1, '2025-07-08 15:07:57', NULL, NULL, '2025-08-28 17:04:19'),
(626, 633, 3, 1, '2025-07-08 15:07:57', NULL, NULL, '2025-08-28 17:04:19'),
(625, 632, 3, 1, '2025-07-08 15:07:57', NULL, NULL, '2025-08-28 17:04:19'),
(624, 631, 3, 1, '2025-07-08 15:07:57', NULL, NULL, '2025-08-28 17:04:19'),
(623, 630, 3, 1, '2025-07-08 15:07:57', NULL, NULL, '2025-08-28 17:04:19'),
(622, 629, 3, 1, '2025-07-08 15:07:57', NULL, NULL, '2025-08-28 17:04:19'),
(621, 628, 3, 1, '2025-07-08 15:07:57', NULL, NULL, '2025-08-28 17:04:19'),
(620, 627, 3, 1, '2025-07-08 15:07:57', NULL, NULL, '2025-08-28 17:04:19'),
(619, 626, 3, 1, '2025-07-08 15:07:57', NULL, NULL, '2025-08-28 17:04:19'),
(618, 625, 3, 1, '2025-07-08 15:07:57', NULL, NULL, '2025-08-28 17:04:19'),
(617, 624, 3, 1, '2025-07-08 15:07:57', NULL, NULL, '2025-08-28 17:04:19'),
(616, 623, 3, 1, '2025-07-08 15:07:57', NULL, NULL, '2025-08-28 17:04:19'),
(615, 622, 3, 1, '2025-07-08 15:07:57', NULL, NULL, '2025-08-28 17:04:19'),
(614, 621, 3, 1, '2025-07-08 15:07:57', NULL, NULL, '2025-08-28 17:04:19'),
(613, 620, 3, 1, '2025-07-08 15:07:57', NULL, NULL, '2025-08-28 17:04:19'),
(612, 619, 3, 1, '2025-07-08 15:07:57', NULL, NULL, '2025-08-28 17:04:19'),
(611, 618, 3, 1, '2025-07-08 15:07:57', NULL, NULL, '2025-08-28 17:04:19'),
(610, 617, 3, 1, '2025-07-08 15:07:57', NULL, NULL, '2025-08-28 17:04:19'),
(609, 616, 3, 1, '2025-07-08 15:07:57', NULL, NULL, '2025-08-28 17:04:19'),
(608, 615, 3, 1, '2025-07-08 15:07:57', NULL, NULL, '2025-08-28 17:04:19'),
(607, 614, 3, 1, '2025-07-08 15:07:57', NULL, NULL, '2025-08-28 17:04:19'),
(606, 613, 3, 1, '2025-07-08 15:07:57', NULL, NULL, '2025-08-28 17:04:19'),
(605, 612, 3, 1, '2025-07-08 15:07:57', NULL, NULL, '2025-08-28 17:04:19'),
(604, 611, 3, 1, '2025-07-08 15:07:57', NULL, NULL, '2025-08-28 17:04:19'),
(603, 610, 3, 1, '2025-07-08 15:07:57', NULL, NULL, '2025-08-28 17:04:19'),
(602, 609, 3, 1, '2025-07-08 15:07:57', NULL, NULL, '2025-08-28 17:04:19'),
(601, 608, 3, 1, '2025-07-08 15:07:57', NULL, NULL, '2025-08-28 17:04:19'),
(600, 607, 3, 1, '2025-07-08 15:07:57', NULL, NULL, '2025-08-28 17:04:19'),
(599, 606, 3, 1, '2025-07-08 15:07:57', NULL, NULL, '2025-08-28 17:04:19'),
(598, 605, 3, 1, '2025-07-08 15:07:57', NULL, NULL, '2025-08-28 17:04:19'),
(597, 604, 3, 1, '2025-07-08 15:07:57', NULL, NULL, '2025-08-28 17:04:19'),
(596, 603, 3, 1, '2025-07-08 15:07:57', NULL, NULL, '2025-08-28 17:04:19'),
(595, 602, 3, 1, '2025-07-08 15:07:57', NULL, NULL, '2025-08-28 17:04:19'),
(594, 601, 3, 1, '2025-07-08 15:07:57', NULL, NULL, '2025-08-28 17:04:19'),
(593, 600, 3, 1, '2025-07-08 15:07:57', NULL, NULL, '2025-08-28 17:04:19'),
(592, 599, 3, 1, '2025-07-08 15:07:57', NULL, NULL, '2025-08-28 17:04:19'),
(591, 598, 3, 1, '2025-07-08 15:07:57', NULL, NULL, '2025-08-28 17:04:19'),
(590, 597, 3, 1, '2025-07-08 15:07:57', NULL, NULL, '2025-08-28 17:04:19'),
(589, 596, 3, 1, '2025-07-08 15:07:57', NULL, NULL, '2025-08-28 17:04:19'),
(588, 595, 3, 1, '2025-07-08 15:07:57', NULL, NULL, '2025-08-28 17:04:19'),
(587, 594, 3, 1, '2025-07-08 15:07:57', NULL, NULL, '2025-08-28 17:04:19'),
(586, 593, 3, 1, '2025-07-08 15:07:57', NULL, NULL, '2025-08-28 17:04:19'),
(585, 592, 3, 1, '2025-07-08 15:07:57', NULL, NULL, '2025-08-28 17:04:19'),
(584, 591, 3, 1, '2025-07-08 15:07:57', NULL, NULL, '2025-08-28 17:04:19'),
(583, 590, 3, 1, '2025-07-08 15:07:57', NULL, NULL, '2025-08-28 17:04:19'),
(582, 589, 3, 1, '2025-07-08 15:07:57', NULL, NULL, '2025-08-28 17:04:19'),
(581, 588, 3, 1, '2025-07-08 15:07:57', NULL, NULL, '2025-08-28 17:04:19'),
(580, 587, 3, 1, '2025-07-08 15:07:57', NULL, NULL, '2025-08-28 17:04:19'),
(579, 586, 3, 1, '2025-07-08 15:07:57', NULL, NULL, '2025-08-28 17:04:19'),
(578, 585, 3, 1, '2025-07-08 15:07:57', NULL, NULL, '2025-08-28 17:04:19'),
(577, 584, 3, 1, '2025-07-08 15:07:57', NULL, NULL, '2025-08-28 17:04:19'),
(576, 583, 3, 1, '2025-07-08 15:07:57', NULL, NULL, '2025-08-28 17:04:19'),
(575, 582, 3, 1, '2025-07-08 15:07:57', NULL, NULL, '2025-08-28 17:04:19'),
(574, 581, 3, 1, '2025-07-08 15:07:57', NULL, NULL, '2025-08-28 17:04:19'),
(573, 580, 3, 1, '2025-07-08 15:07:57', NULL, NULL, '2025-08-28 17:04:19'),
(572, 579, 3, 1, '2025-07-08 15:07:57', NULL, NULL, '2025-08-28 17:04:19'),
(571, 578, 3, 1, '2025-07-08 15:07:57', NULL, NULL, '2025-08-28 17:04:19'),
(570, 577, 3, 1, '2025-07-08 15:07:57', NULL, NULL, '2025-08-28 17:04:19'),
(569, 576, 3, 1, '2025-07-08 15:07:57', NULL, NULL, '2025-08-28 17:04:19'),
(568, 575, 3, 1, '2025-07-08 15:07:57', NULL, NULL, '2025-08-28 17:04:19'),
(567, 574, 3, 1, '2025-07-08 15:07:57', NULL, NULL, '2025-08-28 17:04:19'),
(566, 573, 3, 1, '2025-07-08 15:07:57', NULL, NULL, '2025-08-28 17:04:19'),
(565, 572, 3, 1, '2025-07-08 15:07:57', NULL, NULL, '2025-08-28 17:04:19'),
(564, 571, 3, 1, '2025-07-08 15:07:57', NULL, NULL, '2025-08-28 17:04:19'),
(563, 570, 3, 1, '2025-07-08 15:07:57', NULL, NULL, '2025-08-28 17:04:19'),
(562, 569, 3, 1, '2025-07-08 15:07:57', NULL, NULL, '2025-08-28 17:04:19'),
(561, 568, 3, 1, '2025-07-08 15:07:57', NULL, NULL, '2025-08-28 17:04:19'),
(560, 567, 3, 1, '2025-07-08 15:07:57', NULL, NULL, '2025-08-28 17:04:19'),
(559, 566, 3, 1, '2025-07-08 15:07:57', NULL, NULL, '2025-08-28 17:04:19'),
(558, 565, 3, 1, '2025-07-08 15:07:57', NULL, NULL, '2025-08-28 17:04:19'),
(557, 564, 3, 1, '2025-07-08 15:07:57', NULL, NULL, '2025-08-28 17:04:19'),
(556, 563, 3, 1, '2025-07-08 15:07:57', NULL, NULL, '2025-08-28 17:04:19'),
(555, 562, 3, 1, '2025-07-08 15:07:57', NULL, NULL, '2025-08-28 17:04:19'),
(554, 561, 3, 1, '2025-07-08 15:07:57', NULL, NULL, '2025-08-28 17:04:19'),
(553, 560, 3, 1, '2025-07-08 15:07:57', NULL, NULL, '2025-08-28 17:04:19'),
(552, 559, 3, 1, '2025-07-08 15:07:57', NULL, NULL, '2025-08-28 17:04:19'),
(551, 558, 3, 1, '2025-07-08 15:07:57', NULL, NULL, '2025-08-28 17:04:19'),
(550, 557, 3, 1, '2025-07-08 15:07:57', NULL, NULL, '2025-08-28 17:04:19'),
(549, 556, 3, 1, '2025-07-08 15:07:57', NULL, NULL, '2025-08-28 17:04:19'),
(548, 555, 3, 1, '2025-07-08 15:07:57', NULL, NULL, '2025-08-28 17:04:19'),
(547, 554, 3, 1, '2025-07-08 15:07:57', NULL, NULL, '2025-08-28 17:04:19'),
(546, 553, 3, 1, '2025-07-08 15:07:57', NULL, NULL, '2025-08-28 17:04:19'),
(545, 552, 3, 1, '2025-07-08 15:07:57', NULL, NULL, '2025-08-28 17:04:19'),
(544, 551, 3, 1, '2025-07-08 15:07:57', NULL, NULL, '2025-08-28 17:04:19'),
(543, 550, 3, 1, '2025-07-08 15:07:57', NULL, NULL, '2025-08-28 17:04:19'),
(542, 549, 3, 1, '2025-07-08 15:07:57', NULL, NULL, '2025-08-28 17:04:19'),
(541, 548, 3, 1, '2025-07-08 15:07:57', NULL, NULL, '2025-08-28 17:04:19'),
(540, 547, 3, 1, '2025-07-08 15:07:57', NULL, NULL, '2025-08-28 17:04:19'),
(539, 546, 3, 1, '2025-07-08 15:07:57', NULL, NULL, '2025-08-28 17:04:19'),
(538, 545, 3, 1, '2025-07-08 15:07:57', NULL, NULL, '2025-08-28 17:04:19'),
(537, 544, 3, 1, '2025-07-08 15:07:57', NULL, NULL, '2025-08-28 17:04:19'),
(536, 543, 3, 1, '2025-07-08 15:07:57', NULL, NULL, '2025-08-28 17:04:19'),
(535, 542, 3, 1, '2025-07-08 15:07:57', NULL, NULL, '2025-08-28 17:04:19'),
(534, 541, 3, 1, '2025-07-08 15:07:57', NULL, NULL, '2025-08-28 17:04:19'),
(533, 540, 3, 1, '2025-07-08 15:07:57', NULL, NULL, '2025-08-28 17:04:19'),
(532, 539, 3, 1, '2025-07-08 15:07:57', NULL, NULL, '2025-08-28 17:04:19'),
(531, 538, 3, 1, '2025-07-08 15:07:57', NULL, NULL, '2025-08-28 17:04:19'),
(530, 537, 3, 1, '2025-07-08 15:07:57', NULL, NULL, '2025-08-28 17:04:19'),
(529, 536, 3, 1, '2025-07-08 15:07:57', NULL, NULL, '2025-08-28 17:04:19'),
(528, 535, 3, 1, '2025-07-08 15:07:57', NULL, NULL, '2025-08-28 17:04:19'),
(527, 534, 3, 1, '2025-07-08 15:07:57', NULL, NULL, '2025-08-28 17:04:19'),
(526, 533, 3, 1, '2025-07-08 15:07:57', NULL, NULL, '2025-08-28 17:04:19'),
(525, 532, 3, 1, '2025-07-08 15:07:57', NULL, NULL, '2025-08-28 17:04:19'),
(524, 531, 3, 1, '2025-07-08 15:07:57', NULL, NULL, '2025-08-28 17:04:19'),
(523, 530, 3, 1, '2025-07-08 15:07:57', NULL, NULL, '2025-08-28 17:04:19'),
(522, 529, 3, 1, '2025-07-08 15:07:56', NULL, NULL, '2025-08-28 17:04:19'),
(521, 528, 3, 1, '2025-07-08 15:07:56', NULL, NULL, '2025-08-28 17:04:19'),
(520, 527, 3, 1, '2025-07-08 15:07:56', NULL, NULL, '2025-08-28 17:04:19'),
(519, 526, 3, 1, '2025-07-08 15:07:56', NULL, NULL, '2025-08-28 17:04:19'),
(518, 525, 3, 1, '2025-07-08 15:07:56', NULL, NULL, '2025-08-28 17:04:19'),
(517, 524, 3, 1, '2025-07-08 15:07:56', NULL, NULL, '2025-08-28 17:04:19'),
(516, 523, 3, 1, '2025-07-08 15:07:56', NULL, NULL, '2025-08-28 17:04:19'),
(515, 522, 3, 1, '2025-07-08 15:07:56', NULL, NULL, '2025-08-28 17:04:19'),
(514, 521, 3, 1, '2025-07-08 15:07:56', NULL, NULL, '2025-08-28 17:04:19'),
(513, 520, 3, 1, '2025-07-08 15:07:56', NULL, NULL, '2025-08-28 17:04:19'),
(512, 519, 3, 1, '2025-07-08 15:07:56', NULL, NULL, '2025-08-28 17:04:19'),
(511, 518, 3, 1, '2025-07-08 15:07:56', NULL, NULL, '2025-08-28 17:04:19'),
(510, 517, 3, 1, '2025-07-08 15:07:56', NULL, NULL, '2025-08-28 17:04:19'),
(509, 516, 3, 1, '2025-07-08 15:07:56', NULL, NULL, '2025-08-28 17:04:19'),
(508, 515, 3, 1, '2025-07-08 15:07:56', NULL, NULL, '2025-08-28 17:04:19'),
(507, 514, 3, 1, '2025-07-08 15:07:56', NULL, NULL, '2025-08-28 17:04:19'),
(506, 513, 3, 1, '2025-07-08 15:07:56', NULL, NULL, '2025-08-28 17:04:19'),
(505, 512, 3, 1, '2025-07-08 15:07:56', NULL, NULL, '2025-08-28 17:04:19'),
(504, 511, 3, 1, '2025-07-08 15:07:56', NULL, NULL, '2025-08-28 17:04:19'),
(503, 510, 3, 1, '2025-07-08 15:07:56', NULL, NULL, '2025-08-28 17:04:19'),
(502, 509, 3, 1, '2025-07-08 15:07:56', NULL, NULL, '2025-08-28 17:04:19'),
(501, 508, 3, 1, '2025-07-08 15:07:56', NULL, NULL, '2025-08-28 17:04:19'),
(500, 507, 3, 1, '2025-07-08 15:07:56', NULL, NULL, '2025-08-28 17:04:19'),
(499, 506, 3, 1, '2025-07-08 15:07:56', NULL, NULL, '2025-08-28 17:04:19'),
(498, 505, 3, 1, '2025-07-08 15:07:56', NULL, NULL, '2025-08-28 17:04:19'),
(497, 504, 3, 1, '2025-07-08 15:07:56', NULL, NULL, '2025-08-28 17:04:19'),
(496, 503, 3, 1, '2025-07-08 15:07:56', NULL, NULL, '2025-08-28 17:04:19'),
(495, 502, 3, 1, '2025-07-08 15:07:56', NULL, NULL, '2025-08-28 17:04:19'),
(494, 501, 3, 1, '2025-07-08 15:07:56', NULL, NULL, '2025-08-28 17:04:19'),
(493, 500, 3, 1, '2025-07-08 15:07:56', NULL, NULL, '2025-08-28 17:04:19'),
(492, 499, 3, 1, '2025-07-08 15:07:56', NULL, NULL, '2025-08-28 17:04:19'),
(491, 498, 3, 1, '2025-07-08 15:07:56', NULL, NULL, '2025-08-28 17:04:19'),
(490, 497, 3, 1, '2025-07-08 15:07:56', NULL, NULL, '2025-08-28 17:04:19'),
(489, 496, 3, 1, '2025-07-08 15:07:56', NULL, NULL, '2025-08-28 17:04:19'),
(488, 495, 3, 1, '2025-07-08 15:07:56', NULL, NULL, '2025-08-28 17:04:19'),
(487, 494, 3, 1, '2025-07-08 15:07:56', NULL, NULL, '2025-08-28 17:04:19'),
(486, 493, 3, 1, '2025-07-08 15:07:56', NULL, NULL, '2025-08-28 17:04:19'),
(485, 492, 3, 1, '2025-07-08 15:07:56', NULL, NULL, '2025-08-28 17:04:19'),
(484, 491, 3, 1, '2025-07-08 15:07:56', NULL, NULL, '2025-08-28 17:04:19'),
(483, 490, 3, 1, '2025-07-08 15:07:56', NULL, NULL, '2025-08-28 17:04:19'),
(482, 489, 3, 1, '2025-07-08 15:07:56', NULL, NULL, '2025-08-28 17:04:19'),
(481, 488, 3, 1, '2025-07-08 15:07:56', NULL, NULL, '2025-08-28 17:04:19'),
(480, 487, 3, 1, '2025-07-08 15:07:56', NULL, NULL, '2025-08-28 17:04:19'),
(479, 486, 3, 1, '2025-07-08 15:07:56', NULL, NULL, '2025-08-28 17:04:19'),
(478, 485, 3, 1, '2025-07-08 15:07:56', NULL, NULL, '2025-08-28 17:04:19'),
(477, 484, 3, 1, '2025-07-08 15:07:56', NULL, NULL, '2025-08-28 17:04:19'),
(476, 483, 3, 1, '2025-07-08 15:07:56', NULL, NULL, '2025-08-28 17:04:19'),
(475, 482, 3, 1, '2025-07-08 15:07:56', NULL, NULL, '2025-08-28 17:04:19'),
(474, 481, 3, 1, '2025-07-08 15:07:56', NULL, NULL, '2025-08-28 17:04:19'),
(473, 480, 3, 1, '2025-07-08 15:07:56', NULL, NULL, '2025-08-28 17:04:19'),
(472, 479, 3, 1, '2025-07-08 15:07:56', NULL, NULL, '2025-08-28 17:04:19'),
(471, 478, 3, 1, '2025-07-08 15:07:56', NULL, NULL, '2025-08-28 17:04:19'),
(470, 477, 3, 1, '2025-07-08 15:07:56', NULL, NULL, '2025-08-28 17:04:19'),
(469, 476, 3, 1, '2025-07-08 15:07:56', NULL, NULL, '2025-08-28 17:04:19'),
(468, 475, 3, 1, '2025-07-08 15:07:56', NULL, NULL, '2025-08-28 17:04:19'),
(467, 474, 3, 1, '2025-07-08 15:07:56', NULL, NULL, '2025-08-28 17:04:19'),
(466, 473, 3, 1, '2025-07-08 15:07:56', NULL, NULL, '2025-08-28 17:04:19'),
(465, 472, 3, 1, '2025-07-08 15:07:56', NULL, NULL, '2025-08-28 17:04:19'),
(464, 471, 3, 1, '2025-07-08 15:07:56', NULL, NULL, '2025-08-28 17:04:19'),
(463, 470, 3, 1, '2025-07-08 15:07:56', NULL, NULL, '2025-08-28 17:04:20'),
(462, 469, 3, 1, '2025-07-08 15:07:56', NULL, NULL, '2025-08-28 17:04:20'),
(461, 468, 3, 1, '2025-07-08 15:07:56', NULL, NULL, '2025-08-28 17:04:20'),
(460, 467, 3, 1, '2025-07-08 15:07:56', NULL, NULL, '2025-08-28 17:04:20'),
(459, 466, 3, 1, '2025-07-08 15:07:56', NULL, NULL, '2025-08-28 17:04:20'),
(458, 465, 3, 1, '2025-07-08 15:07:56', NULL, NULL, '2025-08-28 17:04:20'),
(457, 464, 3, 1, '2025-07-08 15:07:56', NULL, NULL, '2025-08-28 17:04:20'),
(456, 463, 3, 1, '2025-07-08 15:07:56', NULL, NULL, '2025-08-28 17:04:20'),
(455, 462, 3, 1, '2025-07-08 15:07:56', NULL, NULL, '2025-08-28 17:04:20'),
(454, 461, 3, 1, '2025-07-08 15:07:56', NULL, NULL, '2025-08-28 17:04:20'),
(453, 460, 3, 1, '2025-07-08 15:07:56', NULL, NULL, '2025-08-28 17:04:20'),
(452, 459, 3, 1, '2025-07-08 15:07:56', NULL, NULL, '2025-08-28 17:04:20'),
(451, 458, 3, 1, '2025-07-08 15:07:56', NULL, NULL, '2025-08-28 17:04:20'),
(450, 457, 3, 1, '2025-07-08 15:07:56', NULL, NULL, '2025-08-28 17:04:20'),
(449, 456, 3, 1, '2025-07-08 15:07:56', NULL, NULL, '2025-08-28 17:04:20'),
(448, 455, 3, 1, '2025-07-08 15:07:56', NULL, NULL, '2025-08-28 17:04:20'),
(447, 454, 3, 1, '2025-07-08 15:07:56', NULL, NULL, '2025-08-28 17:04:20'),
(446, 453, 3, 1, '2025-07-08 15:07:56', NULL, NULL, '2025-08-28 17:04:20'),
(445, 452, 3, 1, '2025-07-08 15:07:56', NULL, NULL, '2025-08-28 17:04:20'),
(444, 451, 3, 1, '2025-07-08 15:07:56', NULL, NULL, '2025-08-28 17:04:20'),
(443, 450, 3, 1, '2025-07-08 15:07:56', NULL, NULL, '2025-08-28 17:04:20'),
(442, 449, 3, 1, '2025-07-08 15:07:56', NULL, NULL, '2025-08-28 17:04:20'),
(441, 448, 3, 1, '2025-07-08 15:07:56', NULL, NULL, '2025-08-28 17:04:20'),
(440, 447, 3, 1, '2025-07-08 15:07:56', NULL, NULL, '2025-08-28 17:04:20'),
(439, 446, 3, 1, '2025-07-08 15:07:56', NULL, NULL, '2025-08-28 17:04:20'),
(438, 445, 3, 1, '2025-07-08 15:07:56', NULL, NULL, '2025-08-28 17:04:20'),
(437, 444, 3, 1, '2025-07-08 15:07:56', NULL, NULL, '2025-08-28 17:04:20'),
(436, 443, 3, 1, '2025-07-08 15:07:56', NULL, NULL, '2025-08-28 17:04:20'),
(435, 442, 3, 1, '2025-07-08 15:07:56', NULL, NULL, '2025-08-28 17:04:20'),
(434, 441, 3, 1, '2025-07-08 15:07:56', NULL, NULL, '2025-08-28 17:04:20'),
(433, 440, 3, 1, '2025-07-08 15:07:56', NULL, NULL, '2025-08-28 17:04:20'),
(432, 439, 3, 1, '2025-07-08 15:07:56', NULL, NULL, '2025-08-28 17:04:20'),
(431, 438, 3, 1, '2025-07-08 15:07:56', NULL, NULL, '2025-08-28 17:04:20'),
(430, 437, 3, 1, '2025-07-08 15:07:56', NULL, NULL, '2025-08-28 17:04:20'),
(429, 436, 3, 1, '2025-07-08 15:07:56', NULL, NULL, '2025-08-28 17:04:20'),
(428, 435, 3, 1, '2025-07-08 15:07:56', NULL, NULL, '2025-08-28 17:04:20'),
(427, 434, 3, 1, '2025-07-08 15:07:56', NULL, NULL, '2025-08-28 17:04:20'),
(426, 433, 3, 1, '2025-07-08 15:07:56', NULL, NULL, '2025-08-28 17:04:20'),
(425, 432, 3, 1, '2025-07-08 15:07:56', NULL, NULL, '2025-08-28 17:04:20'),
(424, 431, 3, 1, '2025-07-08 15:07:56', NULL, NULL, '2025-08-28 17:04:20'),
(423, 430, 3, 1, '2025-07-08 15:07:56', NULL, NULL, '2025-08-28 17:04:20'),
(422, 429, 3, 1, '2025-07-08 15:07:56', NULL, NULL, '2025-08-28 17:04:20'),
(421, 428, 3, 1, '2025-07-08 15:07:56', NULL, NULL, '2025-08-28 17:04:20'),
(420, 427, 3, 1, '2025-07-08 15:07:56', NULL, NULL, '2025-08-28 17:04:20'),
(419, 426, 3, 1, '2025-07-08 15:07:56', NULL, NULL, '2025-08-28 17:04:20'),
(418, 425, 3, 1, '2025-07-08 15:07:56', NULL, NULL, '2025-08-28 17:04:20'),
(417, 424, 3, 1, '2025-07-08 15:07:56', NULL, NULL, '2025-08-28 17:04:20'),
(416, 423, 3, 1, '2025-07-08 15:07:56', NULL, NULL, '2025-08-28 17:04:20'),
(415, 422, 3, 1, '2025-07-08 15:07:56', NULL, NULL, '2025-08-28 17:04:20'),
(414, 421, 3, 1, '2025-07-08 15:07:56', NULL, NULL, '2025-08-28 17:04:20'),
(413, 420, 3, 1, '2025-07-08 15:07:56', NULL, NULL, '2025-08-28 17:04:20'),
(412, 419, 3, 1, '2025-07-08 15:07:56', NULL, NULL, '2025-08-28 17:04:20'),
(411, 418, 3, 1, '2025-07-08 15:07:56', NULL, NULL, '2025-08-28 17:04:20'),
(410, 417, 3, 1, '2025-07-08 15:07:56', NULL, NULL, '2025-08-28 17:04:20'),
(409, 416, 3, 1, '2025-07-08 15:07:56', NULL, NULL, '2025-08-28 17:04:20'),
(408, 415, 3, 1, '2025-07-08 15:07:56', NULL, NULL, '2025-08-28 17:04:20'),
(407, 414, 3, 1, '2025-07-08 15:07:56', NULL, NULL, '2025-08-28 17:04:20'),
(406, 413, 3, 1, '2025-07-08 15:07:56', NULL, NULL, '2025-08-28 17:04:20'),
(405, 412, 3, 1, '2025-07-08 15:07:56', NULL, NULL, '2025-08-28 17:04:20'),
(404, 411, 3, 1, '2025-07-08 15:07:56', NULL, NULL, '2025-08-28 17:04:20'),
(403, 410, 3, 1, '2025-07-08 15:07:56', NULL, NULL, '2025-08-28 17:04:20'),
(402, 409, 3, 1, '2025-07-08 15:07:56', NULL, NULL, '2025-08-28 17:04:20'),
(401, 408, 3, 1, '2025-07-08 15:07:56', NULL, NULL, '2025-08-28 17:04:20'),
(400, 407, 3, 1, '2025-07-08 15:07:56', NULL, NULL, '2025-08-28 17:04:20'),
(399, 406, 3, 1, '2025-07-08 15:07:56', NULL, NULL, '2025-08-28 17:04:20'),
(398, 405, 3, 1, '2025-07-08 15:07:56', NULL, NULL, '2025-08-28 17:04:20'),
(397, 404, 3, 1, '2025-07-08 15:07:56', NULL, NULL, '2025-08-28 17:04:20'),
(396, 403, 3, 1, '2025-07-08 15:07:56', NULL, NULL, '2025-08-28 17:04:20'),
(395, 402, 3, 1, '2025-07-08 15:07:56', NULL, NULL, '2025-08-28 17:04:20'),
(394, 401, 3, 1, '2025-07-08 15:07:56', NULL, NULL, '2025-08-28 17:04:20'),
(393, 400, 3, 1, '2025-07-08 15:07:56', NULL, NULL, '2025-08-28 17:04:20'),
(392, 399, 3, 1, '2025-07-08 15:07:56', NULL, NULL, '2025-08-28 17:04:20'),
(391, 398, 3, 1, '2025-07-08 15:07:56', NULL, NULL, '2025-08-28 17:04:20'),
(390, 397, 3, 1, '2025-07-08 15:07:56', NULL, NULL, '2025-08-28 17:04:20'),
(389, 396, 3, 1, '2025-07-08 15:07:56', NULL, NULL, '2025-08-28 17:04:20'),
(388, 395, 3, 1, '2025-07-08 15:07:56', NULL, NULL, '2025-08-28 17:04:20'),
(387, 394, 3, 1, '2025-07-08 15:07:56', NULL, NULL, '2025-08-28 17:04:20'),
(386, 393, 3, 1, '2025-07-08 15:07:56', NULL, NULL, '2025-08-28 17:04:20'),
(385, 392, 3, 1, '2025-07-08 15:07:56', NULL, NULL, '2025-08-28 17:04:20'),
(384, 391, 3, 1, '2025-07-08 15:07:56', NULL, NULL, '2025-08-28 17:04:20'),
(383, 390, 3, 1, '2025-07-08 15:07:56', NULL, NULL, '2025-08-28 17:04:20'),
(382, 389, 3, 1, '2025-07-08 15:07:56', NULL, NULL, '2025-08-28 17:04:20'),
(381, 388, 3, 1, '2025-07-08 15:07:56', NULL, NULL, '2025-08-28 17:04:20'),
(380, 387, 3, 1, '2025-07-08 15:07:56', NULL, NULL, '2025-08-28 17:04:20'),
(379, 386, 3, 1, '2025-07-08 15:07:56', NULL, NULL, '2025-08-28 17:04:20'),
(378, 385, 3, 1, '2025-07-08 15:07:56', NULL, NULL, '2025-08-28 17:04:20'),
(377, 384, 3, 1, '2025-07-08 15:07:56', NULL, NULL, '2025-08-28 17:04:20'),
(376, 383, 3, 1, '2025-07-08 15:07:56', NULL, NULL, '2025-08-28 17:04:20'),
(375, 382, 3, 1, '2025-07-08 15:07:56', NULL, NULL, '2025-08-28 17:04:20'),
(374, 381, 3, 1, '2025-07-08 15:07:56', NULL, NULL, '2025-08-28 17:04:20'),
(373, 380, 3, 1, '2025-07-08 15:07:56', NULL, NULL, '2025-08-28 17:04:20'),
(372, 379, 3, 1, '2025-07-08 15:07:56', NULL, NULL, '2025-08-28 17:04:20'),
(371, 378, 3, 1, '2025-07-08 15:07:56', NULL, NULL, '2025-08-28 17:04:20');
INSERT INTO `user_roles_archive` (`user_role_id`, `role_id`, `user_id`, `created_by`, `created_on`, `updated_by`, `updated_on`, `deleted_on`) VALUES
(370, 377, 3, 1, '2025-07-08 15:07:56', NULL, NULL, '2025-08-28 17:04:20'),
(369, 376, 3, 1, '2025-07-08 15:07:56', NULL, NULL, '2025-08-28 17:04:20'),
(368, 375, 3, 1, '2025-07-08 15:07:56', NULL, NULL, '2025-08-28 17:04:20'),
(367, 374, 3, 1, '2025-07-08 15:07:56', NULL, NULL, '2025-08-28 17:04:20'),
(366, 373, 3, 1, '2025-07-08 15:07:56', NULL, NULL, '2025-08-28 17:04:20'),
(365, 372, 3, 1, '2025-07-08 15:07:56', NULL, NULL, '2025-08-28 17:04:20'),
(364, 371, 3, 1, '2025-07-08 15:07:56', NULL, NULL, '2025-08-28 17:04:20'),
(363, 370, 3, 1, '2025-07-08 15:07:56', NULL, NULL, '2025-08-28 17:04:20'),
(362, 369, 3, 1, '2025-07-08 14:25:49', NULL, NULL, '2025-08-28 17:04:20'),
(361, 368, 2, 1, '2025-07-08 14:18:13', NULL, NULL, '2025-08-28 17:04:20'),
(360, 367, 2, 1, '2025-07-08 14:17:09', NULL, NULL, '2025-08-28 17:04:20'),
(689, 696, 3, 1, '2025-07-08 15:07:57', NULL, NULL, '2025-08-28 17:04:20'),
(690, 697, 2, 1, '2025-07-08 16:44:06', NULL, NULL, '2025-08-28 17:04:20'),
(691, 698, 2, 1, '2025-07-08 16:44:40', NULL, NULL, '2025-08-28 17:04:20'),
(692, 699, 3, 1, '2025-07-08 16:45:27', NULL, NULL, '2025-08-28 17:04:20'),
(693, 700, 3, 1, '2025-07-09 12:06:48', NULL, NULL, '2025-08-28 17:04:20'),
(694, 701, 2, 1, '2025-08-08 17:32:50', NULL, NULL, '2025-08-28 17:04:20');

-- --------------------------------------------------------

--
-- Table structure for table `user_roles_audit`
--

DROP TABLE IF EXISTS `user_roles_audit`;
CREATE TABLE IF NOT EXISTS `user_roles_audit` (
  `user_role_id` int NOT NULL,
  `role_id` int NOT NULL,
  `user_id` int NOT NULL,
  `created_by` int NOT NULL,
  `created_on` datetime NOT NULL,
  `updated_by` int DEFAULT NULL,
  `updated_on` datetime DEFAULT NULL
) ENGINE=MyISAM DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_general_ci;

--
-- Dumping data for table `user_roles_audit`
--

INSERT INTO `user_roles_audit` (`user_role_id`, `role_id`, `user_id`, `created_by`, `created_on`, `updated_by`, `updated_on`) VALUES
(1, 1, 1, 0, '2025-06-27 08:27:01', NULL, NULL),
(1, 1, 2, 0, '2025-06-27 08:27:01', NULL, NULL);

-- --------------------------------------------------------

--
-- Table structure for table `user_roles_mapping`
--

DROP TABLE IF EXISTS `user_roles_mapping`;
CREATE TABLE IF NOT EXISTS `user_roles_mapping` (
  `id` int UNSIGNED NOT NULL AUTO_INCREMENT,
  `user_id` int UNSIGNED DEFAULT NULL,
  `role_id` int UNSIGNED DEFAULT NULL,
  `created_by` varchar(255) CHARACTER SET utf8mb4 COLLATE utf8mb4_general_ci DEFAULT 'admin',
  `created_on` timestamp NULL DEFAULT CURRENT_TIMESTAMP,
  `updated_by` varchar(255) CHARACTER SET utf8mb4 COLLATE utf8mb4_general_ci DEFAULT 'admin',
  `updated_on` timestamp NULL DEFAULT CURRENT_TIMESTAMP,
  PRIMARY KEY (`id`),
  KEY `user_roles_mapping_user_id_foreign` (`user_id`),
  KEY `user_roles_mapping_role_id_foreign` (`role_id`)
) ENGINE=MyISAM AUTO_INCREMENT=4 DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_general_ci;

--
-- Dumping data for table `user_roles_mapping`
--

INSERT INTO `user_roles_mapping` (`id`, `user_id`, `role_id`, `created_by`, `created_on`, `updated_by`, `updated_on`) VALUES
(1, 2, 3, 'admin', '2025-07-09 09:29:13', 'admin', '2025-07-09 09:29:13'),
(2, 2, 2, 'admin', '2025-07-09 09:29:44', 'admin', '2025-07-09 09:29:44'),
(3, 4, 2, 'admin', '2025-07-09 13:11:40', 'admin', '2025-07-09 13:11:40');

-- --------------------------------------------------------

--
-- Stand-in structure for view `vw_active_subscriptions`
-- (See below for the actual view)
--
DROP VIEW IF EXISTS `vw_active_subscriptions`;
CREATE TABLE IF NOT EXISTS `vw_active_subscriptions` (
`end_date` date
,`plan_id` bigint
,`remaining_days` int
,`start_date` date
,`subscription_id` bigint
,`subscription_no` varchar(50)
,`user_id` bigint
);

-- --------------------------------------------------------

--
-- Stand-in structure for view `vw_daily_sales`
-- (See below for the actual view)
--
DROP VIEW IF EXISTS `vw_daily_sales`;
CREATE TABLE IF NOT EXISTS `vw_daily_sales` (
`sales_date` date
,`total_orders` bigint
,`total_revenue` decimal(32,2)
);

-- --------------------------------------------------------

--
-- Stand-in structure for view `vw_product_delivery`
-- (See below for the actual view)
--
DROP VIEW IF EXISTS `vw_product_delivery`;
CREATE TABLE IF NOT EXISTS `vw_product_delivery` (
`delivery_date` date
,`period` enum('PRE_WORKOUT','POST_WORKOUT')
,`product_id` bigint
,`total_deliveries` bigint
);

-- --------------------------------------------------------

--
-- Stand-in structure for view `vw_subscription_progress`
-- (See below for the actual view)
--
DROP VIEW IF EXISTS `vw_subscription_progress`;
CREATE TABLE IF NOT EXISTS `vw_subscription_progress` (
`completed_days` int
,`end_date` date
,`remaining_days` int
,`start_date` date
,`status` enum('ACTIVE','PAUSED','COMPLETED','CANCELLED','EXPIRED')
,`subscription_id` bigint
,`subscription_no` varchar(50)
,`total_days` int
,`user_id` bigint
);

-- --------------------------------------------------------

--
-- Stand-in structure for view `vw_today_meals`
-- (See below for the actual view)
--
DROP VIEW IF EXISTS `vw_today_meals`;
CREATE TABLE IF NOT EXISTS `vw_today_meals` (
`delivery_date` date
,`period` enum('PRE_WORKOUT','POST_WORKOUT')
,`product_id` bigint
,`status` enum('PENDING','DELIVERED','CONSUMED','SKIPPED','MISSED')
,`subscription_no` varchar(50)
,`user_id` bigint
);

-- --------------------------------------------------------

--
-- Stand-in structure for view `vw_user_subscriptions`
-- (See below for the actual view)
--
DROP VIEW IF EXISTS `vw_user_subscriptions`;
CREATE TABLE IF NOT EXISTS `vw_user_subscriptions` (
`completed_days` int
,`end_date` date
,`plan_name` varchar(100)
,`remaining_days` int
,`start_date` date
,`status` enum('ACTIVE','PAUSED','COMPLETED','CANCELLED','EXPIRED')
,`subscription_id` bigint
,`subscription_no` varchar(50)
,`user_id` bigint
);

-- --------------------------------------------------------

--
-- Stand-in structure for view `vw_user_today_meals`
-- (See below for the actual view)
--
DROP VIEW IF EXISTS `vw_user_today_meals`;
CREATE TABLE IF NOT EXISTS `vw_user_today_meals` (
`delivery_date` date
,`period` enum('PRE_WORKOUT','POST_WORKOUT')
,`product_id` bigint
,`status` enum('PENDING','DELIVERED','CONSUMED','SKIPPED','MISSED')
,`subscription_id` bigint
,`user_id` bigint
);

-- --------------------------------------------------------

--
-- Structure for view `vw_active_subscriptions`
--
DROP TABLE IF EXISTS `vw_active_subscriptions`;

DROP VIEW IF EXISTS `vw_active_subscriptions`;
CREATE ALGORITHM=UNDEFINED DEFINER=`root`@`localhost` SQL SECURITY DEFINER VIEW `vw_active_subscriptions`  AS SELECT `subscriptions`.`subscription_id` AS `subscription_id`, `subscriptions`.`subscription_no` AS `subscription_no`, `subscriptions`.`user_id` AS `user_id`, `subscriptions`.`plan_id` AS `plan_id`, `subscriptions`.`start_date` AS `start_date`, `subscriptions`.`end_date` AS `end_date`, `subscriptions`.`remaining_days` AS `remaining_days` FROM `subscriptions` WHERE (`subscriptions`.`status` = 'ACTIVE') ;

-- --------------------------------------------------------

--
-- Structure for view `vw_daily_sales`
--
DROP TABLE IF EXISTS `vw_daily_sales`;

DROP VIEW IF EXISTS `vw_daily_sales`;
CREATE ALGORITHM=UNDEFINED DEFINER=`root`@`localhost` SQL SECURITY DEFINER VIEW `vw_daily_sales`  AS SELECT cast(`orders`.`created_at` as date) AS `sales_date`, count(`orders`.`order_id`) AS `total_orders`, sum(`orders`.`grand_total`) AS `total_revenue` FROM `orders` WHERE (`orders`.`status` in ('CONFIRMED','COMPLETED')) GROUP BY cast(`orders`.`created_at` as date) ;

-- --------------------------------------------------------

--
-- Structure for view `vw_product_delivery`
--
DROP TABLE IF EXISTS `vw_product_delivery`;

DROP VIEW IF EXISTS `vw_product_delivery`;
CREATE ALGORITHM=UNDEFINED DEFINER=`root`@`localhost` SQL SECURITY DEFINER VIEW `vw_product_delivery`  AS SELECT `sp`.`delivery_date` AS `delivery_date`, `sp`.`period` AS `period`, `sp`.`product_id` AS `product_id`, count(0) AS `total_deliveries` FROM `subscription_product_mapping` AS `sp` GROUP BY `sp`.`delivery_date`, `sp`.`period`, `sp`.`product_id` ;

-- --------------------------------------------------------

--
-- Structure for view `vw_subscription_progress`
--
DROP TABLE IF EXISTS `vw_subscription_progress`;

DROP VIEW IF EXISTS `vw_subscription_progress`;
CREATE ALGORITHM=UNDEFINED DEFINER=`root`@`localhost` SQL SECURITY DEFINER VIEW `vw_subscription_progress`  AS SELECT `subscriptions`.`subscription_id` AS `subscription_id`, `subscriptions`.`subscription_no` AS `subscription_no`, `subscriptions`.`user_id` AS `user_id`, `subscriptions`.`total_days` AS `total_days`, `subscriptions`.`completed_days` AS `completed_days`, `subscriptions`.`remaining_days` AS `remaining_days`, `subscriptions`.`status` AS `status`, `subscriptions`.`start_date` AS `start_date`, `subscriptions`.`end_date` AS `end_date` FROM `subscriptions` ;

-- --------------------------------------------------------

--
-- Structure for view `vw_today_meals`
--
DROP TABLE IF EXISTS `vw_today_meals`;

DROP VIEW IF EXISTS `vw_today_meals`;
CREATE ALGORITHM=UNDEFINED DEFINER=`root`@`localhost` SQL SECURITY DEFINER VIEW `vw_today_meals`  AS SELECT `s`.`subscription_no` AS `subscription_no`, `s`.`user_id` AS `user_id`, `sp`.`delivery_date` AS `delivery_date`, `sp`.`period` AS `period`, `sp`.`product_id` AS `product_id`, `sp`.`status` AS `status` FROM (`subscriptions` `s` join `subscription_product_mapping` `sp` on((`s`.`subscription_id` = `sp`.`subscription_id`))) WHERE (`sp`.`delivery_date` = curdate()) ;

-- --------------------------------------------------------

--
-- Structure for view `vw_user_subscriptions`
--
DROP TABLE IF EXISTS `vw_user_subscriptions`;

DROP VIEW IF EXISTS `vw_user_subscriptions`;
CREATE ALGORITHM=UNDEFINED DEFINER=`root`@`localhost` SQL SECURITY DEFINER VIEW `vw_user_subscriptions`  AS SELECT `s`.`subscription_id` AS `subscription_id`, `s`.`subscription_no` AS `subscription_no`, `s`.`user_id` AS `user_id`, `p`.`plan_name` AS `plan_name`, `s`.`start_date` AS `start_date`, `s`.`end_date` AS `end_date`, `s`.`completed_days` AS `completed_days`, `s`.`remaining_days` AS `remaining_days`, `s`.`status` AS `status` FROM (`subscriptions` `s` join `plans` `p` on((`p`.`plan_id` = `s`.`plan_id`))) ;

-- --------------------------------------------------------

--
-- Structure for view `vw_user_today_meals`
--
DROP TABLE IF EXISTS `vw_user_today_meals`;

DROP VIEW IF EXISTS `vw_user_today_meals`;
CREATE ALGORITHM=UNDEFINED DEFINER=`root`@`localhost` SQL SECURITY DEFINER VIEW `vw_user_today_meals`  AS SELECT `sp`.`subscription_id` AS `subscription_id`, `s`.`user_id` AS `user_id`, `sp`.`delivery_date` AS `delivery_date`, `sp`.`period` AS `period`, `sp`.`product_id` AS `product_id`, `sp`.`status` AS `status` FROM (`subscription_product_mapping` `sp` join `subscriptions` `s` on((`s`.`subscription_id` = `sp`.`subscription_id`))) WHERE (`sp`.`delivery_date` = curdate()) ;

--
-- Constraints for dumped tables
--

--
-- Constraints for table `cart`
--
ALTER TABLE `cart`
  ADD CONSTRAINT `fk_cart_user` FOREIGN KEY (`user_id`) REFERENCES `users` (`user_id`);

--
-- Constraints for table `cart_product_mapping`
--
ALTER TABLE `cart_product_mapping`
  ADD CONSTRAINT `fk_cart_mapping_cart` FOREIGN KEY (`cart_id`) REFERENCES `cart` (`cart_id`),
  ADD CONSTRAINT `fk_cart_mapping_plan` FOREIGN KEY (`plan_id`) REFERENCES `plans` (`plan_id`),
  ADD CONSTRAINT `fk_cart_mapping_product` FOREIGN KEY (`product_id`) REFERENCES `products` (`product_id`);

--
-- Constraints for table `orders`
--
ALTER TABLE `orders`
  ADD CONSTRAINT `fk_orders_cart` FOREIGN KEY (`cart_id`) REFERENCES `cart` (`cart_id`),
  ADD CONSTRAINT `fk_orders_user` FOREIGN KEY (`user_id`) REFERENCES `users` (`user_id`);

--
-- Constraints for table `payments`
--
ALTER TABLE `payments`
  ADD CONSTRAINT `fk_payments_order` FOREIGN KEY (`order_id`) REFERENCES `orders` (`order_id`);

--
-- Constraints for table `subscriptions`
--
ALTER TABLE `subscriptions`
  ADD CONSTRAINT `fk_subscriptions_order` FOREIGN KEY (`order_id`) REFERENCES `orders` (`order_id`),
  ADD CONSTRAINT `fk_subscriptions_plan` FOREIGN KEY (`plan_id`) REFERENCES `plans` (`plan_id`),
  ADD CONSTRAINT `fk_subscriptions_user` FOREIGN KEY (`user_id`) REFERENCES `users` (`user_id`);

--
-- Constraints for table `subscription_product_mapping`
--
ALTER TABLE `subscription_product_mapping`
  ADD CONSTRAINT `fk_spm_product` FOREIGN KEY (`product_id`) REFERENCES `products` (`product_id`),
  ADD CONSTRAINT `fk_spm_subscription` FOREIGN KEY (`subscription_id`) REFERENCES `subscriptions` (`subscription_id`),
  ADD CONSTRAINT `fk_subscription_cart_mapping` FOREIGN KEY (`cart_mapping_id`) REFERENCES `cart_product_mapping` (`mapping_id`);

DELIMITER $$
--
-- Events
--
DROP EVENT IF EXISTS `ev_subscription_cleanup`$$
CREATE DEFINER=`root`@`localhost` EVENT `ev_subscription_cleanup` ON SCHEDULE EVERY 1 DAY STARTS '2026-06-26 12:16:30' ON COMPLETION NOT PRESERVE ENABLE DO BEGIN

UPDATE subscriptions
SET status='EXPIRED'
WHERE end_date<CURDATE()
AND status='ACTIVE';

END$$

DROP EVENT IF EXISTS `ev_daily_subscription_expiry`$$
CREATE DEFINER=`root`@`localhost` EVENT `ev_daily_subscription_expiry` ON SCHEDULE EVERY 1 DAY STARTS '2026-06-26 12:28:46' ON COMPLETION NOT PRESERVE ENABLE DO BEGIN
    CALL sp_expire_old_subscriptions();
END$$

DELIMITER ;
COMMIT;

/*!40101 SET CHARACTER_SET_CLIENT=@OLD_CHARACTER_SET_CLIENT */;
/*!40101 SET CHARACTER_SET_RESULTS=@OLD_CHARACTER_SET_RESULTS */;
/*!40101 SET COLLATION_CONNECTION=@OLD_COLLATION_CONNECTION */;
