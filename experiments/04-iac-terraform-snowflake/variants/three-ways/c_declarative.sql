-- (c) Declarative in SQL: each statement states the end state and can be re-run.
CREATE OR ALTER WAREHOUSE three_ways_coa_wh WAREHOUSE_SIZE = XSMALL AUTO_SUSPEND = 60;

CREATE OR ALTER TABLE exp_04.public.orders_coa (
    order_id NUMBER,
    amount NUMBER(12, 2),
    channel VARCHAR
);
