# Run sheet: exp 09, blue/green cutover and Time Travel recovery

**Day 5 afternoon · about 2 hours · Snowflake trial (Snowsight)**

**What you're proving:**
- **Build beside prod, then switch:** a release built next to prod, audited, then swapped in with one atomic statement, can be rolled back in seconds.
- **The surprises are in what follows the swap:** grants and `SELECT *` views.
- **Time Travel is a disaster tool,** not a release tool.

**How to read the expected outcomes**
- **Expected (verified):** I ran this step, and the output is real.
- **Expected (from docs):** not run here. All steps in this lab fall in this group. Several record known Snowflake behaviour that you should confirm yourself.

**Before you start:** the exp 06 seed data exists (`ANALYTICS_PROD.RAW.ORDERS`). Open Snowsight as `DEPLOYER` and work through `experiments/09-blue-green-schema-swap/sql/` one file at a time.

---

## Step 1: Set up blue, the consumers and a consumer role (10 min)

Run `sql/01_setup.sql`.

**Expected (from docs):** `EXP_09` exists, containing:
- `ANALYTICS.FCT_ORDERS` with 5000 rows and 5 columns
- `BI.ORDERS_STAR` and `BI.ORDERS_EXPLICIT`
- the database role `EXP_09.REPORTER`, with usage and select on `ANALYTICS`

**Record the starting point:**

```sql
SHOW GRANTS ON SCHEMA EXP_09.ANALYTICS;
SELECT COUNT(*) FROM EXP_09.BI.ORDERS_STAR;
```

---

## Step 2: Build green and audit it (15 min)

Run `sql/02_build_green.sql`, then each query in `sql/03_audit_green.sql`.

**Expected (from docs):** green has 5000 rows and a new `CHANNEL` column. **All three audit queries return 0 rows.** If any returns rows, you don't cut over. That's the gate.

---

## Step 3: Cut over (10 min)

Run `sql/04_cutover.sql`:

```sql
ALTER SCHEMA EXP_09.ANALYTICS_GREEN SWAP WITH EXP_09.ANALYTICS;
```

**Expected (from docs):** `Statement executed successfully.` returns almost instantly. Then:

```sql
DESC TABLE EXP_09.ANALYTICS.FCT_ORDERS;     -- now has CHANNEL
SELECT COUNT(*) FROM EXP_09.BI.ORDERS_EXPLICIT;
SELECT COUNT(*) FROM EXP_09.BI.ORDERS_STAR;
```

**Expected (from docs):**
- **`ORDERS_EXPLICIT` works** and reads the new table. Snowflake views refer to objects **by name**, so they follow the swap.
- **`ORDERS_STAR` may fail** with an error like `View definition for 'EXP_09.BI.ORDERS_STAR' declared 5 column(s), but view query produces 6 column(s).` Snowflake fixes a `SELECT *` view's column list when the view is created.

**Record:** whether the star view broke. If it did, the fix is to recreate the view after each cutover, or to ban `SELECT *` in consumer views.

---

## Step 4: Where did the grants go? (15 min)

```sql
SHOW GRANTS ON SCHEMA EXP_09.ANALYTICS;
SHOW GRANTS ON SCHEMA EXP_09.ANALYTICS_GREEN;
```

**Expected (from docs, verify carefully):** grants belong to the schema *object*, not its name. The `USAGE` grant to `REPORTER` you made in Step 1 is now on `ANALYTICS_GREEN`, which is the old blue. The new `ANALYTICS` doesn't have it.

**Record:** what you actually see. If the grant moved, then after every cutover consumers lose access to the new prod until grants are applied again. Fixes include:
- re-running grants as part of the cutover
- granting at database level, or using future grants
- managing grants in Terraform and running `apply` after each swap

This is the most common blue/green surprise on Snowflake.

---

## Step 5: Roll back (5 min)

```sql
ALTER SCHEMA EXP_09.ANALYTICS_GREEN SWAP WITH EXP_09.ANALYTICS;
DESC TABLE EXP_09.ANALYTICS.FCT_ORDERS;
```

**Expected (from docs):** `CHANNEL` is gone again and blue is back. `ORDERS_STAR` works again too.

**Record:** time to roll back (seconds), compared with re-running a full build.

---

## Step 6: The view-pointer variant (15 min)

Run `sql/05_view_pointer.sql`. Then roll back by pointing the view at the older version:

```sql
CREATE OR REPLACE VIEW EXP_09.SERVE.FCT_ORDERS AS
SELECT order_id, order_amount FROM EXP_09.V_20261201.FCT_ORDERS;
```

**Expected (from docs):** consumers of `SERVE.FCT_ORDERS` see the shape of whichever version it points at. Grants on `SERVE` don't move, because the view is replaced in place rather than swapped.

**Record:**
- **Compared with swap:** the view pointer keeps grants stable, but adds a view layer.
- **Version history:** it keeps old versions around, which costs storage until you drop them.

---

## Step 7: Time Travel recovery drill (20 min)

Run `sql/06_time_travel.sql` **one statement at a time**:

1. `UPDATE … SET order_amount = 0`. Prod is now wrong. Note the time.
2. `SET bad_query = LAST_QUERY_ID();`
3. `CREATE OR REPLACE TABLE … FCT_ORDERS_RESTORED CLONE … BEFORE (STATEMENT => $bad_query);`
4. `SELECT SUM(order_amount) FROM EXP_09.ANALYTICS.FCT_ORDERS_RESTORED;`. This should be non-zero.
5. `ALTER TABLE … FCT_ORDERS_RESTORED SWAP WITH … FCT_ORDERS;`
6. `DROP TABLE … FCT_ORDERS_RESTORED;`, then `UNDROP TABLE … FCT_ORDERS_RESTORED;`

**Expected (from docs):**
- **Restore:** the clone has the original amounts, and after the swap prod is correct again.
- **Undrop:** `UNDROP` brings back the dropped table.

**Record:**
- **Recovery time:** from noticing the mistake to correct data.
- **Why `BEFORE (STATEMENT =>)`** beats guessing an `OFFSET` in seconds.
- **The retention period:** check it with `SHOW PARAMETERS LIKE 'DATA_RETENTION_TIME_IN_DAYS' IN DATABASE EXP_09`.
- **Why it's not a release tool:** Time Travel needs someone to notice, find the query ID and act. That's why it's recovery, not your rollback plan.

---

## Step 8: Write it up (20 min)

**What I tested** (README.md):

| # | Scenario | Expected | Result |
|---|---|---|---|
| 1 | Audit green | 0 rows from all audits | |
| 2 | Swap: explicit view | Follows by name | |
| 3 | Swap: `SELECT *` view | May break | |
| 4 | Swap: schema grants | May move with the old object | |
| 5 | Roll back by swapping again | Seconds | |
| 6 | View pointer repoint | Grants stable | |
| 7 | Time Travel restore | Data back | |

Write `docs/adr/ADR-009-cutover.md`. Choose swap, view pointer or Write-Audit-Publish per table, and include a rollback runbook of **five steps or fewer**.

**Clean up:** `DROP DATABASE EXP_09;`

## Done when

- [ ] You swapped and rolled back
- [ ] You know what happened to grants and to the `SELECT *` view
- [ ] You recovered from a bad update with Time Travel
- [ ] ADR-009 is written
