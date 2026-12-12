# Kitchen Inventory & Sales Analytics (SQL)

A relational database and reporting project for tracking kitchen stock, menu profit margins, chef shift performance, and customer order trends.

## Schema Overview

- `chefs` — chef details, specialty, shift, hourly rate
- `customers` — registered customers and join dates
- `recipes` — 16 menu items with category, prep time, and selling price
- `ingredients` — 23 stock items with unit cost and reorder thresholds
- `recipe_ingredients` — many-to-many mapping of dishes to required ingredient quantities
- `orders` — customer orders with assigned chef, date, hour, status, payment method, and discount
- `order_items` — dishes and quantities inside each order
- `vw_chef_performance` — view summarizing completed orders and net revenue per chef

## Files

- `schema.sql` — table definitions, constraints, indexes, and view
- `data.sql` — sample dataset
- `reports.sql` — analytical queries covering inventory risk, prep-time profitability, shift cancellations, payment breakdowns, customer retention, and chef rankings

## Running Locally

Compatible with MySQL 8+, PostgreSQL, and SQLite 3.25+:

1. Run `schema.sql`
2. Run `data.sql`
3. Run queries in `reports.sql`