-- =====================================================================
--  Industrial CRM — اسکریپت ارتقای امن دیتابیس تا نسخه v2.5.1
--  قابل اجرا در phpMyAdmin هاست cPanel (سازگار با MySQL 8.x و MariaDB 10.x+)
--  تضمین Zero Data Loss: هیچ جدول یا اطلاعاتی حذف نمی‌شود (Idempotent)
-- =====================================================================

SET NAMES utf8mb4;
SET FOREIGN_KEY_CHECKS = 1;

-- ---------------------------------------------------------------------
-- ۱. جدول users: افزودن ستون customer_scope برای مدیریت دسترسی کارمندان
-- ---------------------------------------------------------------------
SET @col_exists := (
    SELECT COUNT(*)
    FROM INFORMATION_SCHEMA.COLUMNS
    WHERE TABLE_SCHEMA = DATABASE()
      AND TABLE_NAME = 'users'
      AND COLUMN_NAME = 'customer_scope'
);
SET @sql := IF(
    @col_exists = 0,
    'ALTER TABLE `users` ADD COLUMN `customer_scope` VARCHAR(30) NOT NULL DEFAULT ''all'' AFTER `user_type`',
    'SELECT 1'
);
PREPARE stmt FROM @sql;
EXECUTE stmt;
DEALLOCATE PREPARE stmt;

-- ---------------------------------------------------------------------
-- ۲. جدول customers: اختیاری کردن نام، نام خانوادگی و موبایل + ثبت ایجادکننده
-- ---------------------------------------------------------------------
ALTER TABLE `customers`
    MODIFY COLUMN `first_name` VARCHAR(255) NULL,
    MODIFY COLUMN `last_name` VARCHAR(255) NULL,
    MODIFY COLUMN `mobile` VARCHAR(255) NULL;

SET @col_exists := (
    SELECT COUNT(*)
    FROM INFORMATION_SCHEMA.COLUMNS
    WHERE TABLE_SCHEMA = DATABASE()
      AND TABLE_NAME = 'customers'
      AND COLUMN_NAME = 'created_by_user_id'
);
SET @sql := IF(
    @col_exists = 0,
    'ALTER TABLE `customers` ADD COLUMN `created_by_user_id` BIGINT UNSIGNED NULL AFTER `id`, ADD INDEX `customers_created_by_user_id_index` (`created_by_user_id`), ADD CONSTRAINT `customers_created_by_user_id_foreign` FOREIGN KEY (`created_by_user_id`) REFERENCES `users` (`id`) ON DELETE SET NULL',
    'SELECT 1'
);
PREPARE stmt FROM @sql;
EXECUTE stmt;
DEALLOCATE PREPARE stmt;

-- بازیابی خودکار کارمند ثبت‌کننده مشتریان قبلی از جدول تاریخچه (Zero Data Loss)
UPDATE `customers` c
INNER JOIN (
    SELECT `customer_id`, MIN(`id`) AS `first_history_id`
    FROM `customer_histories`
    WHERE `action` = 'created' AND `user_id` IS NOT NULL
    GROUP BY `customer_id`
) h_min ON h_min.`customer_id` = c.`id`
INNER JOIN `customer_histories` ch ON ch.`id` = h_min.`first_history_id`
SET c.`created_by_user_id` = ch.`user_id`
WHERE c.`created_by_user_id` IS NULL;

