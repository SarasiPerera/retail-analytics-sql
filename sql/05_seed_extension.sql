-- =========================================
-- Seed Data: Suppliers, Employees, Payments, Inventory
-- Run after 04_schema_extension.sql
-- =========================================

-- Suppliers
INSERT INTO suppliers (supplier_name, contact_email, city, country) VALUES
('Ceylon Distributors Ltd', 'contact@ceylondist.lk', 'Colombo', 'Sri Lanka'),
('Island Wholesale Co', 'sales@islandwholesale.lk', 'Colombo', 'Sri Lanka'),
('Kandy Trading House', 'info@kandytrading.lk', 'Kandy', 'Sri Lanka'),
('Southern Supply Chain', 'orders@southernsupply.lk', 'Galle', 'Sri Lanka'),
('Global Import Partners', 'partners@globalimport.com', 'Singapore', 'Singapore'),
('Northern Goods Ltd', 'sales@northerngoods.lk', 'Jaffna', 'Sri Lanka'),
('Pacific Sourcing Group', 'contact@pacificsourcing.com', 'Colombo', 'Sri Lanka'),
('Metro Wholesale', 'info@metrowholesale.lk', 'Negombo', 'Sri Lanka'),
('Highland Suppliers', 'orders@highlandsuppliers.lk', 'Kurunegala', 'Sri Lanka'),
('Coastal Trade Co', 'sales@coastaltrade.lk', 'Galle', 'Sri Lanka');

-- Assign each product a supplier
UPDATE products
SET supplier_id = (floor(random() * 10) + 1)::int;

-- Employees (30, cycling evenly across 6 stores)
INSERT INTO employees (first_name, last_name, email, role, store_id, hire_date)
SELECT
    'Employee' || gs,
    'Staff' || gs,
    'employee' || gs || '@retailco.lk',
    (ARRAY['cashier','manager','sales_associate','stock_clerk'])[floor(random()*4+1)],
    ((gs - 1) % 6) + 1,
    (CURRENT_DATE - (random() * 1000)::int)
FROM generate_series(1, 30) AS gs;

-- Assign each order to a random employee at that order's store
UPDATE orders o
SET employee_id = (
    SELECT employee_id FROM employees e
    WHERE e.store_id = o.store_id
    ORDER BY random()
    LIMIT 1
);

-- Payments: one per order, amount matching the order's actual total
INSERT INTO payments (order_id, payment_method, amount, payment_date, payment_status)
SELECT
    o.order_id,
    (ARRAY['cash','card','mobile_wallet','bank_transfer'])[floor(random()*4+1)],
    order_totals.total_amount,
    o.order_date,
    CASE
        WHEN o.order_status = 'returned' THEN 'refunded'
        WHEN o.order_status = 'cancelled' THEN 'failed'
        ELSE 'completed'
    END
FROM orders o
JOIN (
    SELECT order_id, ROUND(SUM(quantity * unit_price * (1 - discount_pct / 100.0))::numeric, 2) AS total_amount
    FROM order_items
    GROUP BY order_id
) order_totals ON order_totals.order_id = o.order_id;

-- Inventory: every product stocked at every store
INSERT INTO inventory (product_id, store_id, quantity_in_stock, reorder_threshold, last_restocked_date)
SELECT
    p.product_id,
    s.store_id,
    (floor(random() * 200) + 5)::int,
    20,
    (CURRENT_DATE - (random() * 30)::int)
FROM products p
CROSS JOIN stores s;
