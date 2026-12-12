-- Low-stock ingredients and the menu revenue they put at risk
WITH AffectedDishRevenue AS (
    SELECT
        ri.ingredient_id,
        r.recipe_name,
        COALESCE(SUM(CASE WHEN o.status = 'Completed'
            THEN oi.quantity * oi.unit_price * (1 - o.discount_pct / 100.0) ELSE 0 END), 0) AS dish_revenue
    FROM recipe_ingredients ri
    JOIN recipes r ON ri.recipe_id = r.recipe_id
    LEFT JOIN order_items oi ON r.recipe_id = oi.recipe_id
    LEFT JOIN orders o ON oi.order_id = o.order_id
    GROUP BY ri.ingredient_id, r.recipe_name
)
SELECT
    i.ingredient_name,
    i.stock_qty,
    i.reorder_level,
    i.unit,
    adr.recipe_name AS impacted_dish,
    ROUND(adr.dish_revenue, 2) AS historical_dish_revenue
FROM ingredients i
JOIN AffectedDishRevenue adr ON i.ingredient_id = adr.ingredient_id
WHERE i.stock_qty <= i.reorder_level
ORDER BY historical_dish_revenue DESC, i.stock_qty ASC;

-- Dish gross profit compared against prep time (profit per minute on the stove)
SELECT
    r.recipe_name,
    r.category,
    r.prep_time_min,
    r.price,
    ROUND(SUM(ri.qty_required * i.unit_cost), 2) AS ingredient_cost,
    ROUND(r.price - SUM(ri.qty_required * i.unit_cost), 2) AS gross_profit,
    ROUND((r.price - SUM(ri.qty_required * i.unit_cost)) / r.prep_time_min, 2) AS profit_per_prep_min
FROM recipes r
JOIN recipe_ingredients ri ON r.recipe_id = ri.recipe_id
JOIN ingredients i ON ri.ingredient_id = i.ingredient_id
GROUP BY r.recipe_id, r.recipe_name, r.category, r.prep_time_min, r.price
ORDER BY profit_per_prep_min DESC;

-- Top 2 dishes in each menu category by units sold
WITH DishSales AS (
    SELECT
        r.category,
        r.recipe_name,
        SUM(oi.quantity) AS units_sold,
        ROUND(SUM(oi.quantity * oi.unit_price * (1 - o.discount_pct / 100.0)), 2) AS net_revenue
    FROM recipes r
    JOIN order_items oi ON r.recipe_id = oi.recipe_id
    JOIN orders o ON oi.order_id = o.order_id
    WHERE o.status = 'Completed'
    GROUP BY r.category, r.recipe_id, r.recipe_name
),
RankedDishes AS (
    SELECT
        category,
        recipe_name,
        units_sold,
        net_revenue,
        ROW_NUMBER() OVER (PARTITION BY category ORDER BY units_sold DESC, net_revenue DESC) AS cat_rank
    FROM DishSales
)
SELECT category, cat_rank, recipe_name, units_sold, net_revenue
FROM RankedDishes
WHERE cat_rank <= 2
ORDER BY category, cat_rank;

-- Lost revenue from cancelled orders broken down by meal shift
SELECT
    CASE
        WHEN o.order_hour BETWEEN 6 AND 11 THEN 'Morning'
        WHEN o.order_hour BETWEEN 12 AND 16 THEN 'Afternoon'
        ELSE 'Evening'
    END AS meal_shift,
    COUNT(DISTINCT o.order_id) AS cancelled_orders,
    ROUND(SUM(oi.quantity * oi.unit_price * (1 - o.discount_pct / 100.0)), 2) AS lost_revenue
FROM orders o
JOIN order_items oi ON o.order_id = oi.order_id
WHERE o.status = 'Cancelled'
GROUP BY meal_shift
ORDER BY lost_revenue DESC;

-- Daily sales and cumulative running revenue
WITH DailySales AS (
    SELECT
        o.order_date,
        COUNT(DISTINCT o.order_id) AS completed_orders,
        ROUND(SUM(oi.quantity * oi.unit_price * (1 - o.discount_pct / 100.0)), 2) AS daily_revenue
    FROM orders o
    JOIN order_items oi ON o.order_id = oi.order_id
    WHERE o.status = 'Completed'
    GROUP BY o.order_date
)
SELECT
    order_date,
    completed_orders,
    daily_revenue,
    ROUND(SUM(daily_revenue) OVER (ORDER BY order_date), 2) AS running_total
FROM DailySales
ORDER BY order_date;

