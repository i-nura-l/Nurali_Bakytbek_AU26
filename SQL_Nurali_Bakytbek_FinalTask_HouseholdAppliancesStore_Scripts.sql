/* final task, topic: household appliances store
   postgresql

   how to run:
   1) connect to default postgres db and run only the create database line
      postgres has no "create database if not exists", so on second run it just
      gives "already exists" error, its ok, skip it
   2) connect to household_appliances_db and run everything else, this part can be rerun */

CREATE DATABASE household_appliances_db;


/* 3. physical model
   all tables are in separate schema appliance_store
   surrogate keys are generated always as identity so nobody can insert id by hand
   money is numeric(10,2) not float, because float gives rounding errors */

CREATE SCHEMA IF NOT EXISTS appliance_store;

-- parent tables first

CREATE TABLE IF NOT EXISTS appliance_store.category (
    category_id   integer GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    category_name varchar(50) NOT NULL UNIQUE
);

CREATE TABLE IF NOT EXISTS appliance_store.brand (
    brand_id   integer GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    brand_name varchar(50) NOT NULL UNIQUE
);

CREATE TABLE IF NOT EXISTS appliance_store.customer (
    customer_id integer GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    first_name  varchar(50)  NOT NULL,
    last_name   varchar(50)  NOT NULL,
    email       varchar(100) NOT NULL UNIQUE, -- email is natural key of customer
    phone       varchar(20)                   -- varchar not number, phone can have + and leading 0
);

CREATE TABLE IF NOT EXISTS appliance_store.employee (
    employee_id integer GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    first_name  varchar(50)  NOT NULL,
    last_name   varchar(50)  NOT NULL,
    position    varchar(50)  NOT NULL,
    email       varchar(100) NOT NULL UNIQUE,
    hire_date   date          -- not null is added later with alter table
);

CREATE TABLE IF NOT EXISTS appliance_store.supplier (
    supplier_id   integer GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    supplier_name varchar(100) NOT NULL UNIQUE,
    phone         varchar(20),
    email         varchar(100) -- unique is added later with alter table
);

CREATE TABLE IF NOT EXISTS appliance_store.product (
    product_id   integer GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    product_name varchar(100)  NOT NULL,
    model        varchar(50)   NOT NULL UNIQUE, -- model is natural key of product
    brand_id     integer       NOT NULL,
    category_id  integer       NOT NULL,
    price        numeric(10,2) NOT NULL,
    stock_qty    integer       NOT NULL DEFAULT 0, -- new product has 0 in stock until procurement
    CONSTRAINT fk_product_brand FOREIGN KEY (brand_id) REFERENCES appliance_store.brand (brand_id),
    CONSTRAINT fk_product_category FOREIGN KEY (category_id) REFERENCES appliance_store.category (category_id)
);

-- order is reserved word so table is customer_order
CREATE TABLE IF NOT EXISTS appliance_store.customer_order (
    order_id     integer GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    order_number varchar(20) NOT NULL UNIQUE,
    order_date   date        NOT NULL DEFAULT current_date,
    customer_id  integer     NOT NULL,
    employee_id  integer     NOT NULL,
    order_status varchar(20) NOT NULL DEFAULT 'pending', -- every new order starts as pending
    CONSTRAINT fk_customer_order_customer FOREIGN KEY (customer_id) REFERENCES appliance_store.customer (customer_id),
    CONSTRAINT fk_customer_order_employee FOREIGN KEY (employee_id) REFERENCES appliance_store.employee (employee_id)
);

/* many to many order <-> product
   unit_price is saved here because product price can change later, old orders must keep old price
   line_amount is generated column so it is always right and nobody can type wrong amount */
CREATE TABLE IF NOT EXISTS appliance_store.order_item (
    order_id    integer       NOT NULL,
    product_id  integer       NOT NULL,
    quantity    integer       NOT NULL,
    unit_price  numeric(10,2) NOT NULL,
    line_amount numeric(12,2) GENERATED ALWAYS AS (quantity * unit_price) STORED,
    CONSTRAINT pk_order_item PRIMARY KEY (order_id, product_id),
    CONSTRAINT fk_order_item_order FOREIGN KEY (order_id) REFERENCES appliance_store.customer_order (order_id),
    CONSTRAINT fk_order_item_product FOREIGN KEY (product_id) REFERENCES appliance_store.product (product_id)
);

