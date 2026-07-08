-- =========================================
-- Schema Extension: Suppliers, Employees, Payments, Inventory
-- =========================================

-- Suppliers: who supplies each product
CREATE TABLE suppliers (
    supplier_id     SERIAL PRIMARY KEY,
    supplier_name   VARCHAR(150) NOT NULL,
    contact_email   VARCHAR(150),
    city            VARCHAR(100),
    country         VARCHAR(100) DEFAULT 'Sri Lanka'
);

-- Link products to suppliers
ALTER TABLE products
    ADD COLUMN supplier_id INT REFERENCES suppliers(supplier_id);

-- Employees: linked to the store they work at
CREATE TABLE employees (
    employee_id     SERIAL PRIMARY KEY,
    first_name      VARCHAR(50) NOT NULL,
    last_name       VARCHAR(50) NOT NULL,
    email           VARCHAR(150) UNIQUE NOT NULL,
    role            VARCHAR(50) NOT NULL CHECK (role IN ('cashier', 'manager', 'sales_associate', 'stock_clerk')),
    store_id        INT NOT NULL REFERENCES stores(store_id),
    hire_date       DATE NOT NULL
);

-- Link orders to the employee who processed them
ALTER TABLE orders
    ADD COLUMN employee_id INT REFERENCES employees(employee_id);

-- Payments: supports partial/split payments per order
CREATE TABLE payments (
    payment_id      SERIAL PRIMARY KEY,
    order_id        INT NOT NULL REFERENCES orders(order_id) ON DELETE CASCADE,
    payment_method  VARCHAR(30) NOT NULL CHECK (payment_method IN ('cash', 'card', 'mobile_wallet', 'bank_transfer')),
    amount          NUMERIC(10,2) NOT NULL CHECK (amount >= 0),
    payment_date    DATE NOT NULL,
    payment_status  VARCHAR(20) NOT NULL DEFAULT 'completed'
                    CHECK (payment_status IN ('completed', 'failed', 'refunded'))
);

-- Inventory: stock levels per product, per store
CREATE TABLE inventory (
    inventory_id        SERIAL PRIMARY KEY,
    product_id          INT NOT NULL REFERENCES products(product_id),
    store_id            INT NOT NULL REFERENCES stores(store_id),
    quantity_in_stock   INT NOT NULL DEFAULT 0 CHECK (quantity_in_stock >= 0),
    reorder_threshold   INT NOT NULL DEFAULT 20,
    last_restocked_date DATE,
    UNIQUE (product_id, store_id)   -- one row per product-store combination
);

-- =========================================
-- Indexes for the new tables
-- =========================================
CREATE INDEX idx_products_supplier_id ON products(supplier_id);
CREATE INDEX idx_employees_store_id ON employees(store_id);
CREATE INDEX idx_orders_employee_id ON orders(employee_id);
CREATE INDEX idx_payments_order_id ON payments(order_id);
CREATE INDEX idx_inventory_product_id ON inventory(product_id);
CREATE INDEX idx_inventory_store_id ON inventory(store_id);