-- Chef ranking within each shift
WITH ChefRevenue AS (
    SELECT
        ch.chef_id,
        ch.chef_name,
        ch.shift,
        COUNT(DISTINCT o.order_id) AS completed_orders,
        ROUND(COALESCE(SUM(oi.quantity * oi.unit_price * (1 - o.discount_pct / 100.0)), 0), 2) AS net_revenue
    FROM chefs ch
    LEFT JOIN orders o ON ch.chef_id = o.chef_id AND o.status = 'Completed'
    LEFT JOIN order_items oi ON o.order_id = oi.order_id
    GROUP BY ch.chef_id, ch.chef_name, ch.shift
)
SELECT
    shift,
    chef_name,
    completed_orders,
    net_revenue,
    DENSE_RANK() OVER (PARTITION BY shift ORDER BY net_revenue DESC) AS shift_rank
FROM ChefRevenue
ORDER BY shift, shift_rank;

-- Payment method split and average discount on completed orders
SELECT
    o.payment_method,
    COUNT(DISTINCT o.order_id) AS order_count,
    ROUND(AVG(o.discount_pct), 2) AS avg_discount_pct,
    ROUND(SUM(oi.quantity * oi.unit_price * (1 - o.discount_pct / 100.0)), 2) AS collected_revenue
FROM orders o
JOIN order_items oi ON o.order_id = oi.order_id
WHERE o.status = 'Completed'
GROUP BY o.payment_method
ORDER BY collected_revenue DESC;

-- High-performing categories (500+ in net revenue)
SELECT
    r.category,
    COUNT(DISTINCT o.order_id) AS order_count,
    SUM(oi.quantity) AS units_sold,
    ROUND(SUM(oi.quantity * oi.unit_price * (1 - o.discount_pct / 100.0)), 2) AS category_revenue
FROM recipes r
JOIN order_items oi ON r.recipe_id = oi.recipe_id
JOIN orders o ON oi.order_id = o.order_id
WHERE o.status = 'Completed'
GROUP BY r.category
HAVING SUM(oi.quantity * oi.unit_price * (1 - o.discount_pct / 100.0)) >= 500
ORDER BY category_revenue DESC;

-- Customer spend and repeat frequency tiers
SELECT
    c.customer_id,
    c.full_name,
    c.city,
    COUNT(DISTINCT o.order_id) AS completed_orders,
    ROUND(COALESCE(SUM(oi.quantity * oi.unit_price * (1 - o.discount_pct / 100.0)), 0), 2) AS total_spent,
    CASE
        WHEN COUNT(DISTINCT o.order_id) >= 3 THEN 'Loyal'
        WHEN COUNT(DISTINCT o.order_id) = 2 THEN 'Repeat'
        WHEN COUNT(DISTINCT o.order_id) = 1 THEN 'One-Time'
        ELSE 'Inactive'
    END AS segment
FROM customers c
LEFT JOIN orders o ON c.customer_id = o.customer_id AND o.status = 'Completed'
LEFT JOIN order_items oi ON o.order_id = oi.order_id
GROUP BY c.customer_id, c.full_name, c.city
ORDER BY total_spent DESC;

-- Registered customers who have not ordered yet
SELECT
    c.customer_id,
    c.full_name,
    c.email,
    c.city,
    c.joined_date
FROM customers c
LEFT JOIN orders o ON c.customer_id = o.customer_id
WHERE o.order_id IS NULL
ORDER BY c.joined_date;

-- Ingredient usage across all completed orders
SELECT
    i.ingredient_name,
    i.unit,
    ROUND(SUM(oi.quantity * ri.qty_required), 2) AS total_used,
    ROUND(SUM(oi.quantity * ri.qty_required * i.unit_cost), 2) AS total_cost
FROM order_items oi
JOIN orders o ON oi.order_id = o.order_id
JOIN recipe_ingredients ri ON oi.recipe_id = ri.recipe_id
JOIN ingredients i ON ri.ingredient_id = i.ingredient_id
WHERE o.status = 'Completed'
GROUP BY i.ingredient_id, i.ingredient_name, i.unit
ORDER BY total_cost DESC;

-- Menu items priced above average
SELECT
    recipe_name,
    category,
    price,
    ROUND(price - (SELECT AVG(price) FROM recipes), 2) AS above_avg_by
FROM recipes
WHERE price > (SELECT AVG(price) FROM recipes)
ORDER BY price DESC;

-- Chef average ticket size from summary view
SELECT
    chef_name,
    specialty,
    shift,
    completed_orders,
    total_dishes_served,
    net_revenue,
    ROUND(CASE WHEN completed_orders > 0 THEN net_revenue / completed_orders ELSE 0 END, 2) AS avg_order_value
FROM vw_chef_performance
ORDER BY net_revenue DESC;