-- many to many supplier <-> product, store buys products from suppliers
CREATE TABLE IF NOT EXISTS appliance_store.procurement (
    procurement_id   integer GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    supplier_id      integer       NOT NULL,
    product_id       integer       NOT NULL,
    employee_id      integer       NOT NULL,
    procurement_date date          NOT NULL DEFAULT current_date,
    quantity         integer       NOT NULL,
    unit_cost        numeric(10,2) NOT NULL,
    CONSTRAINT fk_procurement_supplier FOREIGN KEY (supplier_id) REFERENCES appliance_store.supplier (supplier_id),
    CONSTRAINT fk_procurement_product FOREIGN KEY (product_id) REFERENCES appliance_store.product (product_id),
    CONSTRAINT fk_procurement_employee FOREIGN KEY (employee_id) REFERENCES appliance_store.employee (employee_id)
);


/* constraints with alter table
   first drop if exists, then add, so script can be run again without error */

-- 1. orders cant be older than 2026, store data starts from 2026
ALTER TABLE appliance_store.customer_order DROP CONSTRAINT IF EXISTS chk_customer_order_date_after_2026;
ALTER TABLE appliance_store.customer_order ADD CONSTRAINT chk_customer_order_date_after_2026
    CHECK (order_date > DATE '2026-01-01');

ALTER TABLE appliance_store.procurement DROP CONSTRAINT IF EXISTS chk_procurement_date_after_2026;
ALTER TABLE appliance_store.procurement ADD CONSTRAINT chk_procurement_date_after_2026
    CHECK (procurement_date > DATE '2026-01-01');

-- 2. price and stock cant be negative
ALTER TABLE appliance_store.product DROP CONSTRAINT IF EXISTS chk_product_price_not_negative;
ALTER TABLE appliance_store.product ADD CONSTRAINT chk_product_price_not_negative
    CHECK (price >= 0);

ALTER TABLE appliance_store.product DROP CONSTRAINT IF EXISTS chk_product_stock_not_negative;
ALTER TABLE appliance_store.product ADD CONSTRAINT chk_product_stock_not_negative
    CHECK (stock_qty >= 0);

ALTER TABLE appliance_store.procurement DROP CONSTRAINT IF EXISTS chk_procurement_unit_cost_not_negative;
ALTER TABLE appliance_store.procurement ADD CONSTRAINT chk_procurement_unit_cost_not_negative
    CHECK (unit_cost >= 0);

-- 3. quantity must be more than 0, buying 0 items makes no sense
ALTER TABLE appliance_store.order_item DROP CONSTRAINT IF EXISTS chk_order_item_quantity_positive;
ALTER TABLE appliance_store.order_item ADD CONSTRAINT chk_order_item_quantity_positive
    CHECK (quantity > 0);

ALTER TABLE appliance_store.procurement DROP CONSTRAINT IF EXISTS chk_procurement_quantity_positive;
ALTER TABLE appliance_store.procurement ADD CONSTRAINT chk_procurement_quantity_positive
    CHECK (quantity > 0);

-- 4. status can be only these values
ALTER TABLE appliance_store.customer_order DROP CONSTRAINT IF EXISTS chk_customer_order_status_values;
ALTER TABLE appliance_store.customer_order ADD CONSTRAINT chk_customer_order_status_values
    CHECK (order_status IN ('pending', 'shipped', 'delivered', 'cancelled'));

-- 5. unique, two suppliers cant have same email
ALTER TABLE appliance_store.supplier DROP CONSTRAINT IF EXISTS uq_supplier_email;
ALTER TABLE appliance_store.supplier ADD CONSTRAINT uq_supplier_email UNIQUE (email);

-- 6. not null, every employee must have hire date (set not null can be run many times)
ALTER TABLE appliance_store.employee ALTER COLUMN hire_date SET NOT NULL;


