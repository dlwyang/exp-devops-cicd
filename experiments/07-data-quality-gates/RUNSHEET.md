# Run sheet: exp 07, quality gates that block bad data

**Day 4 end · about 2.5 hours · Snowflake trial + GitHub**

**What you're proving:**
- **Each kind of test catches a different kind of bug:** unit, contract, data and volume tests.
- **A failing gate in `dbt build` stops bad data from flowing downstream.**
- **Write-Audit-Publish** lets you check data *before* anyone can read it.

You'll inject three failures into a PR clone and compare how dbt and Soda report them.

**How to read the expected outcomes**
- **Expected (verified):** I ran this step offline on 5 Dec 2026, and the output is real. This covers dbt 1.12.8 `parse` with the unit test and contract below, and Soda 4.33 `contract test`.
- **Expected (from docs):** not run here (no Snowflake account).

**Before you start:** exp 05 and 06 are done. You need an open PR with a clone `PR_<n>`. If you don't have one, open a small PR that touches `experiments/05-dbt-slim-ci-snowflake/`. Then:

```bash
source .env.snowflake
export PR_NUMBER=<n>
export DATABASE=PR_$PR_NUMBER
```

---

## Part A: data tests on bad data

### Step 1: Inject three failures into the PR clone (10 min)

**Only into the clone, never into `ANALYTICS_PROD`.**

```sql
-- Snowsight, as DEPLOYER. Replace <n>.
UPDATE PR_<n>.RAW.ORDERS SET order_id = NULL WHERE order_id <= 5;                              -- null keys
INSERT INTO PR_<n>.RAW.ORDERS SELECT * FROM PR_<n>.RAW.ORDERS WHERE order_id BETWEEN 10 AND 14;  -- duplicates
DELETE FROM PR_<n>.RAW.ORDERS WHERE order_id > 3000;                                            -- volume drop
SELECT COUNT(*) FROM PR_<n>.RAW.ORDERS;
```

**Expected (from docs):** the count is 3005. That's 3000 rows left after the delete, plus 5 duplicates.

### Step 2: dbt build stops the bad data (15 min)

```bash
cd experiments/05-dbt-slim-ci-snowflake/dbt
export DBT_PROFILES_DIR=.
dbt build --target ci
```

**Expected (from docs):** the source tests and the volume test fail:
- `source_not_null_raw_orders_order_id`: FAIL 5
- `source_unique_raw_orders_order_id`: FAIL 5
- `assert_orders_volume_stable`: FAIL 1, because the 3005 rows are below 80% of 5000

Everything downstream of those tests is **skipped**: `stg_orders`, then `fct_orders` and the rest. The summary reads something like `PASS=… WARN=0 ERROR=3 SKIP=…`.

**Why it matters:** in `dbt build`, a failing test stops everything downstream of it. The bad data never reaches the marts. Run `dbt run` instead and the models are rebuilt with no check.

**Record:** which models were skipped, and the exact failure lines.

### Step 3: Make one gate a warning (10 min)

Open `tests/assert_orders_volume_stable.sql` and add this as the first line:

```sql
{{ config(severity='warn') }}
```

Run `dbt build --target ci` again.

**Expected (from docs):** the volume test now shows `WARN 1`, and only the two key tests are errors. Undo the change afterwards.

**Record:** where you'd draw the line between `error` and `warn`, and who would ever read a warning in CI.

### Step 4: The same checks in Soda (20 min)

```bash
cd ~/Documents/GitProjects/_DE_Projects/exp-devops-cicd/experiments/07-data-quality-gates
python3 -m venv .venv && source .venv/bin/activate && pip install -r requirements.txt
soda contract test -c soda/orders_contract.yml
soda data-source test -ds soda/datasource.yml
soda contract verify -ds soda/datasource.yml -c soda/orders_contract.yml --set DATABASE=$DATABASE
```

**Expected**
- `contract test` (verified): `✅ soda/orders_contract.yml is valid`.
- `data-source test` (from docs): a successful connection.
- `contract verify` (from docs): a result per check, with `missing` and `duplicate` on `ORDER_ID` and `row_count` failing, and `invalid` and `freshness` passing. The command exits non-zero, so it would fail a CI job.

**If verify can't resolve `${DATABASE}`:** check that `DATABASE` is exported in your shell. The data source file reads it from the environment.

**Record:** compare dbt's output with Soda's for the same three problems. Note which is clearer to someone who didn't write the checks, and which can run where dbt isn't involved, for example on a raw table that an ingestion tool loads.

### Step 5 (optional): Great Expectations (20 min)

`pip install great_expectations` (1.x) in a separate venv. Write expectations for the same three problems: `ExpectColumnValuesToNotBeNull`, `ExpectColumnValuesToBeUnique` and `ExpectTableRowCountToBeBetween`.

**Record:** setup effort and lines of code, compared with the Soda contract above.

