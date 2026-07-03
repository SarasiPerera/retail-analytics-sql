-- =========================================
-- Seed Data: Categories
-- =========================================
INSERT INTO categories (category_name) VALUES
('Electronics'), ('Groceries'), ('Apparel'), ('Home & Kitchen'),
('Beauty & Personal Care'), ('Sports & Outdoors'), ('Toys & Games'), ('Books & Stationery');

-- =========================================
-- Seed Data: Stores
-- =========================================
INSERT INTO stores (store_name, city, region, opened_date) VALUES
('Downtown Flagship', 'Colombo', 'Western', '2020-01-15'),
('Kandy Central', 'Kandy', 'Central', '2020-06-01'),
('Galle Fort Branch', 'Galle', 'Southern', '2021-03-10'),
('Negombo Beachside', 'Negombo', 'Western', '2021-09-20'),
('Jaffna North', 'Jaffna', 'Northern', '2022-02-14'),
('Kurunegala Hub', 'Kurunegala', 'North Western', '2022-11-05');

-- =========================================
-- Seed Data: Products (60 items across 8 categories)
-- =========================================
INSERT INTO products (product_name, category_id, unit_price, cost_price)
SELECT
    'Product ' || gs,
    ((gs - 1) % 8) + 1,
    ROUND((random() * 190 + 10)::numeric, 2),
    0
FROM generate_series(1, 60) AS gs;

-- cost_price = 55-75% of unit_price (realistic retail margin)
UPDATE products
SET cost_price = ROUND((unit_price * (0.55 + random() * 0.20))::numeric, 2);

-- =========================================
-- Seed Data: Customers (1,000, signup spread over last 2 years)
-- =========================================
INSERT INTO customers (first_name, last_name, email, signup_date, city, region)
SELECT
    'Customer' || gs,
    'Lastname' || gs,
    'customer' || gs || '@example.com',
    (CURRENT_DATE - (random() * 730)::int),
    (ARRAY['Colombo','Kandy','Galle','Negombo','Jaffna','Kurunegala'])[floor(random()*6+1)],
    (ARRAY['Western','Central','Southern','Western','Northern','North Western'])[floor(random()*6+1)]
FROM generate_series(1, 1000) AS gs;

-- =========================================
-- Seed Data: Orders (~8,000, dated after each customer's signup)
-- =========================================
INSERT INTO orders (customer_id, store_id, order_date, order_status)
SELECT
    c.customer_id,
    (floor(random() * 6) + 1)::int,
    (c.signup_date + (random() * (CURRENT_DATE - c.signup_date))::int),
    CASE
        WHEN random() < 0.85 THEN 'completed'
        WHEN random() < 0.95 THEN 'returned'
        ELSE 'cancelled'
    END
FROM (
    SELECT customer_id, signup_date FROM customers ORDER BY random() LIMIT 1000
) c
CROSS JOIN generate_series(1, 8);

-- =========================================
-- Seed Data: Order Items (~20,000, 1-4 line items per order)
-- NOTE: product_id is computed as a plain column in the CTE (not via a
-- correlated subquery with ORDER BY random() LIMIT 1) to avoid a Postgres
-- planner quirk that can reuse a single random pick across multiple rows,
-- causing artificial concentration of sales into one product.
-- =========================================
WITH order_item_counts AS (
    SELECT order_id, (floor(random() * 4) + 1)::int AS item_count
    FROM orders
),
expanded AS (
    SELECT
        oc.order_id,
        gs.item_num,
        (floor(random() * 60) + 1)::int AS product_id
    FROM order_item_counts oc
    CROSS JOIN LATERAL generate_series(1, oc.item_count) AS gs(item_num)
)
INSERT INTO order_items (order_id, product_id, quantity, unit_price, discount_pct)
SELECT
    e.order_id,
    e.product_id,
    (floor(random() * 4) + 1)::int,
    p.unit_price,
    CASE WHEN random() < 0.15 THEN ROUND((random() * 20)::numeric, 2) ELSE 0 END
FROM expanded e
JOIN products p ON p.product_id = e.product_id;
