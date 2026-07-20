# Retail Analytics -  Advanced PostgreSQL Project

A 10-table normalized retail database with realistic seeded data, advanced
SQL (window functions, CTEs, views, stored procedures, pivoting), business
analytics queries, and a hands-on query optimization investigation using
`EXPLAIN ANALYZE`.

Built on PostgreSQL (via [Supabase](https://supabase.com)).

## The problem this solves

A multi-store retailer selling across several cities generates data in every
corner of the business — sales, inventory, staff, suppliers, payments — but
that data is only useful if it can answer real operating questions:

- *Which customers are worth protecting, and which have already checked out?*
  (RFM segmentation, retention rate)
- *Are new customers actually sticking around after their first purchase?*
  (cohort retention)
- *Which products are profitable, not just popular?*
  (margin analysis - unit sales don't equal profit)
- *Is a store understocked on a fast-moving product right now?*
  (per-store inventory tracking)
- *Which products should be bundled or placed together?*
  (market basket analysis)
- *Is the database itself going to hold up as the business grows?*
  (query optimization, benchmarked rather than assumed)

This project builds the database and query layer that answers exactly
these questions - the kind of system a retail operations or analytics team
would actually run against day to day, not a toy dataset built to look busy.

## Schema

10 tables, normalized, with foreign keys and indexes on all join columns.
Full ER diagram: [`docs/er_diagram.md`](docs/er_diagram.md)

```
categories ─┐              suppliers ─┐
            ├─< products ─────────────┤
stores ─┬───┤                          
        ├─< employees                 
        ├─< orders >─ customers        
        ├─< inventory >─ products      
        └─────┐                        
order_items <─┴─ orders                
payments <──────── orders              
```

- **Dimension tables:** `customers`, `stores`, `categories`, `products`, `suppliers`, `employees`
- **Transaction tables:** `orders`, `order_items`, `payments`
- **Operational table:** `inventory` (stock per product, per store)

Full DDL: [`sql/01_schema.sql`](sql/01_schema.sql) + [`sql/04_schema_extension.sql`](sql/04_schema_extension.sql)

**Design notes:**
- `unit_price` is stored on both `products` and `order_items` deliberately -
  product prices change over time, but a historical order must reflect the
  price *at the time of sale*.
- `cost_price` on products enables margin/profit analysis (see `vw_product_profitability`).
- `inventory` is tracked per store, not globally — a Colombo store and a
  Kandy store can have different stock levels for the same product.
- `payments` is a separate table from `orders` (not just an amount column)
  to support realistic payment states - refunded, failed, multiple methods.
- Indexes were added on all foreign keys up front, based on expected
  join/filter patterns - later validated (and partially contradicted) with
  `EXPLAIN ANALYZE`, see below.

## Data

Synthetically generated but realistic in shape:
- 1,000 customers · 6 stores · 60 products · 8 categories · 10 suppliers · 30 employees
- ~8,000 orders · ~20,000 order line items · ~8,000 payments · 360 inventory records

Generation scripts: [`sql/02_seed_data.sql`](sql/02_seed_data.sql) + [`sql/05_seed_extension.sql`](sql/05_seed_extension.sql)

## Analytics queries

Core queries: [`sql/03_analytics_queries.sql`](sql/03_analytics_queries.sql)
Views, procedure, pivot, retention: [`sql/06_views_procedures_pivot.sql`](sql/06_views_procedures_pivot.sql)

| # | Query / Object | Business question | Key SQL concepts |
|---|---|---|---|
| 1 | RFM Segmentation | Who are our best vs. at-risk customers? | CTEs, `NTILE()`, `CASE` labeling |
| 2 | Cohort Retention | Do customers from a signup month keep buying? | `DATE_TRUNC`, cross-year month math |
| 3 | Revenue Trend | How is revenue growing month over month? | `SUM() OVER`, `LAG()` |
| 4 | Top Products per Category | Best sellers *within* each category | `RANK() PARTITION BY` |
| 5 | Customer LTV | Lifetime value & percentile standing per customer | empty `OVER()`, `PERCENT_RANK()` |
| 6 | Market Basket Analysis | Which products are frequently bought together? | self-join on `order_id` |
| 7 | Revenue by City | Which cities/regions drive the most revenue & AOV? | aggregation, derived metric |
| 8 | `vw_order_details` | Flattened, queryable order/line-item view | VIEW, multi-table JOIN |
| 9 | `vw_product_profitability` | Margin % and profit dollars per product | VIEW, LEFT JOIN, aggregation |
| 10 | `process_new_order()` | Atomic checkout: order + line item + payment + inventory | STORED PROCEDURE, transaction |
| 11 | Category Revenue Pivot | Monthly revenue broken out by category as columns | `FILTER (WHERE ...)` conditional aggregation |
| 12 | Customer Retention Rate | % of customers active in month N who return in N+1 | self-join on monthly activity |
| 13 | Data Cleaning Demo | Normalize messy emails/cities on a staging table | `TRIM`, `LOWER`, `INITCAP`, `COALESCE` |

## Visual analysis notebook

[`analysis/retail_analytics.ipynb`](analysis/retail_analytics.ipynb) connects directly
to the live Supabase database and reproduces the core queries with charts -
revenue trend, RFM segment breakdown, cohort retention heatmap, market basket
bar chart, city revenue, and LTV distribution.

**To run it:**
```bash
cd analysis
pip install -r requirements.txt
cp .env.example .env   # then fill in your Supabase connection string
jupyter notebook retail_analytics.ipynb
```
## Key findings (from this run)

- **Total revenue** across all completed orders: **4,572,554.10**
- **Best month:** June 2026, with **598,285.56** in revenue - the strongest single month in the dataset
- **Customer segments (RFM):** **126 Champions**, 364 At-Risk, 200 Lost/Inactive - the At-Risk group alone is nearly 3x the size of the Champions group, a clear signal for where a retention campaign would have the most impact
- **Top revenue city:** Kandy, generating **830,325.04** - worth investigating what's driving above-average performance there for potential expansion elsewhere
- **Most frequently bought-together pair:** Product 42 + Product 44 (bought together 22 times) - a direct candidate for bundling or "frequently bought together" cross-sell placement

*(Numbers reflect the live database at time of writing - since the seed data is randomly generated, exact figures will vary slightly on a fresh run; the analytical patterns and relative rankings will hold.)*

## Query optimization investigation

Rather than just adding indexes and assuming they help, this project tested
that assumption with `EXPLAIN ANALYZE`:

| Query type | Scan chosen | Execution time |
|---|---|---|
| Full-table aggregate (natural planner choice) | Seq Scan | 41.8 ms |
| Same query, indexes forced on | Index Scan | 57.0 ms (slower) |
| Selective single-customer lookup | Index Scan (natural) | 0.186 ms |

**Finding:** indexes made the full-table aggregate query *slower*, not
faster - Postgres's cost-based planner correctly preferred sequential scans
at this table size. Indexes proved their value on selective lookups instead,
where they were ~200x faster than the aggregate query.

Full writeup: [`docs/query_optimization_findings.md`](docs/query_optimization_findings.md)

## Known limitations (synthetic data)

- Order frequency is artificially uniform (~8 orders/customer) since it was
  generated by design rather than modeling organic behavior - a real dataset
  would show more variance, and RFM/LTV segmentation would be more spread out.
- Cohort retention numbers fluctuate rather than showing clean decay, since
  order dates were randomly distributed across each customer's lifetime
  rather than modeling genuine engagement drop-off.
- The main seed data is clean by construction. A standalone data-cleaning
  demonstration (`sql/07_data_cleaning_demo.sql`) shows the technique on a
  deliberately messy staging table instead - inconsistent email casing,
  missing/blank cities, stray whitespace - cleaned via `TRIM`, `LOWER`,
  `INITCAP`, and `COALESCE`, without altering the live tables used by every
  other query in this project.
- These are documented rather than hidden - acknowledging synthetic-data
  artifacts is part of demonstrating real analytical judgment.

## Tech stack

PostgreSQL 15+ · Supabase (hosting + SQL editor) · Python (pandas, matplotlib, SQLAlchemy)

## How to run

1. Create a free [Supabase](https://supabase.com) project (or any Postgres 15+ instance)
2. Run in order: `01_schema.sql` → `02_seed_data.sql` → `04_schema_extension.sql` → `05_seed_extension.sql`
3. Run any query from `03_analytics_queries.sql` or `06_views_procedures_pivot.sql`
4. Optionally, run the Python notebook in `analysis/` for visualizations
