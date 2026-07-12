-- ============================================================
-- 07_data_cleaning_demo.sql
-- Demonstrates a realistic data-cleaning workflow: a staging table
-- with deliberately messy data (inconsistent email casing, missing
-- cities, stray whitespace) cleaned into a proper output table.
--
-- This is a standalone demo (customers_raw_demo -> customers_cleaned_demo)
-- so it doesn't touch the live `customers` table already used by every
-- other query in this project.
-- ============================================================

-- 1. Staging table with intentionally messy data
DROP TABLE IF EXISTS customers_raw_demo;
CREATE TABLE customers_raw_demo (
    customer_id     INT,
    first_name      VARCHAR(50),
    last_name       VARCHAR(50),
    email           VARCHAR(150),
    city            VARCHAR(100)
);

INSERT INTO customers_raw_demo (customer_id, first_name, last_name, email, city) VALUES
(1, 'Amal', 'Perera', 'Amal.Perera1@Gmail.com', 'Colombo'),
(2, 'Nisha', ' Fernando ', 'NISHA.FERNANDO@yahoo.com', NULL),
(3, 'Kasun', 'Silva', 'kasun.silva@gmail.com ', 'kandy'),      -- lowercase city, trailing space in email
(4, 'Dilani', 'Jayasuriya', 'Dilani.J@Hotmail.COM', 'Galle'),
(5, 'Ruwan', 'Bandara', 'ruwan.bandara@gmail.com', ''),        -- empty string instead of NULL
(6, 'Nadeesha', 'Wickrama', 'NADEESHA.W@Gmail.com', 'COLOMBO'), -- inconsistent casing on city too
(7, 'Chamara', 'Rathnayake', 'chamara.r@gmail.com', NULL),
(8, 'Sanduni', 'Perera', ' Sanduni.Perera@gmail.com', 'Negombo'); -- leading space in email

-- 2. Inspect the raw mess before cleaning (run manually to see the problem)
-- SELECT * FROM customers_raw_demo;
-- SELECT COUNT(*) FROM customers_raw_demo WHERE city IS NULL OR city = '';
-- SELECT COUNT(*) FROM customers_raw_demo WHERE email <> LOWER(TRIM(email));

-- 3. Cleaned output table
DROP TABLE IF EXISTS customers_cleaned_demo;
CREATE TABLE customers_cleaned_demo AS
SELECT
    customer_id,
    TRIM(first_name) AS first_name,
    TRIM(last_name) AS last_name,
    LOWER(TRIM(email)) AS email,                                   -- normalize casing + strip whitespace
    INITCAP(NULLIF(TRIM(city), '')) AS city_clean,                 -- '' and NULL both become NULL, then title-case
    COALESCE(INITCAP(NULLIF(TRIM(city), '')), 'Unknown') AS city   -- finally, default missing city to 'Unknown'
FROM customers_raw_demo;

-- 4. Verify the cleaning worked
SELECT * FROM customers_cleaned_demo ORDER BY customer_id;

-- Expected results:
--   - All emails lowercase, no leading/trailing whitespace
--   - All cities title-case ('kandy' -> 'Kandy', 'COLOMBO' -> 'Colombo')
--   - NULL and '' city values both become 'Unknown'
