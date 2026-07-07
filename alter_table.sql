
-- Users Table
CREATE TABLE users (
  user_id INT NOT NULL AUTO_INCREMENT PRIMARY KEY,
  name VARCHAR(100) NULL,
  mobile VARCHAR(15) UNIQUE NOT NULL,
  email VARCHAR(100) NULL,
  password VARCHAR(150) NULL,
  status TINYINT(1) DEFAULT 1,
  otp VARCHAR(6) NOT NULL,
  otp_expires_at DATETIME NULL,
  created_on DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
  created_by INT DEFAULT NULL,
  updated_on DATETIME DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
  updated_by INT DEFAULT NULL
);

CREATE TABLE users_audit (
  user_id INT NOT NULL,
  name VARCHAR(100) NULL,
  mobile VARCHAR(15) NOT NULL,
  email VARCHAR(100) NULL,
  password VARCHAR(150) NULL,
  status TINYINT(1) DEFAULT 1,
  otp VARCHAR(6) NOT NULL,
  otp_expires_at DATETIME NULL,
  created_on DATETIME NOT NULL,
  created_by INT NULL,
  updated_on DATETIME NULL ON UPDATE CURRENT_TIMESTAMP,
  updated_by INT NULL
);

CREATE TABLE users_archive (
  user_id INT NOT NULL,
  name VARCHAR(100) NULL,
  mobile VARCHAR(15) NOT NULL,
  email VARCHAR(100) NULL,
  password VARCHAR(150) NULL,
  status TINYINT(1) DEFAULT 1,
  otp VARCHAR(6) NOT NULL,
  otp_expires_at DATETIME NULL,
  created_on DATETIME NOT NULL,
  created_by INT NULL,
  updated_on DATETIME NULL ON UPDATE CURRENT_TIMESTAMP,
  updated_by INT NULL,
  deleted_on DATETIME NULL
);

CREATE TRIGGER t_users_audit BEFORE
UPDATE
  ON users FOR EACH ROW
INSERT INTO
  users_audit (
    select
      *
    from
      users
    where
      users.user_id = old.user_id
  );

CREATE TRIGGER t_users_archive BEFORE DELETE ON users_archive FOR EACH ROW
INSERT INTO
  users_archive (
    select
      *,
      now ()
    from
      users
    where
      users.user_id = old.user_id
  );

-- 22-06-2026
-- Add 'diet' column to the main table and your audit/archive tables
ALTER TABLE users ADD COLUMN diet VARCHAR(20) DEFAULT NULL;
ALTER TABLE users_audit ADD COLUMN diet VARCHAR(20) DEFAULT NULL;
ALTER TABLE users_archive ADD COLUMN diet VARCHAR(20) DEFAULT NULL;

-- DB_HOST=localhost
-- DB_USER=root
-- DB_PASS=
-- DB_NAME=zyeat

-- JWT_SECRET=super_long_secure_secret
