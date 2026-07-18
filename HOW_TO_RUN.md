# How to Run This Project

## 1. Set up the database (Supabase)

1. Create a free project at https://supabase.com (Organization → New Project → pick a region)
2. Open the **SQL Editor** in the left sidebar
3. Run these files **in this exact order**, one at a time (wait for each to finish before running the next):

   | Order | File | What it does |
   |---|---|---|
   | 1 | `sql/01_schema.sql` | Creates the 6 core tables (customers, stores, products, categories, orders, order_items) |
   | 2 | `sql/02_seed_data.sql` | Populates the core tables with realistic sample data |
   | 3 | `sql/04_schema_extension.sql` | Adds Suppliers, Employees, Payments, Inventory tables |
   | 4 | `sql/05_seed_extension.sql` | Populates the new tables |
   | 5 | `sql/06_views_procedures_pivot.sql` | Creates views, the stored procedure, and runs the pivot/retention queries |

4. You'll see a few Supabase warnings along the way (about RLS, destructive operations, missing WHERE clauses) — these are expected and explained inline as comments in the SQL files. It's safe to proceed through them for this project.

## 2. Explore the analytics queries

Everything in `sql/03_analytics_queries.sql` and `sql/06_views_procedures_pivot.sql` can be run directly in the Supabase SQL Editor — RFM segmentation, cohort retention, revenue trends, top products, LTV, market basket analysis, and more. Each query has a comment explaining the business question it answers.

## 3. Run the Python analysis notebook (optional, for charts)

The notebook connects to your live Supabase database and generates visualizations for the core queries.

```bash
cd analysis
pip install -r requirements.txt
cp .env.example .env
```

Then open `.env` and paste in your real Supabase connection string:
- In Supabase: **Project Settings → Database → Connection string** (use the URI format)
- It looks like: `postgresql://postgres:YOUR_PASSWORD@db.YOUR_PROJECT_REF.supabase.co:5432/postgres`

Then run:
```bash
jupyter notebook retail_analytics.ipynb
```
Run all cells top to bottom.

## 4. View the ER diagram

Open `docs/er_diagram.md` — it contains a Mermaid diagram that renders automatically on GitHub, or you can paste it into https://mermaid.live to view/export it.

## 5. Read the query optimization findings

`docs/query_optimization_findings.md` has the full `EXPLAIN ANALYZE` investigation — a benchmarked comparison of sequential scans vs. index scans, with a genuinely interesting finding (indexes made one query *slower*).

## Project structure

```
retail-analytics-sql/
├── HOW_TO_RUN.md                   <- you are here
├── README.md                       <- full project write-up
├── .gitignore
├── sql/
│   ├── 01_schema.sql
│   ├── 02_seed_data.sql
│   ├── 03_analytics_queries.sql
│   ├── 04_schema_extension.sql
│   ├── 05_seed_extension.sql
│   └── 06_views_procedures_pivot.sql
├── docs/
│   ├── er_diagram.md
│   └── query_optimization_findings.md
└── analysis/
    ├── retail_analytics.ipynb
    ├── requirements.txt
    └── .env.example
```

## Deploying to GitHub

```bash
git init
git add .
git commit -m "Initial commit: retail analytics SQL project"
git branch -M main
git remote add origin https://github.com/YOUR_USERNAME/retail-analytics-sql.git
git push -u origin main
```