/* 4. sample data
   1) no ids are inserted, identity makes them
   2) foreign keys are found by natural keys (names, emails, model), no hardcoded ids
   3) dates are current_date minus days, so data is always for last 3 months
   4) on conflict do nothing / not exists so rerun dont make duplicates */

INSERT INTO appliance_store.category (category_name)
VALUES ('Refrigerators'), ('Washing machines'), ('Microwaves'),
       ('Vacuum cleaners'), ('Air conditioners'), ('Dishwashers')
ON CONFLICT (category_name) DO NOTHING;

INSERT INTO appliance_store.brand (brand_name)
VALUES ('Samsung'), ('LG'), ('Bosch'), ('Philips'), ('Xiaomi'), ('Beko')
ON CONFLICT (brand_name) DO NOTHING;

INSERT INTO appliance_store.customer (first_name, last_name, email, phone)
VALUES ('Aibek', 'Toktogulov', 'aibek.t@mail.kg', '+996555112233'),
       ('Aizada', 'Mamytova', 'aizada.m@gmail.com', '+996700445566'),
       ('Bekzat', 'Osmonov', 'bekzat.o@mail.kg', '+996772998877'),
       ('Nurgul', 'Asanova', 'nurgul.a@gmail.com', '+996555334455'),
       ('Timur', 'Sadykov', 'timur.s@mail.kg', NULL), -- phone is optional
       ('Elena', 'Petrova', 'elena.p@gmail.com', '+996701223344')
ON CONFLICT (email) DO NOTHING;

INSERT INTO appliance_store.employee (first_name, last_name, position, email, hire_date)
VALUES ('Azamat', 'Bakirov', 'Sales manager', 'azamat.b@appliance.kg', current_date - 900),
       ('Dinara', 'Kasymova', 'Sales consultant', 'dinara.k@appliance.kg', current_date - 400),
       ('Ruslan', 'Ibraimov', 'Sales consultant', 'ruslan.i@appliance.kg', current_date - 250),
       ('Saltanat', 'Abdyrakhmanova', 'Purchasing manager', 'saltanat.a@appliance.kg', current_date - 700),
       ('Maksat', 'Jumabaev', 'Warehouse keeper', 'maksat.j@appliance.kg', current_date - 500),
       ('Olga', 'Smirnova', 'Store manager', 'olga.s@appliance.kg', current_date - 1200)
ON CONFLICT (email) DO NOTHING;

INSERT INTO appliance_store.supplier (supplier_name, phone, email)
VALUES ('Samsung Distribution KG', '+996312500100', 'sales@samsung-dist.kg'),
       ('LG Central Asia', '+996312500200', 'order@lg-ca.kg'),
       ('Bosch Partner Bishkek', '+996312500300', 'info@bosch-partner.kg'),
       ('TechImport LLC', '+996312500400', 'buy@techimport.kg'),
       ('Asia Electronics', '+996312500500', 'office@asiaelec.kg'),
       ('HomeTech Supply', '+996312500600', 'supply@hometech.kg')
ON CONFLICT (supplier_name) DO NOTHING;

-- brand and category ids are taken by name with join
INSERT INTO appliance_store.product (product_name, model, brand_id, category_id, price, stock_qty)
SELECT v.product_name, v.model, b.brand_id, c.category_id, v.price, v.stock_qty
FROM (VALUES
        ('Refrigerator No Frost 340L', 'RB34T600', 'Samsung', 'Refrigerators', 899.99, 8),
        ('Refrigerator DoorCooling 384L', 'GC-B509SMSM', 'LG', 'Refrigerators', 1049.00, 5),
        ('Washing machine 8kg', 'WAN28260', 'Bosch', 'Washing machines', 649.50, 10),
        ('Washing machine Steam 9kg', 'F4V5VS0W', 'LG', 'Washing machines', 720.00, 6),
        ('Microwave 23L Grill', 'MG23K3515', 'Samsung', 'Microwaves', 159.90, 15),
        ('Robot vacuum S10', 'BHR5988EU', 'Xiaomi', 'Vacuum cleaners', 299.00, 12),
        ('Air conditioner Inverter 12', 'BEHPI120', 'Beko', 'Air conditioners', 540.00, 7),
        ('Dishwasher 60cm', 'SMS4HVI33E', 'Bosch', 'Dishwashers', 610.00, 4)
     ) AS v (product_name, model, brand_name, category_name, price, stock_qty)
