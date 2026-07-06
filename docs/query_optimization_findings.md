# Query Optimization Findings

## Investigation: Do the indexes actually help?

The schema defines indexes on all foreign keys and the `orders.order_date`
column (see `sql/01_schema.sql`). Rather than assume they help, this project
tested that assumption directly with `EXPLAIN ANALYZE`.

## Test 1 — Full aggregate query (Customer LTV), natural planner choice

```sql
EXPLAIN ANALYZE
SELECT c.customer_id, COUNT(DISTINCT o.order_id) AS total_orders,
       SUM(oi.quantity * oi.unit_price * (1 - oi.discount_pct / 100.0)) AS lifetime_value
FROM customers c
JOIN orders o ON o.customer_id = c.customer_id
JOIN order_items oi ON oi.order_id = o.order_id
WHERE o.order_status = 'completed'
GROUP BY c.customer_id;
```

**Result:** Postgres chose `Seq Scan` on all three tables (`customers`,
`orders`, `order_items`) — **not** the available indexes.

**Execution time: 41.8 ms**

## Test 2 — Same query, indexes forced on

```sql
SET enable_seqscan = OFF;
-- same query as above
SET enable_seqscan = ON;
```

**Result:** Postgres switched to `Index Scan` / `Index Only Scan` on all
three tables when sequential scans were disabled.

**Execution time: 57.0 ms — slower than the natural plan.**

## Test 3 — Selective single-customer lookup

```sql
EXPLAIN ANALYZE
SELECT * FROM orders WHERE customer_id = 500;
```

**Result:** Postgres naturally chose a `Bitmap Index Scan` using
`idx_orders_customer_id` — no forcing required.

**Execution time: 0.186 ms**

## Summary

| Query type | Scan chosen | Execution time |
|---|---|---|
| Full-table aggregate (natural) | Seq Scan | 41.8 ms |
| Full-table aggregate (indexes forced) | Index Scan | 57.0 ms |
| Selective single-customer lookup (natural) | Index Scan | 0.186 ms |

## Interpretation

Indexes are not universally faster — they carry random-I/O and heap-fetch
overhead per row. On a table small enough to fit comfortably in memory, a
straight-line sequential scan touching most/all rows can beat an index scan
that has to repeatedly jump between the index structure and the table heap.

Postgres's cost-based query planner correctly identified this and chose
sequential scans for the full-table aggregate query, despite indexes being
available. Forcing index usage via `enable_seqscan = OFF` made the query
**slower**, confirming the planner's original choice was correct — not an
oversight.

Indexes proved their value on the **selective lookup** query instead: fetching
one customer's ~8 orders out of ~7,000 completed orders is exactly the
low-selectivity scenario indexes are designed for, and Postgres used the
index automatically, with execution time roughly 200x faster than the
full-table aggregate.

**Takeaway:** index design should be driven by actual query patterns and
table size, not applied as a blanket rule. At production scale (millions of
rows), the full-table aggregate query would likely also shift to using
indexes automatically, since the sequential-scan cost grows linearly with
table size while index-scan cost grows much more slowly.
