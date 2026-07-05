-- ============================================================
-- Advanced Retail Analytics Queries
-- Database: PostgreSQL (tested on Supabase)
-- ============================================================


-- ============================================================
-- 1. RFM CUSTOMER SEGMENTATION
-- Business question: Which customers are our best (recent, frequent,
-- big spenders) vs. at-risk (haven't purchased in a while)?
-- Concepts: CTEs, NTILE() window function, CASE-based labeling
-- ============================================================
WITH customer_metrics AS (
    SELECT
        c.customer_id,
        c.first_name || ' ' || c.last_name AS customer_name,
        CURRENT_DATE - MAX(o.order_date) AS recency_days,
        COUNT(DISTINCT o.order_id) AS frequency,
        SUM(oi.quantity * oi.unit_price * (1 - oi.discount_pct / 100.0)) AS monetary
    FROM customers c
    JOIN orders o ON o.customer_id = c.customer_id
    JOIN order_items oi ON oi.order_id = o.order_id
    WHERE o.order_status = 'completed'
    GROUP BY c.customer_id, c.first_name, c.last_name
),
rfm_scores AS (
    SELECT
        *,
        NTILE(5) OVER (ORDER BY recency_days DESC) AS r_score,  -- fewer days = more recent = higher score
        NTILE(5) OVER (ORDER BY frequency ASC) AS f_score,
        NTILE(5) OVER (ORDER BY monetary ASC) AS m_score
    FROM customer_metrics
)
SELECT
    customer_id,
    customer_name,
    recency_days,
    frequency,
    ROUND(monetary::numeric, 2) AS monetary,
    r_score, f_score, m_score,
    (r_score + f_score + m_score) AS rfm_total,
    CASE
        WHEN (r_score + f_score + m_score) >= 13 THEN 'Champion'
        WHEN (r_score + f_score + m_score) >= 10 THEN 'Loyal Customer'
        WHEN (r_score + f_score + m_score) >= 7  THEN 'At Risk'
        ELSE 'Lost / Inactive'
    END AS segment
FROM rfm_scores
ORDER BY rfm_total DESC;


-- ============================================================
-- 2. COHORT RETENTION ANALYSIS
-- Business question: Of customers who signed up in a given month,
-- what % are still placing orders 1, 2, 3+ months later?
-- Concepts: DATE_TRUNC, CTEs, cross-year-safe month-diff math
-- ============================================================
WITH cohorts AS (
    SELECT customer_id, DATE_TRUNC('month', signup_date) AS cohort_month
    FROM customers
),
orders_with_cohort AS (
    SELECT
        o.customer_id,
        c.cohort_month,
        (EXTRACT(YEAR FROM o.order_date) - EXTRACT(YEAR FROM c.cohort_month)) * 12
            + (EXTRACT(MONTH FROM o.order_date) - EXTRACT(MONTH FROM c.cohort_month)) AS month_number
    FROM orders o
    JOIN cohorts c ON c.customer_id = o.customer_id
    WHERE o.order_status = 'completed'
),
cohort_size AS (
    SELECT cohort_month, COUNT(DISTINCT customer_id) AS num_customers
    FROM cohorts
    GROUP BY cohort_month
),
retention AS (
    SELECT cohort_month, month_number, COUNT(DISTINCT customer_id) AS active_customers
    FROM orders_with_cohort
    WHERE month_number BETWEEN 0 AND 6
    GROUP BY cohort_month, month_number
)
SELECT
    r.cohort_month,
    cs.num_customers AS cohort_size,
    r.month_number,
    r.active_customers,
    ROUND(100.0 * r.active_customers / cs.num_customers, 1) AS retention_pct
FROM retention r
JOIN cohort_size cs ON cs.cohort_month = r.cohort_month
ORDER BY r.cohort_month, r.month_number;


-- ============================================================
-- 3. RUNNING REVENUE TOTALS + MONTH-OVER-MONTH GROWTH
-- Business question: How is revenue trending, and what's the
-- % change month over month?
-- Concepts: SUM() OVER (running total), LAG() (prior-row compare)
-- ============================================================
WITH monthly_revenue AS (
    SELECT
        DATE_TRUNC('month', o.order_date) AS month,
        SUM(oi.quantity * oi.unit_price * (1 - oi.discount_pct / 100.0)) AS revenue
    FROM orders o
    JOIN order_items oi ON o.order_id = oi.order_id
    WHERE o.order_status = 'completed'
    GROUP BY DATE_TRUNC('month', o.order_date)
)
SELECT
    month,
    ROUND(revenue::numeric, 2) AS revenue,
    ROUND(SUM(revenue) OVER (ORDER BY month)::numeric, 2) AS running_total,
    ROUND(LAG(revenue) OVER (ORDER BY month)::numeric, 2) AS prev_month_revenue,
    ROUND(
        100.0 * (revenue - LAG(revenue) OVER (ORDER BY month)) / NULLIF(LAG(revenue) OVER (ORDER BY month), 0),
        1
    ) AS mom_growth_pct
FROM monthly_revenue
ORDER BY month;


-- ============================================================
-- 4. TOP 3 PRODUCTS PER CATEGORY
-- Business question: What are the best-selling products WITHIN
-- each category (not just overall top sellers)?
-- Concepts: RANK() PARTITION BY, filtering on a window function
-- via an outer query (can't filter in the same WHERE it's computed in)
-- ============================================================
WITH product_sales AS (
    SELECT
        p.product_id,
        p.product_name,
        cat.category_name,
        SUM(oi.quantity) AS units_sold,
        ROUND(SUM(oi.quantity * oi.unit_price * (1 - oi.discount_pct / 100.0))::numeric, 2) AS revenue
    FROM order_items oi
    JOIN orders o ON o.order_id = oi.order_id
    JOIN products p ON p.product_id = oi.product_id
    JOIN categories cat ON cat.category_id = p.category_id
    WHERE o.order_status = 'completed'
    GROUP BY p.product_id, p.product_name, cat.category_name
),
ranked_products AS (
    SELECT *, RANK() OVER (PARTITION BY category_name ORDER BY revenue DESC) AS revenue_rank
    FROM product_sales
)
SELECT category_name, product_name, units_sold, revenue, revenue_rank
FROM ranked_products
WHERE revenue_rank <= 3
ORDER BY category_name, revenue_rank;


-- ============================================================
-- 5. CUSTOMER LIFETIME VALUE (LTV) + PERCENTILE RANKING
-- Business question: How much revenue has each customer generated,
-- and how do they compare to the average / rest of the base?
-- Concepts: empty OVER() for population average, PERCENT_RANK()
-- ============================================================
WITH customer_ltv AS (
    SELECT
        c.customer_id,
        c.first_name || ' ' || c.last_name AS customer_name,
        c.signup_date,
        COUNT(DISTINCT o.order_id) AS total_orders,
        ROUND(SUM(oi.quantity * oi.unit_price * (1 - oi.discount_pct / 100.0))::numeric, 2) AS lifetime_value
    FROM customers c
    JOIN orders o ON o.customer_id = c.customer_id
    JOIN order_items oi ON oi.order_id = o.order_id
    WHERE o.order_status = 'completed'
    GROUP BY c.customer_id, c.first_name, c.last_name, c.signup_date
)
SELECT
    customer_id,
    customer_name,
    signup_date,
    total_orders,
    lifetime_value,
    ROUND(AVG(lifetime_value) OVER ()::numeric, 2) AS avg_customer_ltv,
    ROUND((lifetime_value - AVG(lifetime_value) OVER ())::numeric, 2) AS diff_from_avg,
    ROUND((100 * PERCENT_RANK() OVER (ORDER BY lifetime_value))::numeric, 1) AS percentile_rank
FROM customer_ltv
ORDER BY lifetime_value DESC;


-- ============================================================
-- 6. MARKET BASKET ANALYSIS (products frequently bought together)
-- Business question: Which product pairs are commonly purchased in the
-- same order? Useful for bundling, cross-sell recommendations, and
-- store layout decisions.
-- Concepts: self-join on order_items via order_id, with product_id_a <
-- product_id_b to avoid counting each pair twice (A,B) and (B,A)
-- ============================================================
SELECT
    p1.product_name AS product_a,
    p2.product_name AS product_b,
    COUNT(*) AS times_bought_together
FROM order_items oi1
JOIN order_items oi2
    ON oi1.order_id = oi2.order_id
    AND oi1.product_id < oi2.product_id
JOIN products p1 ON p1.product_id = oi1.product_id
JOIN products p2 ON p2.product_id = oi2.product_id
JOIN orders o ON o.order_id = oi1.order_id
WHERE o.order_status = 'completed'
GROUP BY p1.product_name, p2.product_name
ORDER BY times_bought_together DESC
LIMIT 20;


-- ============================================================
-- 7. REVENUE AND AVERAGE ORDER VALUE BY CITY
-- Business question: Which cities/regions drive the most revenue, and
-- do customers there spend more per order on average?
-- Concepts: simple aggregation, derived metric (AOV)
-- ============================================================
SELECT
    c.city,
    c.region,
    COUNT(DISTINCT o.order_id) AS total_orders,
    ROUND(SUM(oi.quantity * oi.unit_price * (1 - oi.discount_pct / 100.0))::numeric, 2) AS total_revenue,
    ROUND(
        (SUM(oi.quantity * oi.unit_price * (1 - oi.discount_pct / 100.0)) / COUNT(DISTINCT o.order_id))::numeric,
        2
    ) AS avg_order_value
FROM customers c
JOIN orders o ON o.customer_id = c.customer_id AND o.order_status = 'completed'
JOIN order_items oi ON oi.order_id = o.order_id
GROUP BY c.city, c.region
ORDER BY total_revenue DESC;


-- ============================================================
-- 8. QUERY OPTIMIZATION: SELECTIVE LOOKUP (index used naturally)
-- Demonstrates that indexes shine for selective single-row-group
-- lookups, unlike full-table aggregate queries above.
-- See docs/query_optimization_findings.md for the full EXPLAIN
-- ANALYZE investigation and results.
-- ============================================================
EXPLAIN ANALYZE
SELECT * FROM orders WHERE customer_id = 500;