-- ---------------------------------------------------------------------
-- ۳. جداول استثناهای سطح دسترسی مشتریان (کارمندان خاص / مشتریان خاص)
-- ---------------------------------------------------------------------
CREATE TABLE IF NOT EXISTS `user_customer_staff_grants` (
    `id` BIGINT UNSIGNED NOT NULL AUTO_INCREMENT,
    `grantee_user_id` BIGINT UNSIGNED NOT NULL,
    `staff_user_id` BIGINT UNSIGNED NOT NULL,
    `created_at` TIMESTAMP NULL DEFAULT NULL,
    `updated_at` TIMESTAMP NULL DEFAULT NULL,
    PRIMARY KEY (`id`),
    UNIQUE KEY `ucsg_grantee_staff_unique` (`grantee_user_id`, `staff_user_id`),
    KEY `ucsg_staff_user_idx` (`staff_user_id`),
    CONSTRAINT `ucsg_grantee_user_id_fk` FOREIGN KEY (`grantee_user_id`) REFERENCES `users` (`id`) ON DELETE CASCADE,
    CONSTRAINT `ucsg_staff_user_id_fk` FOREIGN KEY (`staff_user_id`) REFERENCES `users` (`id`) ON DELETE CASCADE
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

CREATE TABLE IF NOT EXISTS `user_customer_grants` (
    `id` BIGINT UNSIGNED NOT NULL AUTO_INCREMENT,
    `grantee_user_id` BIGINT UNSIGNED NOT NULL,
    `customer_id` BIGINT UNSIGNED NOT NULL,
    `created_at` TIMESTAMP NULL DEFAULT NULL,
    `updated_at` TIMESTAMP NULL DEFAULT NULL,
    PRIMARY KEY (`id`),
    UNIQUE KEY `ucg_grantee_customer_unique` (`grantee_user_id`, `customer_id`),
    KEY `ucg_customer_id_idx` (`customer_id`),
    CONSTRAINT `ucg_grantee_user_id_fk` FOREIGN KEY (`grantee_user_id`) REFERENCES `users` (`id`) ON DELETE CASCADE,
    CONSTRAINT `ucg_customer_id_fk` FOREIGN KEY (`customer_id`) REFERENCES `customers` (`id`) ON DELETE CASCADE
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

-- ---------------------------------------------------------------------
-- ۴. جدول parts (دستگاه‌ها): افزودن ستون موجودی کل انبار (stock_quantity)
-- ---------------------------------------------------------------------
SET @col_exists := (
    SELECT COUNT(*)
    FROM INFORMATION_SCHEMA.COLUMNS
    WHERE TABLE_SCHEMA = DATABASE()
      AND TABLE_NAME = 'parts'
      AND COLUMN_NAME = 'stock_quantity'
);
SET @sql := IF(
    @col_exists = 0,
    'ALTER TABLE `parts` ADD COLUMN `stock_quantity` INT UNSIGNED NOT NULL DEFAULT 0 AFTER `periodic_service_months`',
    'SELECT 1'
);
PREPARE stmt FROM @sql;
EXECUTE stmt;
DEALLOCATE PREPARE stmt;

-- ---------------------------------------------------------------------
-- ۵. جدول customer_parts: افزودن تعداد، مبلغ فاکتور و شماره فاکتور اختیاری
-- ---------------------------------------------------------------------
SET @col_exists := (
    SELECT COUNT(*)
    FROM INFORMATION_SCHEMA.COLUMNS
    WHERE TABLE_SCHEMA = DATABASE()
      AND TABLE_NAME = 'customer_parts'
      AND COLUMN_NAME = 'quantity'
);
SET @sql := IF(
    @col_exists = 0,
    'ALTER TABLE `customer_parts` ADD COLUMN `quantity` INT UNSIGNED NOT NULL DEFAULT 1 AFTER `serial_number`',
    'SELECT 1'
);
PREPARE stmt FROM @sql;
EXECUTE stmt;
DEALLOCATE PREPARE stmt;

SET @col_exists := (
    SELECT COUNT(*)
    FROM INFORMATION_SCHEMA.COLUMNS
    WHERE TABLE_SCHEMA = DATABASE()
      AND TABLE_NAME = 'customer_parts'
      AND COLUMN_NAME = 'invoice_amount'
);
SET @sql := IF(
    @col_exists = 0,
    'ALTER TABLE `customer_parts` ADD COLUMN `invoice_amount` DECIMAL(18, 0) NULL DEFAULT NULL AFTER `quantity`',
    'SELECT 1'
);
PREPARE stmt FROM @sql;
EXECUTE stmt;
DEALLOCATE PREPARE stmt;

SET @col_exists := (
    SELECT COUNT(*)
    FROM INFORMATION_SCHEMA.COLUMNS
    WHERE TABLE_SCHEMA = DATABASE()
      AND TABLE_NAME = 'customer_parts'
      AND COLUMN_NAME = 'invoice_number'
);
SET @sql := IF(
    @col_exists = 0,
    'ALTER TABLE `customer_parts` ADD COLUMN `invoice_number` VARCHAR(100) NULL DEFAULT NULL AFTER `invoice_amount`',
    'SELECT 1'
);
PREPARE stmt FROM @sql;
EXECUTE stmt;
DEALLOCATE PREPARE stmt;

-- ---------------------------------------------------------------------
-- ۶. جدول part_inventory_logs: تاریخچه و لاگ کامل ورود و خروج انبار
-- ---------------------------------------------------------------------
CREATE TABLE IF NOT EXISTS `part_inventory_logs` (
    `id` BIGINT UNSIGNED NOT NULL AUTO_INCREMENT,
    `part_id` BIGINT UNSIGNED NOT NULL,
    `user_id` BIGINT UNSIGNED NULL DEFAULT NULL,
    `customer_id` BIGINT UNSIGNED NULL DEFAULT NULL,
    `customer_part_id` BIGINT UNSIGNED NULL DEFAULT NULL,
    `type` VARCHAR(40) NOT NULL,
    `quantity` INT UNSIGNED NOT NULL,
    `balance_before` INT UNSIGNED NOT NULL DEFAULT 0,
    `balance_after` INT UNSIGNED NOT NULL DEFAULT 0,
    `description` TEXT NULL,
    `created_at` TIMESTAMP NULL DEFAULT NULL,
    `updated_at` TIMESTAMP NULL DEFAULT NULL,
    PRIMARY KEY (`id`),
    KEY `part_inventory_logs_type_index` (`type`),
    KEY `pil_part_created_idx` (`part_id`, `created_at`),
    KEY `pil_user_id_idx` (`user_id`),
    KEY `pil_customer_id_idx` (`customer_id`),
    KEY `pil_customer_part_id_idx` (`customer_part_id`),
    CONSTRAINT `pil_part_id_fk` FOREIGN KEY (`part_id`) REFERENCES `parts` (`id`) ON DELETE CASCADE,
    CONSTRAINT `pil_user_id_fk` FOREIGN KEY (`user_id`) REFERENCES `users` (`id`) ON DELETE SET NULL,
    CONSTRAINT `pil_customer_id_fk` FOREIGN KEY (`customer_id`) REFERENCES `customers` (`id`) ON DELETE SET NULL,
    CONSTRAINT `pil_customer_part_id_fk` FOREIGN KEY (`customer_part_id`) REFERENCES `customer_parts` (`id`) ON DELETE SET NULL
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

-- ---------------------------------------------------------------------
-- ۷. ثبت نقش‌های سیستمی (مدیر ارشد، مدیر، کارمند فروش، نصاب، مشتری پرتال) در جدول roles
-- ---------------------------------------------------------------------
INSERT IGNORE INTO `roles` (`name`, `guard_name`, `created_at`, `updated_at`) VALUES
    ('administrator', 'web', NOW(), NOW()),
    ('manager', 'web', NOW(), NOW()),
    ('salesperson', 'web', NOW(), NOW()),
    ('installer', 'web', NOW(), NOW()),
    ('customer', 'web', NOW(), NOW());

-- ---------------------------------------------------------------------
-- ۸. ارتقای نسخه ۲.۲.۰ و ۲.۳.۰ (انبار، سریال اختیاری، تیکتینگ و پرتال مشتری)
-- ---------------------------------------------------------------------

-- ۸-الف) ستون‌های حداقل موجودی و واحد شمارش در جدول parts
SET @col_exists := (
    SELECT COUNT(*) FROM INFORMATION_SCHEMA.COLUMNS
    WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'parts' AND COLUMN_NAME = 'min_stock'
);
SET @sql_stmt := IF(@col_exists = 0,
    'ALTER TABLE `parts` ADD COLUMN `min_stock` INT UNSIGNED NOT NULL DEFAULT 0 AFTER `stock_quantity`',
    'SELECT "parts.min_stock already exists" AS status'
);
PREPARE stmt FROM @sql_stmt; EXECUTE stmt; DEALLOCATE PREPARE stmt;

SET @col_exists := (
    SELECT COUNT(*) FROM INFORMATION_SCHEMA.COLUMNS
    WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'parts' AND COLUMN_NAME = 'unit'
);
SET @sql_stmt := IF(@col_exists = 0,
    'ALTER TABLE `parts` ADD COLUMN `unit` VARCHAR(50) NOT NULL DEFAULT ''عدد'' AFTER `min_stock`',
    'SELECT "parts.unit already exists" AS status'
);
PREPARE stmt FROM @sql_stmt; EXECUTE stmt; DEALLOCATE PREPARE stmt;

-- ۸-ب) اختیاری کردن شماره سریال دستگاه در جدول customer_parts
ALTER TABLE `customer_parts` MODIFY COLUMN `serial_number` VARCHAR(255) NULL;

-- ۸-ج) ستون‌های مدیر فروش و پرتال در جدول customers
SET @col_exists := (
    SELECT COUNT(*) FROM INFORMATION_SCHEMA.COLUMNS
    WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'customers' AND COLUMN_NAME = 'sales_manager_user_id'
);
SET @sql_stmt := IF(@col_exists = 0,
    'ALTER TABLE `customers` ADD COLUMN `sales_manager_user_id` BIGINT UNSIGNED NULL AFTER `created_by_user_id`, ADD CONSTRAINT `customers_sales_manager_fk` FOREIGN KEY (`sales_manager_user_id`) REFERENCES `users` (`id`) ON DELETE SET NULL',
    'SELECT "customers.sales_manager_user_id already exists" AS status'
);
PREPARE stmt FROM @sql_stmt; EXECUTE stmt; DEALLOCATE PREPARE stmt;