JOIN appliance_store.brand b ON b.brand_name = v.brand_name
JOIN appliance_store.category c ON c.category_name = v.category_name
ON CONFLICT (model) DO NOTHING;

/* orders: customer and employee are found by email
   last order uses DEFAULT for date and status, so it gets today and pending */
INSERT INTO appliance_store.customer_order (order_number, order_date, customer_id, employee_id, order_status)
VALUES
    ('ORD-0001', current_date - 80,
     (SELECT customer_id FROM appliance_store.customer WHERE email = 'aibek.t@mail.kg'),
     (SELECT employee_id FROM appliance_store.employee WHERE email = 'azamat.b@appliance.kg'), 'delivered'),
    ('ORD-0002', current_date - 66,
     (SELECT customer_id FROM appliance_store.customer WHERE email = 'aizada.m@gmail.com'),
     (SELECT employee_id FROM appliance_store.employee WHERE email = 'dinara.k@appliance.kg'), 'delivered'),
    ('ORD-0003', current_date - 51,
     (SELECT customer_id FROM appliance_store.customer WHERE email = 'bekzat.o@mail.kg'),
     (SELECT employee_id FROM appliance_store.employee WHERE email = 'ruslan.i@appliance.kg'), 'cancelled'),
    ('ORD-0004', current_date - 37,
     (SELECT customer_id FROM appliance_store.customer WHERE email = 'nurgul.a@gmail.com'),
     (SELECT employee_id FROM appliance_store.employee WHERE email = 'dinara.k@appliance.kg'), 'delivered'),
    ('ORD-0005', current_date - 20,
     (SELECT customer_id FROM appliance_store.customer WHERE email = 'timur.s@mail.kg'),
     (SELECT employee_id FROM appliance_store.employee WHERE email = 'azamat.b@appliance.kg'), 'shipped'),
    ('ORD-0006', current_date - 6,
     (SELECT customer_id FROM appliance_store.customer WHERE email = 'elena.p@gmail.com'),
     (SELECT employee_id FROM appliance_store.employee WHERE email = 'ruslan.i@appliance.kg'), 'shipped'),
    ('ORD-0007', DEFAULT,
     (SELECT customer_id FROM appliance_store.customer WHERE email = 'aibek.t@mail.kg'),
     (SELECT employee_id FROM appliance_store.employee WHERE email = 'dinara.k@appliance.kg'), DEFAULT)
ON CONFLICT (order_number) DO NOTHING;

-- unit_price is taken from product table, not typed by hand
INSERT INTO appliance_store.order_item (order_id, product_id, quantity, unit_price)
SELECT o.order_id, p.product_id, v.quantity, p.price
FROM (VALUES
        ('ORD-0001', 'RB34T600', 1),
        ('ORD-0001', 'MG23K3515', 1),
        ('ORD-0002', 'WAN28260', 1),
        ('ORD-0003', 'BHR5988EU', 2),
        ('ORD-0004', 'GC-B509SMSM', 1),
        ('ORD-0004', 'SMS4HVI33E', 1),
        ('ORD-0005', 'BEHPI120', 2),
        ('ORD-0006', 'F4V5VS0W', 1),
        ('ORD-0007', 'BHR5988EU', 1)
     ) AS v (order_number, model, quantity)
JOIN appliance_store.customer_order o ON o.order_number = v.order_number
JOIN appliance_store.product p ON p.model = v.model
ON CONFLICT (order_id, product_id) DO NOTHING;

/* procurement has no unique natural key, so not exists is used
   same supplier + product + date = same delivery */
