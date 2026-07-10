-- ============================================================
-- Views, Stored Procedure, Pivot & Retention Queries
-- ============================================================


-- ============================================================
-- VIEW 1: Order Details (line-item level, flattened join)
-- ============================================================
CREATE OR REPLACE VIEW vw_order_details AS
SELECT
    o.order_id,
    o.order_date,
    o.order_status,
    c.customer_id,
    c.first_name || ' ' || c.last_name AS customer_name,
    s.store_name,
    s.city AS store_city,
    e.first_name || ' ' || e.last_name AS employee_name,
    p.product_name,
    cat.category_name,
    oi.quantity,
    oi.unit_price,
    oi.discount_pct,
    ROUND((oi.quantity * oi.unit_price * (1 - oi.discount_pct / 100.0))::numeric, 2) AS line_revenue
FROM orders o
JOIN customers c ON c.customer_id = o.customer_id
JOIN stores s ON s.store_id = o.store_id
LEFT JOIN employees e ON e.employee_id = o.employee_id
JOIN order_items oi ON oi.order_id = o.order_id
JOIN products p ON p.product_id = oi.product_id
JOIN categories cat ON cat.category_id = p.category_id;

-- Usage: SELECT * FROM vw_order_details LIMIT 10;


-- ============================================================
-- VIEW 2: Product Profitability
-- Closes the "product profitability" business analytics requirement
-- ============================================================
CREATE OR REPLACE VIEW vw_product_profitability AS
SELECT
    p.product_id,
    p.product_name,
    cat.category_name,
    p.unit_price,
    p.cost_price,
    ROUND((p.unit_price - p.cost_price)::numeric, 2) AS profit_per_unit,
    ROUND((100.0 * (p.unit_price - p.cost_price) / p.unit_price)::numeric, 1) AS margin_pct,
    COALESCE(SUM(oi.quantity), 0) AS total_units_sold,
    ROUND(COALESCE(SUM(oi.quantity * (oi.unit_price - p.cost_price) * (1 - oi.discount_pct / 100.0)), 0)::numeric, 2) AS total_profit
FROM products p
JOIN categories cat ON cat.category_id = p.category_id
LEFT JOIN order_items oi ON oi.product_id = p.product_id
LEFT JOIN orders o ON o.order_id = oi.order_id AND o.order_status = 'completed'
GROUP BY p.product_id, p.product_name, cat.category_name, p.unit_price, p.cost_price;

-- Usage: SELECT * FROM vw_product_profitability ORDER BY total_profit DESC LIMIT 10;


-- ============================================================
-- STORED PROCEDURE: Process a new order end-to-end
-- Inserts order + line item + payment, decrements inventory,
-- all as one atomic transaction.
-- ============================================================
CREATE OR REPLACE PROCEDURE process_new_order(
    p_customer_id INT,
    p_store_id INT,
    p_employee_id INT,
    p_product_id INT,
    p_quantity INT,
    p_payment_method VARCHAR
)
LANGUAGE plpgsql
AS $$
DECLARE
    v_order_id INT;
    v_unit_price NUMERIC;
    v_total NUMERIC;
BEGIN
    SELECT unit_price INTO v_unit_price FROM products WHERE product_id = p_product_id;

    INSERT INTO orders (customer_id, store_id, employee_id, order_date, order_status)
    VALUES (p_customer_id, p_store_id, p_employee_id, CURRENT_DATE, 'completed')
    RETURNING order_id INTO v_order_id;

    INSERT INTO order_items (order_id, product_id, quantity, unit_price, discount_pct)
    VALUES (v_order_id, p_product_id, p_quantity, v_unit_price, 0);

    v_total := v_unit_price * p_quantity;

    INSERT INTO payments (order_id, payment_method, amount, payment_date, payment_status)
    VALUES (v_order_id, p_payment_method, v_total, CURRENT_DATE, 'completed');

    UPDATE inventory
    SET quantity_in_stock = quantity_in_stock - p_quantity
    WHERE product_id = p_product_id AND store_id = p_store_id;

    RAISE NOTICE 'Order % created successfully, total: %', v_order_id, v_total;
END;
$$;

-- Usage: CALL process_new_order(1, 1, 1, 1, 2, 'card');


-- ============================================================
-- PIVOT QUERY: Monthly revenue by category
-- Uses FILTER (WHERE ...) for conditional aggregation — Postgres's
-- clean equivalent of SQL Server's PIVOT / MySQL's CASE WHEN pattern.
-- ============================================================
SELECT
    DATE_TRUNC('month', o.order_date) AS month,
    ROUND(SUM(oi.quantity * oi.unit_price * (1 - oi.discount_pct/100.0))
        FILTER (WHERE cat.category_name = 'Electronics')::numeric, 2) AS electronics,
    ROUND(SUM(oi.quantity * oi.unit_price * (1 - oi.discount_pct/100.0))
        FILTER (WHERE cat.category_name = 'Groceries')::numeric, 2) AS groceries,
    ROUND(SUM(oi.quantity * oi.unit_price * (1 - oi.discount_pct/100.0))
        FILTER (WHERE cat.category_name = 'Apparel')::numeric, 2) AS apparel,
    ROUND(SUM(oi.quantity * oi.unit_price * (1 - oi.discount_pct/100.0))
        FILTER (WHERE cat.category_name = 'Home & Kitchen')::numeric, 2) AS home_kitchen,
    ROUND(SUM(oi.quantity * oi.unit_price * (1 - oi.discount_pct/100.0))
        FILTER (WHERE cat.category_name = 'Beauty & Personal Care')::numeric, 2) AS beauty,
    ROUND(SUM(oi.quantity * oi.unit_price * (1 - oi.discount_pct/100.0))
        FILTER (WHERE cat.category_name = 'Sports & Outdoors')::numeric, 2) AS sports,
    ROUND(SUM(oi.quantity * oi.unit_price * (1 - oi.discount_pct/100.0))
        FILTER (WHERE cat.category_name = 'Toys & Games')::numeric, 2) AS toys,
    ROUND(SUM(oi.quantity * oi.unit_price * (1 - oi.discount_pct/100.0))
        FILTER (WHERE cat.category_name = 'Books & Stationery')::numeric, 2) AS books
FROM orders o
JOIN order_items oi ON oi.order_id = o.order_id
JOIN products p ON p.product_id = oi.product_id
JOIN categories cat ON cat.category_id = p.category_id
WHERE o.order_status = 'completed'
GROUP BY DATE_TRUNC('month', o.order_date)
ORDER BY month;


-- ============================================================
-- CUSTOMER RETENTION RATE (month N -> month N+1)
-- Self-join on customer monthly activity, distinct from the
-- fixed-cohort retention query in 03_analytics_queries.sql.
-- ============================================================
WITH monthly_customers AS (
    SELECT DISTINCT
        customer_id,
        DATE_TRUNC('month', order_date) AS active_month
    FROM orders
    WHERE order_status = 'completed'
),
retention_pairs AS (
    SELECT
        curr.active_month AS month,
        COUNT(DISTINCT curr.customer_id) AS active_customers,
        COUNT(DISTINCT next.customer_id) AS retained_next_month
    FROM monthly_customers curr
    LEFT JOIN monthly_customers next
        ON next.customer_id = curr.customer_id
        AND next.active_month = curr.active_month + INTERVAL '1 month'
    GROUP BY curr.active_month
)
SELECT
    month,
    active_customers,
    retained_next_month,
    ROUND(100.0 * retained_next_month / active_customers, 1) AS retention_rate_pct
FROM retention_pairs
ORDER BY month;