SET @col_exists := (
    SELECT COUNT(*) FROM INFORMATION_SCHEMA.COLUMNS
    WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'customers' AND COLUMN_NAME = 'portal_enabled'
);
SET @sql_stmt := IF(@col_exists = 0,
    'ALTER TABLE `customers` ADD COLUMN `portal_enabled` TINYINT(1) NOT NULL DEFAULT 0 AFTER `notes`',
    'SELECT "customers.portal_enabled already exists" AS status'
);
PREPARE stmt FROM @sql_stmt; EXECUTE stmt; DEALLOCATE PREPARE stmt;

-- ۸-د) ستون ارتباط حساب پرتال مشتری در جدول users
SET @col_exists := (
    SELECT COUNT(*) FROM INFORMATION_SCHEMA.COLUMNS
    WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'users' AND COLUMN_NAME = 'customer_id'
);
SET @sql_stmt := IF(@col_exists = 0,
    'ALTER TABLE `users` ADD COLUMN `customer_id` BIGINT UNSIGNED NULL AFTER `user_type`, ADD UNIQUE INDEX `users_customer_id_unique` (`customer_id`), ADD CONSTRAINT `users_customer_id_fk` FOREIGN KEY (`customer_id`) REFERENCES `customers` (`id`) ON DELETE CASCADE',
    'SELECT "users.customer_id already exists" AS status'
);
PREPARE stmt FROM @sql_stmt; EXECUTE stmt; DEALLOCATE PREPARE stmt;