INSERT INTO appliance_store.procurement (supplier_id, product_id, employee_id, procurement_date, quantity, unit_cost)
SELECT s.supplier_id, p.product_id, e.employee_id, v.procurement_date, v.quantity, v.unit_cost
FROM (VALUES
        ('Samsung Distribution KG', 'RB34T600', 'saltanat.a@appliance.kg', current_date - 85, 10, 700.00),
        ('Samsung Distribution KG', 'MG23K3515', 'saltanat.a@appliance.kg', current_date - 85, 20, 110.00),
        ('LG Central Asia', 'GC-B509SMSM', 'saltanat.a@appliance.kg', current_date - 70, 6, 820.00),
        ('Bosch Partner Bishkek', 'WAN28260', 'maksat.j@appliance.kg', current_date - 60, 12, 500.00),
        ('TechImport LLC', 'BHR5988EU', 'maksat.j@appliance.kg', current_date - 45, 15, 210.00),
        ('Asia Electronics', 'BEHPI120', 'saltanat.a@appliance.kg', current_date - 30, 9, 400.00),
        ('HomeTech Supply', 'SMS4HVI33E', 'maksat.j@appliance.kg', current_date - 14, 5, 470.00)
     ) AS v (supplier_name, model, employee_email, procurement_date, quantity, unit_cost)
JOIN appliance_store.supplier s ON s.supplier_name = v.supplier_name
JOIN appliance_store.product p ON p.model = v.model
JOIN appliance_store.employee e ON e.email = v.employee_email
WHERE NOT EXISTS (
    SELECT 1
    FROM appliance_store.procurement pr
    WHERE pr.supplier_id = s.supplier_id
      AND pr.product_id = p.product_id
      AND pr.procurement_date = v.procurement_date
);


/* 5.1 function that updates one column in product table
   1) column name is checked in information_schema, so you cant pass wrong column or product_id
   2) %I and %L in format() quote name and value, this protects from sql injection
   3) value comes as text, postgres converts it to column type itself (price, stock_qty etc.) */
CREATE OR REPLACE FUNCTION appliance_store.update_product(
    p_product_id  integer,
    p_column_name text,
    p_new_value   text
)
RETURNS void
LANGUAGE plpgsql
AS $$
DECLARE
    v_rows integer;
BEGIN
    IF NOT EXISTS (
        SELECT 1
        FROM information_schema.columns
        WHERE table_schema = 'appliance_store'
          AND table_name = 'product'
          AND column_name = p_column_name
          AND column_name <> 'product_id'
    ) THEN
        RAISE EXCEPTION 'column % cant be updated in product', p_column_name;
    END IF;

    EXECUTE format('UPDATE appliance_store.product SET %I = %L WHERE product_id = %s',
                   p_column_name, p_new_value, p_product_id);

    GET DIAGNOSTICS v_rows = ROW_COUNT;
    IF v_rows = 0 THEN
        RAISE EXCEPTION 'product with id % not found', p_product_id;
    END IF;

    RAISE NOTICE 'product % updated: % = %', p_product_id, p_column_name, p_new_value;
END;
$$;

-- example:
-- SELECT appliance_store.update_product(1, 'price', '879.99');


/* 5.2 function that adds new transaction (order + order item)
   everything is passed by natural keys: order number, emails, product model
   if order already exists, product is added to it as new line
   unit price is taken from product */
CREATE OR REPLACE FUNCTION appliance_store.add_order_transaction(
    p_order_number   varchar,
    p_customer_email varchar,
    p_employee_email varchar,
    p_product_model  varchar,
    p_quantity       integer,
    p_order_date     date DEFAULT current_date,
    p_order_status   varchar DEFAULT 'pending'
)
RETURNS text
LANGUAGE plpgsql
AS $$
DECLARE
    v_customer_id integer;
    v_employee_id integer;
    v_product_id  integer;
    v_price       numeric(10,2);
    v_order_id    integer;
