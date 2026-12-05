-- (a) Imperative: a list of commands. Run it twice and see what happens.
CREATE WAREHOUSE three_ways_script_wh WAREHOUSE_SIZE = XSMALL AUTO_SUSPEND = 60;

CREATE ROLE three_ways_script_role;

CREATE TABLE exp_04.public.orders_script (
    order_id NUMBER,
    amount NUMBER(12, 2),
    channel VARCHAR
);