---

## Part B: tests that don't need data

### Step 6: A unit test for the logic (15 min)

Back in `experiments/05-dbt-slim-ci-snowflake/dbt`, create `models/marts/_unit_tests.yml`:

```yaml
unit_tests:
  - name: net_revenue_only_counts_completed
    model: fct_orders
    given:
      - input: ref('stg_orders')
        rows:
          - {order_id: 1, customer_id: C0001, order_status: completed, order_amount: 100}
          - {order_id: 2, customer_id: C0001, order_status: refunded, order_amount: 40}
      - input: ref('stg_customers')
        rows:
          - {customer_id: C0001, country: SG}
    expect:
      rows:
        - {order_id: 1, net_revenue: 100}
        - {order_id: 2, net_revenue: 0}
```

```bash
dbt parse && dbt ls --resource-type unit_test
dbt test --target dev --select test_type:unit
```

**Expected:**
- **`dbt ls` (verified):** prints `net_revenue_only_counts_completed`.
- **The test run (from docs):** `PASS=1`.

**Now break the logic.** In `models/marts/fct_orders.sql`, change `= 'completed'` to `IN ('completed', 'refunded')`, then run the unit test again.

**Expected (from docs):** FAIL, with a diff showing `net_revenue` 40 where 0 was expected. Revert the change.

**Why it matters:** this caught a logic bug using two hand-written rows, without touching real data. The data tests in Part A can't catch it, because the bad numbers are still non-null and unique.

### Step 7: A contract on a model's shape (15 min)

In `models/marts/_marts.yml`, replace the `fct_daily_revenue` entry with:

```yaml
  - name: fct_daily_revenue
    config:
      contract:
        enforced: true
    columns:
      - name: order_date
        data_type: date
        data_tests: [unique, not_null]
      - name: order_count
        data_type: number
      - name: net_revenue
        data_type: number(38, 2)
```

If your exp 05 PR added `avg_order_revenue`, declare that column too.

```bash
dbt parse
dbt build --target dev --select fct_daily_revenue
```

**Expected:**
- **`dbt parse` (verified):** clean with this YAML.
- **The build (from docs):** passes, or fails with a type mismatch that shows the actual type. Fix `data_type` to match.

**Then add a column** to the SQL without declaring it, and build again.

**Expected (from docs):** a contract error that lists the column missing from the YAML. The model isn't built.

**Record:**
- **Contract vs unit test:** a contract protects *consumers* from shape changes, while a unit test protects *logic*.
- **Data tests:** these protect against *bad inputs*. Part A covered them.

---

## Part C: gates in the pipeline

### Step 8: Make the gate block merging (15 min)

```bash
cd ~/Documents/GitProjects/_DE_Projects/exp-devops-cicd
gh api -X PUT "repos/{owner}/{repo}/branches/main/protection" --input - <<'EOF'
{"required_status_checks":{"strict":false,"contexts":["ci"]},
 "enforce_admins":false,"required_pull_request_reviews":null,"restrictions":null}
EOF
```

Push a commit to your PR that makes a test fail. For example, remove `'cancelled'` from `accepted_values` in `_marts.yml`.

**Expected (from docs):** the `ci` check fails, and the PR page says merging is blocked until required checks pass. You can still bypass as the repo admin, which is why `enforce_admins` matters in a real team.

**Then remove the protection.** Otherwise every PR that doesn't touch exp 05 waits forever for a `ci` check that never runs. That's the path-filter trap from exp 01 Step 5.

```bash
gh api -X DELETE "repos/{owner}/{repo}/branches/main/protection"
```

### Step 9: Write-Audit-Publish (20 min)

Run `experiments/07-data-quality-gates/sql/wap.sql` in Snowsight, one statement at a time.

**Expected (from docs):** both audit queries return 0 rows, and the final `SWAP` succeeds instantly. Run the `SWAP` again and the previous version is back. That's rollback.

**Record:** WAP is the same idea as dbt build's "test before downstream", applied at publish time. You'll use it again on Day 5 for whole schemas.

---

## Step 10: Write it up (15 min)

1. `docs/comparisons/data-quality.md`: for each injected failure (null keys, duplicates, volume drop) plus the logic bug and the shape change, record whether dbt tests, Soda and GX caught it, and how clear the message was.

2. Write `docs/adr/ADR-007-quality-gates.md`. Answer:
   - which tests run pre-merge, on the PR clone
   - which run at publish time, with WAP
   - which only warn
   - who gets told when each one fails

3. **Clean up:** close the PR (the clone is dropped by exp 06's `down` job), and `DROP DATABASE EXP_07`.

## Done when

- [ ] You've seen `dbt build` skip models downstream of a failed test
- [ ] The same failures were checked with Soda
- [ ] A unit test caught a logic bug that no data test could
- [ ] A contract rejected an undeclared column
- [ ] ADR-007 is written