BEGIN
    SELECT customer_id INTO v_customer_id FROM appliance_store.customer WHERE email = p_customer_email;
    IF v_customer_id IS NULL THEN
        RAISE EXCEPTION 'customer % not found', p_customer_email;
    END IF;

    SELECT employee_id INTO v_employee_id FROM appliance_store.employee WHERE email = p_employee_email;
    IF v_employee_id IS NULL THEN
        RAISE EXCEPTION 'employee % not found', p_employee_email;
    END IF;

    SELECT product_id, price INTO v_product_id, v_price FROM appliance_store.product WHERE model = p_product_model;
    IF v_product_id IS NULL THEN
        RAISE EXCEPTION 'product % not found', p_product_model;
    END IF;

    INSERT INTO appliance_store.customer_order (order_number, order_date, customer_id, employee_id, order_status)
    VALUES (p_order_number, p_order_date, v_customer_id, v_employee_id, p_order_status)
    ON CONFLICT (order_number) DO NOTHING;

    SELECT order_id INTO v_order_id FROM appliance_store.customer_order WHERE order_number = p_order_number;

    INSERT INTO appliance_store.order_item (order_id, product_id, quantity, unit_price)
    VALUES (v_order_id, v_product_id, p_quantity, v_price)
    ON CONFLICT (order_id, product_id) DO NOTHING;

    IF NOT FOUND THEN
        RETURN 'product ' || p_product_model || ' already exists in order ' || p_order_number || ', nothing added';
    END IF;

    RETURN 'transaction added: order ' || p_order_number || ', product ' || p_product_model || ', qty ' || p_quantity;
END;
$$;

-- example:
-- SELECT appliance_store.add_order_transaction('ORD-0008', 'nurgul.a@gmail.com', 'ruslan.i@appliance.kg', 'MG23K3515', 2);


/* 6. view with sales analytics for the last quarter in data
   1) quarter is found from max order date, not hardcoded
   2) cancelled orders are not counted
   3) no surrogate keys, group by makes one row per product */
CREATE OR REPLACE VIEW appliance_store.v_last_quarter_sales AS
WITH last_quarter AS (
    SELECT date_trunc('quarter', max(order_date))::date AS quarter_start
    FROM appliance_store.customer_order
)
SELECT to_char(lq.quarter_start, 'YYYY "Q"Q') AS sales_quarter,
       c.category_name,
       b.brand_name,
       p.product_name,
       p.model,
       count(DISTINCT o.order_number) AS orders_count,
       sum(oi.quantity) AS units_sold,
       sum(oi.line_amount) AS revenue
FROM appliance_store.customer_order o
JOIN last_quarter lq
  ON o.order_date >= lq.quarter_start
 AND o.order_date < lq.quarter_start + INTERVAL '3 months'
JOIN appliance_store.order_item oi ON oi.order_id = o.order_id
JOIN appliance_store.product p ON p.product_id = oi.product_id
JOIN appliance_store.brand b ON b.brand_id = p.brand_id
JOIN appliance_store.category c ON c.category_id = p.category_id
WHERE o.order_status <> 'cancelled'
GROUP BY lq.quarter_start, c.category_name, b.brand_name, p.product_name, p.model
ORDER BY revenue DESC;


/* 7. read only role for manager
   1) login but no superuser, no create db, no create role
   2) only connect + usage on schema + select, nothing else
   3) default privileges so new tables later are also readable
   4) password here is only placeholder, change it after creating
      (in psql: \password store_manager), real password should not be kept in script */
DO $$
BEGIN
    IF NOT EXISTS (SELECT 1 FROM pg_roles WHERE rolname = 'store_manager') THEN
        CREATE ROLE store_manager LOGIN PASSWORD 'ChangeMe_2026'
            NOSUPERUSER NOCREATEDB NOCREATEROLE NOINHERIT;
    END IF;
END;
$$;

-- current_database() so db name is not hardcoded
DO $$
BEGIN
    EXECUTE format('GRANT CONNECT ON DATABASE %I TO store_manager', current_database());
END;
$$;

GRANT USAGE ON SCHEMA appliance_store TO store_manager;
GRANT SELECT ON ALL TABLES IN SCHEMA appliance_store TO store_manager;
ALTER DEFAULT PRIVILEGES IN SCHEMA appliance_store GRANT SELECT ON TABLES TO store_manager;