DROP VIEW IF EXISTS vw_chef_performance;
DROP TABLE IF EXISTS order_items;
DROP TABLE IF EXISTS orders;
DROP TABLE IF EXISTS recipe_ingredients;
DROP TABLE IF EXISTS ingredients;
DROP TABLE IF EXISTS recipes;
DROP TABLE IF EXISTS customers;
DROP TABLE IF EXISTS chefs;

CREATE TABLE chefs (
    chef_id          INT PRIMARY KEY,
    chef_name        VARCHAR(80) NOT NULL,
    specialty        VARCHAR(60) NOT NULL,
    experience_years INT NOT NULL CHECK (experience_years >= 0),
    shift            VARCHAR(20) NOT NULL CHECK (shift IN ('Morning', 'Afternoon', 'Evening')),
    hourly_rate      DECIMAL(8, 2) NOT NULL CHECK (hourly_rate > 0)
);

CREATE TABLE customers (
    customer_id INT PRIMARY KEY,
    full_name   VARCHAR(100) NOT NULL,
    email       VARCHAR(120) NOT NULL UNIQUE,
    city        VARCHAR(60) NOT NULL,
    joined_date DATE NOT NULL
);

CREATE TABLE recipes (
    recipe_id     INT PRIMARY KEY,
    recipe_name   VARCHAR(80) NOT NULL UNIQUE,
    category      VARCHAR(40) NOT NULL CHECK (category IN ('Beverage', 'Dessert', 'Fast Food', 'Indian Main', 'Snack')),
    prep_time_min INT NOT NULL CHECK (prep_time_min > 0),
    price         DECIMAL(8, 2) NOT NULL CHECK (price > 0),
    is_vegetarian BOOLEAN NOT NULL DEFAULT TRUE
);

CREATE TABLE ingredients (
    ingredient_id   INT PRIMARY KEY,
    ingredient_name VARCHAR(80) NOT NULL UNIQUE,
    unit            VARCHAR(20) NOT NULL,
    unit_cost       DECIMAL(8, 2) NOT NULL CHECK (unit_cost >= 0),
    stock_qty       DECIMAL(10, 2) NOT NULL CHECK (stock_qty >= 0),
    reorder_level   DECIMAL(10, 2) NOT NULL CHECK (reorder_level >= 0)
);

CREATE TABLE recipe_ingredients (
    recipe_id     INT NOT NULL,
    ingredient_id INT NOT NULL,
    qty_required  DECIMAL(8, 2) NOT NULL CHECK (qty_required > 0),
    PRIMARY KEY (recipe_id, ingredient_id),
    FOREIGN KEY (recipe_id) REFERENCES recipes(recipe_id) ON DELETE CASCADE,
    FOREIGN KEY (ingredient_id) REFERENCES ingredients(ingredient_id) ON DELETE RESTRICT
);

CREATE TABLE orders (
    order_id       INT PRIMARY KEY,
    customer_id    INT NOT NULL,
    chef_id        INT NOT NULL,
    order_date     DATE NOT NULL,
    order_hour     INT NOT NULL CHECK (order_hour BETWEEN 0 AND 23),
    status         VARCHAR(20) NOT NULL CHECK (status IN ('Completed', 'Pending', 'Cancelled')),
    payment_method VARCHAR(20) NOT NULL CHECK (payment_method IN ('Card', 'UPI', 'Cash')),
    discount_pct   DECIMAL(5, 2) NOT NULL DEFAULT 0.00 CHECK (discount_pct BETWEEN 0 AND 100),
    FOREIGN KEY (customer_id) REFERENCES customers(customer_id),
    FOREIGN KEY (chef_id) REFERENCES chefs(chef_id)
);

CREATE TABLE order_items (
    order_item_id INT PRIMARY KEY,
    order_id      INT NOT NULL,
    recipe_id     INT NOT NULL,
    quantity      INT NOT NULL CHECK (quantity > 0),
    unit_price    DECIMAL(8, 2) NOT NULL CHECK (unit_price > 0),
    FOREIGN KEY (order_id) REFERENCES orders(order_id) ON DELETE CASCADE,
    FOREIGN KEY (recipe_id) REFERENCES recipes(recipe_id)
);

CREATE INDEX idx_orders_date ON orders(order_date);
CREATE INDEX idx_orders_customer ON orders(customer_id);
CREATE INDEX idx_orders_chef ON orders(chef_id);
CREATE INDEX idx_order_items_recipe ON order_items(recipe_id);

CREATE VIEW vw_chef_performance AS
SELECT
    ch.chef_id,
    ch.chef_name,
    ch.specialty,
    ch.shift,
    COUNT(DISTINCT o.order_id) AS completed_orders,
    COALESCE(SUM(oi.quantity), 0) AS total_dishes_served,
    ROUND(COALESCE(SUM(oi.quantity * oi.unit_price * (1 - o.discount_pct / 100.0)), 0), 2) AS net_revenue
FROM chefs ch
LEFT JOIN orders o
    ON ch.chef_id = o.chef_id AND o.status = 'Completed'
LEFT JOIN order_items oi
    ON o.order_id = oi.order_id
GROUP BY ch.chef_id, ch.chef_name, ch.specialty, ch.shift;