-- ۸-ه) جداول تیکتینگ (دپارتمان‌ها، اعضای دپارتمان، تیکت‌ها و پیام‌های تیکت)
CREATE TABLE IF NOT EXISTS `ticket_departments` (
    `id` BIGINT UNSIGNED NOT NULL AUTO_INCREMENT,
    `name` VARCHAR(255) NOT NULL,
    `description` VARCHAR(255) NULL,
    `assignment_strategy` VARCHAR(30) NOT NULL DEFAULT 'round_robin',
    `is_default_repair` TINYINT(1) NOT NULL DEFAULT 0,
    `is_active` TINYINT(1) NOT NULL DEFAULT 1,
    `sort_order` INT UNSIGNED NOT NULL DEFAULT 0,
    `last_assigned_user_id` BIGINT UNSIGNED NULL DEFAULT NULL,
    `created_at` TIMESTAMP NULL DEFAULT NULL,
    `updated_at` TIMESTAMP NULL DEFAULT NULL,
    PRIMARY KEY (`id`),
    KEY `ticket_departments_last_assigned_idx` (`last_assigned_user_id`),
    CONSTRAINT `ticket_departments_last_assigned_fk` FOREIGN KEY (`last_assigned_user_id`) REFERENCES `users` (`id`) ON DELETE SET NULL
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

SET @col_exists := (
    SELECT COUNT(*) FROM INFORMATION_SCHEMA.COLUMNS
    WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'ticket_departments' AND COLUMN_NAME = 'assignment_strategy'
);
SET @sql_stmt := IF(@col_exists = 0,
    'ALTER TABLE `ticket_departments` ADD COLUMN `assignment_strategy` VARCHAR(30) NOT NULL DEFAULT ''round_robin'' AFTER `description`',
    'SELECT "ticket_departments.assignment_strategy already exists" AS status'
);
PREPARE stmt FROM @sql_stmt; EXECUTE stmt; DEALLOCATE PREPARE stmt;

SET @col_exists := (
    SELECT COUNT(*) FROM INFORMATION_SCHEMA.COLUMNS
    WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'ticket_departments' AND COLUMN_NAME = 'is_default_repair'
);
SET @sql_stmt := IF(@col_exists = 0,
    'ALTER TABLE `ticket_departments` ADD COLUMN `is_default_repair` TINYINT(1) NOT NULL DEFAULT 0 AFTER `assignment_strategy`',
    'SELECT "ticket_departments.is_default_repair already exists" AS status'
);
PREPARE stmt FROM @sql_stmt; EXECUTE stmt; DEALLOCATE PREPARE stmt;

SET @col_exists := (
    SELECT COUNT(*) FROM INFORMATION_SCHEMA.COLUMNS
    WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'ticket_departments' AND COLUMN_NAME = 'last_assigned_user_id'
);
SET @sql_stmt := IF(@col_exists = 0,
    'ALTER TABLE `ticket_departments` ADD COLUMN `last_assigned_user_id` BIGINT UNSIGNED NULL DEFAULT NULL AFTER `sort_order`, ADD CONSTRAINT `ticket_departments_last_assigned_fk` FOREIGN KEY (`last_assigned_user_id`) REFERENCES `users` (`id`) ON DELETE SET NULL',
    'SELECT "ticket_departments.last_assigned_user_id already exists" AS status'
);
PREPARE stmt FROM @sql_stmt; EXECUTE stmt; DEALLOCATE PREPARE stmt;

INSERT INTO `ticket_departments` (`name`, `description`, `assignment_strategy`, `is_default_repair`, `is_active`, `sort_order`, `created_at`, `updated_at`)
SELECT * FROM (
    SELECT 'تعمیر و خدمات فنی دستگاه‌ها' AS `name`,
           'رسیدگی به خرابی‌ها، تعمیرات تخصصی، سرویس دوره‌ای و رفع ایراد فنی دستگاه‌های صنعتی' AS `description`,
           'least_loaded' AS `assignment_strategy`,
           1 AS `is_default_repair`,
           1 AS `is_active`,
           1 AS `sort_order`,
           NOW() AS `created_at`,
           NOW() AS `updated_at`
    UNION ALL
    SELECT 'واحد فروش و سفارشات',
           'استعلام قیمت، خرید دستگاه جدید، پیش‌فاکتور و هماهنگی تحویل تجهیزات',
           'round_robin', 0, 1, 2, NOW(), NOW()
    UNION ALL
    SELECT 'گارانتی و خدمات پس از فروش',
           'پیگیری پوشش ضمانت‌نامه، قطعات یدکی تحت گارانتی و تمدید قرارداد سرویس',
           'round_robin', 0, 1, 3, NOW(), NOW()
) AS `seed_depts`
WHERE NOT EXISTS (SELECT 1 FROM `ticket_departments`);

CREATE TABLE IF NOT EXISTS `ticket_department_user` (
    `id` BIGINT UNSIGNED NOT NULL AUTO_INCREMENT,
    `department_id` BIGINT UNSIGNED NOT NULL,
    `user_id` BIGINT UNSIGNED NOT NULL,
    `created_at` TIMESTAMP NULL DEFAULT NULL,
    `updated_at` TIMESTAMP NULL DEFAULT NULL,
    PRIMARY KEY (`id`),
    UNIQUE KEY `ticket_dept_user_unique` (`department_id`, `user_id`),
    CONSTRAINT `tdu_dept_fk` FOREIGN KEY (`department_id`) REFERENCES `ticket_departments` (`id`) ON DELETE CASCADE,
    CONSTRAINT `tdu_user_fk` FOREIGN KEY (`user_id`) REFERENCES `users` (`id`) ON DELETE CASCADE
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

CREATE TABLE IF NOT EXISTS `tickets` (
    `id` BIGINT UNSIGNED NOT NULL AUTO_INCREMENT,
    `tracking_code` VARCHAR(32) NOT NULL,
    `customer_id` BIGINT UNSIGNED NOT NULL,
    `customer_part_id` BIGINT UNSIGNED NULL,
    `department_id` BIGINT UNSIGNED NULL,
    `created_by_user_id` BIGINT UNSIGNED NULL,
    `assigned_to_user_id` BIGINT UNSIGNED NULL,
    `ticket_type` VARCHAR(40) NOT NULL DEFAULT 'general',
    `subject` VARCHAR(255) NOT NULL,
    `priority` VARCHAR(20) NOT NULL DEFAULT 'medium',
    `status` VARCHAR(30) NOT NULL DEFAULT 'open',
    `last_reply_at` TIMESTAMP NULL DEFAULT NULL,
    `closed_at` TIMESTAMP NULL DEFAULT NULL,
    `created_at` TIMESTAMP NULL DEFAULT NULL,
    `updated_at` TIMESTAMP NULL DEFAULT NULL,
    PRIMARY KEY (`id`),
    UNIQUE KEY `tickets_tracking_code_unique` (`tracking_code`),
    KEY `tickets_status_priority_idx` (`status`, `priority`),
    KEY `tickets_customer_status_idx` (`customer_id`, `status`),
    CONSTRAINT `tickets_customer_fk` FOREIGN KEY (`customer_id`) REFERENCES `customers` (`id`) ON DELETE CASCADE,
    CONSTRAINT `tickets_cp_fk` FOREIGN KEY (`customer_part_id`) REFERENCES `customer_parts` (`id`) ON DELETE SET NULL,
    CONSTRAINT `tickets_dept_fk` FOREIGN KEY (`department_id`) REFERENCES `ticket_departments` (`id`) ON DELETE SET NULL,
    CONSTRAINT `tickets_creator_fk` FOREIGN KEY (`created_by_user_id`) REFERENCES `users` (`id`) ON DELETE SET NULL,
    CONSTRAINT `tickets_assignee_fk` FOREIGN KEY (`assigned_to_user_id`) REFERENCES `users` (`id`) ON DELETE SET NULL
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

SET @col_exists := (
    SELECT COUNT(*) FROM INFORMATION_SCHEMA.COLUMNS
    WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'tickets' AND COLUMN_NAME = 'ticket_type'
);
SET @sql_stmt := IF(@col_exists = 0,
    'ALTER TABLE `tickets` ADD COLUMN `ticket_type` VARCHAR(40) NOT NULL DEFAULT ''general'' AFTER `assigned_to_user_id`',
    'SELECT "tickets.ticket_type already exists" AS status'
);
PREPARE stmt FROM @sql_stmt; EXECUTE stmt; DEALLOCATE PREPARE stmt;

CREATE TABLE IF NOT EXISTS `ticket_messages` (
    `id` BIGINT UNSIGNED NOT NULL AUTO_INCREMENT,
    `ticket_id` BIGINT UNSIGNED NOT NULL,
    `user_id` BIGINT UNSIGNED NULL,
    `sender_type` VARCHAR(20) NOT NULL DEFAULT 'staff',
    `body` TEXT NOT NULL,
    `is_internal_note` TINYINT(1) NOT NULL DEFAULT 0,
    `attachment_path` VARCHAR(255) NULL,
    `attachment_name` VARCHAR(255) NULL,
    `created_at` TIMESTAMP NULL DEFAULT NULL,
    `updated_at` TIMESTAMP NULL DEFAULT NULL,
    PRIMARY KEY (`id`),
    KEY `ticket_messages_ticket_created_idx` (`ticket_id`, `created_at`),
    CONSTRAINT `tm_ticket_fk` FOREIGN KEY (`ticket_id`) REFERENCES `tickets` (`id`) ON DELETE CASCADE,
    CONSTRAINT `tm_user_fk` FOREIGN KEY (`user_id`) REFERENCES `users` (`id`) ON DELETE SET NULL
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

-- ---------------------------------------------------------------------
-- ۹. ارتقای نسخه ۲.۴.۰ (قیمت واحد دستگاه، فروش چندقلمه و فاکتورها)
-- ---------------------------------------------------------------------

SET @col_exists := (
    SELECT COUNT(*) FROM INFORMATION_SCHEMA.COLUMNS
    WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'parts' AND COLUMN_NAME = 'unit_price'
);
SET @sql_stmt := IF(@col_exists = 0,
    'ALTER TABLE `parts` ADD COLUMN `unit_price` DECIMAL(15, 0) NOT NULL DEFAULT 0 AFTER `stock_quantity`',
    'SELECT "parts.unit_price already exists" AS status'
);
PREPARE stmt FROM @sql_stmt; EXECUTE stmt; DEALLOCATE PREPARE stmt;

CREATE TABLE IF NOT EXISTS `sales` (
    `id` BIGINT UNSIGNED NOT NULL AUTO_INCREMENT,
    `customer_id` BIGINT UNSIGNED NOT NULL,
    `user_id` BIGINT UNSIGNED NULL DEFAULT NULL,
    `sale_date` DATE NOT NULL,
    `status` VARCHAR(20) NOT NULL DEFAULT 'confirmed',
    `payment_status` VARCHAR(20) NOT NULL DEFAULT 'unpaid',
    `subtotal_amount` DECIMAL(15, 0) NOT NULL DEFAULT 0,
    `discount_amount` DECIMAL(15, 0) NOT NULL DEFAULT 0,
    `tax_amount` DECIMAL(15, 0) NOT NULL DEFAULT 0,
    `total_amount` DECIMAL(15, 0) NOT NULL DEFAULT 0,
    `paid_amount` DECIMAL(15, 0) NOT NULL DEFAULT 0,
    `notes` TEXT NULL,
    `created_at` TIMESTAMP NULL DEFAULT NULL,
    `updated_at` TIMESTAMP NULL DEFAULT NULL,
    PRIMARY KEY (`id`),
    KEY `sales_sale_date_idx` (`sale_date`),
    KEY `sales_status_idx` (`status`),
    KEY `sales_payment_status_idx` (`payment_status`),
    KEY `sales_customer_date_idx` (`customer_id`, `sale_date`),
    KEY `sales_user_date_idx` (`user_id`, `sale_date`),
    KEY `sales_status_date_idx` (`status`, `sale_date`),
    CONSTRAINT `sales_customer_fk` FOREIGN KEY (`customer_id`) REFERENCES `customers` (`id`) ON DELETE CASCADE,
    CONSTRAINT `sales_user_fk` FOREIGN KEY (`user_id`) REFERENCES `users` (`id`) ON DELETE SET NULL
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

CREATE TABLE IF NOT EXISTS `sale_items` (
    `id` BIGINT UNSIGNED NOT NULL AUTO_INCREMENT,
    `sale_id` BIGINT UNSIGNED NOT NULL,
    `part_id` BIGINT UNSIGNED NULL DEFAULT NULL,
    `customer_part_id` BIGINT UNSIGNED NULL DEFAULT NULL,
    `quantity` INT UNSIGNED NOT NULL DEFAULT 1,
    `unit_price` DECIMAL(15, 0) NOT NULL DEFAULT 0,
    `discount_amount` DECIMAL(15, 0) NOT NULL DEFAULT 0,
    `line_total` DECIMAL(15, 0) NOT NULL DEFAULT 0,
    `serial_number` VARCHAR(255) NULL DEFAULT NULL,
    `warranty_months` SMALLINT UNSIGNED NULL DEFAULT NULL,
    `notes` TEXT NULL,
    `created_at` TIMESTAMP NULL DEFAULT NULL,
    `updated_at` TIMESTAMP NULL DEFAULT NULL,
    PRIMARY KEY (`id`),
    KEY `sale_items_sale_part_idx` (`sale_id`, `part_id`),
    KEY `sale_items_part_id_idx` (`part_id`),
    KEY `sale_items_customer_part_id_idx` (`customer_part_id`),
    CONSTRAINT `sale_items_sale_fk` FOREIGN KEY (`sale_id`) REFERENCES `sales` (`id`) ON DELETE CASCADE,
    CONSTRAINT `sale_items_part_fk` FOREIGN KEY (`part_id`) REFERENCES `parts` (`id`) ON DELETE SET NULL,
    CONSTRAINT `sale_items_cp_fk` FOREIGN KEY (`customer_part_id`) REFERENCES `customer_parts` (`id`) ON DELETE SET NULL
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

CREATE TABLE IF NOT EXISTS `invoices` (
    `id` BIGINT UNSIGNED NOT NULL AUTO_INCREMENT,
    `sale_id` BIGINT UNSIGNED NOT NULL,
    `invoice_number` VARCHAR(40) NOT NULL,
    `issued_at` DATETIME NOT NULL,
    `due_date` DATE NULL DEFAULT NULL,
    `status` VARCHAR(20) NOT NULL DEFAULT 'issued',
    `notes` TEXT NULL,
    `created_by_user_id` BIGINT UNSIGNED NULL DEFAULT NULL,
    `created_at` TIMESTAMP NULL DEFAULT NULL,
    `updated_at` TIMESTAMP NULL DEFAULT NULL,
    PRIMARY KEY (`id`),
    UNIQUE KEY `invoices_invoice_number_unique` (`invoice_number`),
    KEY `invoices_status_idx` (`status`),
    KEY `invoices_sale_status_idx` (`sale_id`, `status`),
    KEY `invoices_issued_at_idx` (`issued_at`),
    KEY `invoices_creator_idx` (`created_by_user_id`),
    CONSTRAINT `invoices_sale_fk` FOREIGN KEY (`sale_id`) REFERENCES `sales` (`id`) ON DELETE CASCADE,
    CONSTRAINT `invoices_creator_fk` FOREIGN KEY (`created_by_user_id`) REFERENCES `users` (`id`) ON DELETE SET NULL
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

-- ---------------------------------------------------------------------
-- ۱۰. ارتقای نسخه ۲.۵.۰ و ۲.۵.۱ (متادیتای نشست‌های فعال، ۲۱ مجوز سیستمی و نسخه سامانه)
-- ---------------------------------------------------------------------

SET @pat_table_exists := (
    SELECT COUNT(*) FROM INFORMATION_SCHEMA.TABLES
    WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'personal_access_tokens'
);

SET @col_exists := (
    SELECT COUNT(*) FROM INFORMATION_SCHEMA.COLUMNS
    WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'personal_access_tokens' AND COLUMN_NAME = 'ip_address'
);
SET @sql_stmt := IF(@pat_table_exists > 0 AND @col_exists = 0,
    'ALTER TABLE `personal_access_tokens` ADD COLUMN `ip_address` VARCHAR(45) NULL DEFAULT NULL AFTER `abilities`',
    'SELECT "personal_access_tokens.ip_address skipped/exists" AS status'
);
PREPARE stmt FROM @sql_stmt; EXECUTE stmt; DEALLOCATE PREPARE stmt;

SET @col_exists := (
    SELECT COUNT(*) FROM INFORMATION_SCHEMA.COLUMNS
    WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'personal_access_tokens' AND COLUMN_NAME = 'user_agent'
);
SET @sql_stmt := IF(@pat_table_exists > 0 AND @col_exists = 0,
    'ALTER TABLE `personal_access_tokens` ADD COLUMN `user_agent` VARCHAR(512) NULL DEFAULT NULL AFTER `ip_address`',
    'SELECT "personal_access_tokens.user_agent skipped/exists" AS status'
);
PREPARE stmt FROM @sql_stmt; EXECUTE stmt; DEALLOCATE PREPARE stmt;

SET @col_exists := (
    SELECT COUNT(*) FROM INFORMATION_SCHEMA.COLUMNS
    WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'personal_access_tokens' AND COLUMN_NAME = 'device_name'
);
SET @sql_stmt := IF(@pat_table_exists > 0 AND @col_exists = 0,
    'ALTER TABLE `personal_access_tokens` ADD COLUMN `device_name` VARCHAR(120) NULL DEFAULT NULL AFTER `user_agent`',
    'SELECT "personal_access_tokens.device_name skipped/exists" AS status'
);
PREPARE stmt FROM @sql_stmt; EXECUTE stmt; DEALLOCATE PREPARE stmt;

SET @col_exists := (
    SELECT COUNT(*) FROM INFORMATION_SCHEMA.COLUMNS
    WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'personal_access_tokens' AND COLUMN_NAME = 'browser'
);
SET @sql_stmt := IF(@pat_table_exists > 0 AND @col_exists = 0,
    'ALTER TABLE `personal_access_tokens` ADD COLUMN `browser` VARCHAR(80) NULL DEFAULT NULL AFTER `device_name`',
    'SELECT "personal_access_tokens.browser skipped/exists" AS status'
);
PREPARE stmt FROM @sql_stmt; EXECUTE stmt; DEALLOCATE PREPARE stmt;

SET @col_exists := (
    SELECT COUNT(*) FROM INFORMATION_SCHEMA.COLUMNS
    WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'personal_access_tokens' AND COLUMN_NAME = 'platform'
);
SET @sql_stmt := IF(@pat_table_exists > 0 AND @col_exists = 0,
    'ALTER TABLE `personal_access_tokens` ADD COLUMN `platform` VARCHAR(80) NULL DEFAULT NULL AFTER `browser`',
    'SELECT "personal_access_tokens.platform skipped/exists" AS status'
);
PREPARE stmt FROM @sql_stmt; EXECUTE stmt; DEALLOCATE PREPARE stmt;

-- ۱۰-ب) ثبت کامل ۲۱ مجوز سیستمی و تخصیص خودکار به مدیر ارشد
INSERT IGNORE INTO `permissions` (`name`, `guard_name`, `created_at`, `updated_at`) VALUES
    ('customers.view', 'web', NOW(), NOW()),
    ('customers.create', 'web', NOW(), NOW()),
    ('customers.edit', 'web', NOW(), NOW()),
    ('customers.delete', 'web', NOW(), NOW()),
    ('customers.import', 'web', NOW(), NOW()),
    ('customers.export', 'web', NOW(), NOW()),
    ('parts.view', 'web', NOW(), NOW()),
    ('parts.manage', 'web', NOW(), NOW()),
    ('parts.assign', 'web', NOW(), NOW()),
    ('parts.history', 'web', NOW(), NOW()),
    ('tickets.view', 'web', NOW(), NOW()),
    ('tickets.reply', 'web', NOW(), NOW()),
    ('tickets.manage', 'web', NOW(), NOW()),
    ('sales.view', 'web', NOW(), NOW()),
    ('sales.create', 'web', NOW(), NOW()),
    ('sales.manage', 'web', NOW(), NOW()),
    ('sms.send', 'web', NOW(), NOW()),
    ('sms.logs', 'web', NOW(), NOW()),
    ('users.manage', 'web', NOW(), NOW()),
    ('users.sessions', 'web', NOW(), NOW()),
    ('settings.manage', 'web', NOW(), NOW());

INSERT IGNORE INTO `role_has_permissions` (`permission_id`, `role_id`)
SELECT p.`id`, r.`id`
FROM `permissions` p
CROSS JOIN `roles` r
WHERE p.`guard_name` = 'web'
  AND r.`name` = 'administrator'
  AND r.`guard_name` = 'web';

INSERT IGNORE INTO `model_has_permissions` (`permission_id`, `model_type`, `model_id`)
SELECT p.`id`, 'App\\Models\\User', u.`id`
FROM `permissions` p
CROSS JOIN `users` u
WHERE p.`guard_name` = 'web'
  AND (u.`user_type` = 'administrator' OR u.`email` = 'admin@crm.local');

-- ۱۰-ج) ثبت نسخه جاری سامانه در جدول settings
SET @settings_table_exists := (
    SELECT COUNT(*) FROM INFORMATION_SCHEMA.TABLES
    WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'settings'
);
SET @sql_stmt := IF(@settings_table_exists > 0,
    'INSERT INTO `settings` (`key`, `value`, `is_encrypted`, `created_at`, `updated_at`) VALUES (''app_version'', ''2.5.1'', 0, NOW(), NOW()) ON DUPLICATE KEY UPDATE `value` = ''2.5.1'', `updated_at` = NOW()',
    'SELECT "settings table skipped" AS status'
);
PREPARE stmt FROM @sql_stmt; EXECUTE stmt; DEALLOCATE PREPARE stmt;


