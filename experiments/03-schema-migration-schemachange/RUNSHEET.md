# Run sheet: exp 03, schema migrations: imperative vs declarative

**Day 2 afternoon · about 3.5 hours · Snowflake trial + Docker**

**What you're proving:**
- **Imperative tools** (schemachange, Flyway, Liquibase) record a history of steps, and that history is their state.
- **Declarative tools** (Atlas) compare the end state you declare with what exists, and plan the difference.
- **Each fails differently.** You'll see a partial failure on Snowflake, a checksum lock-in on Flyway, a lossy rollback on Liquibase, and a rename that a diff engine reads as a drop.

**How to read the expected outcomes**
- **Expected (verified):** I ran this step on 5 Dec 2026 (Flyway 11 / Liquibase 5.0.4 on Postgres 16), and the output is real.
- **Expected (from docs):** not run here. All Snowflake steps fall in this group.

**Before you start:** Day 0 and exp 02 are done. `source .env.snowflake`, then `cd experiments/03-schema-migration-schemachange`.

| Folder | Tool | Target |
|---|---|---|
| `variants/schemachange/` | schemachange | Snowflake `EXP_03` |
| `variants/flyway/` | Flyway (Docker) | Postgres |
| `variants/liquibase/` | Liquibase (Docker) | Postgres |
| `variants/atlas/` | Atlas | Postgres |

---

## Part A: schemachange on Snowflake

### Step 1: Create the database and install schemachange (5 min)

```bash
snow sql -c exp -q "CREATE DATABASE IF NOT EXISTS EXP_03"
pipx install schemachange
schemachange --help | head -5
```

**Expected (from docs):** `Database EXP_03 successfully created.` and the schemachange usage text.

### Step 2: Dry run (5 min)

```bash
cd variants/schemachange
schemachange deploy --config-folder . --dry-run
```

**Expected (from docs):** a list of the scripts it *would* run, in order: `V1.0.0`, `V1.1.0`, then `R__vw_orders`. Nothing changes in Snowflake.

**If a config key is rejected:** key names changed between schemachange versions. Compare `schemachange-config.yml` with `schemachange deploy --help`, and fix it there rather than adding flags.

**Record:** a dry run lists *scripts*, not the resulting *state*. Compare that with Terraform's plan on Day 3.

### Step 3: Deploy (5 min)

```bash
schemachange deploy --config-folder .
snow sql -c exp -q "SELECT * FROM EXP_03.CORE.VW_ORDERS"
snow sql -c exp -q "SELECT version, script, status, installed_on FROM EXP_03.SCHEMACHANGE.CHANGE_HISTORY ORDER BY installed_on"
```

**Expected (from docs):** the view returns 3 rows with `customer_key` filled in (`C001`, `C002`, `C001`). `CHANGE_HISTORY` has 3 rows: `1.0.0`, `1.1.0` and the repeatable script. The repeatable has no version, only a hash.

**Then run deploy again.** **Expected:** nothing is applied. Versions already in the history are skipped, and the repeatable is skipped because its hash didn't change.

**Record:** the history table *is* the state. Delete a row and schemachange will try to re-apply that script.

### Step 4: Contract, the second half of expand/contract (5 min)

The `V1.2.0` script that drops `cust_id` waits in `pending/` until "consumers have moved". Move it in now:

```bash
git mv pending/V1.2.0__contract_cust_id.sql migrations/
schemachange deploy --config-folder .
snow sql -c exp -q "DESC TABLE EXP_03.CORE.ORDERS"
```

**Expected (from docs):** `cust_id` is gone, and `VW_ORDERS` still works because it only reads `customer_key`.

**Why it matters:** the rename happened in two releases with no breakage. A one-step `RENAME COLUMN` would have broken every reader at once.

### Step 5: Failure halfway through a script (15 min)

Create `migrations/V1.3.0__add_customers.sql`:

```sql
CREATE TABLE core.customers (customer_key VARCHAR, customer_name VARCHAR);

INSERT INTO core.customers VALUES ('C001', 'Acme'), ('C002', 'Globex');

SELECT * FROM core.table_that_does_not_exist;
```

```bash
schemachange deploy --config-folder .
snow sql -c exp -q "SHOW TABLES LIKE 'CUSTOMERS' IN SCHEMA EXP_03.CORE"
snow sql -c exp -q "SELECT COUNT(*) FROM EXP_03.CORE.CUSTOMERS"
snow sql -c exp -q "SELECT version, status FROM EXP_03.SCHEMACHANGE.CHANGE_HISTORY ORDER BY installed_on DESC LIMIT 2"
```

**Expected (from docs):**
- The deploy fails on the third statement.
- `CUSTOMERS` **exists**: Snowflake commits DDL immediately, and the failure doesn't undo it.
- Whether the two inserted rows survived depends on schemachange's autocommit setting. Write down what you see.
- `1.3.0` is not recorded as applied.

**Now fix it:** delete the third statement and deploy again. **Expected:** it fails again, this time on `CREATE TABLE`, because the table already exists.

Make the script re-runnable: change it to `CREATE TABLE IF NOT EXISTS` (or `CREATE OR ALTER TABLE`), and guard the insert with a `MERGE` or `WHERE NOT EXISTS`. Deploy. **Expected:** success.

**Record:** on Snowflake, every migration must be safe to re-run, because a failure can leave half of it applied. On Postgres (Part B) the same failure rolls back cleanly, so the simulation would hide this risk.

---

## Part B: the same changes in Flyway, Liquibase and Atlas (Postgres)

### Step 6: Start Postgres (5 min)

```bash
cd ~/Documents/GitProjects/_DE_Projects/exp-devops-cicd/experiments/03-schema-migration-schemachange
docker network create exp03
docker run -d --rm --name exp03-pg --network exp03 -p 5432:5432 -e POSTGRES_PASSWORD=postgres postgres:16
sleep 5
docker exec exp03-pg psql -U postgres -c "CREATE DATABASE flyway_db" -c "CREATE DATABASE liquibase_db" -c "CREATE DATABASE atlas_db"
```

**Expected (verified):** three `CREATE DATABASE` lines.

### Step 7a: Flyway (15 min)

```bash
docker run --rm --network exp03 -v "$PWD/variants/flyway/sql:/flyway/sql" flyway/flyway:latest \
  -url=jdbc:postgresql://exp03-pg:5432/flyway_db -user=postgres -password=postgres migrate
```

**Expected (verified)**

```text
Schema history table "public"."flyway_schema_history" does not exist yet
Successfully validated 2 migrations (execution time 00:00.017s)
Creating Schema History table "public"."flyway_schema_history" ...
Current version of schema "public": << Empty Schema >>
Migrating schema "public" to version "1 - create orders"
Migrating schema "public" to version "2 - expand customer key"
Successfully applied 2 migrations to schema "public", now at version v2 (execution time 00:00.016s)
```

**Now edit an applied migration.** Add a comment line to `V1__create_orders.sql` and run `migrate` again.

**Expected (verified)**

```text
ERROR: Validate failed: Migrations have failed validation
Migration checksum mismatch for migration version 1
-> Applied to database : 1089430937
-> Resolved locally    : -1222437728
Either revert the changes to the migration, or run repair to update the schema history.
```

Your checksum numbers will differ. Revert the edit afterwards with `git checkout variants/flyway/sql`.

**Record:** Flyway refuses to run when history has been changed, while schemachange only re-checks repeatable scripts. Neither protects you from a script that runs fine but does the wrong thing.

### Step 7b: Liquibase (15 min)

Liquibase 5 no longer ships database drivers, so install the Postgres driver with `lpm` inside the container:

```bash
docker run --rm --network exp03 -v "$PWD/variants/liquibase:/liquibase/changelog" --entrypoint sh liquibase/liquibase:latest -c '
  lpm add postgresql --global >/dev/null 2>&1
  liquibase --url=jdbc:postgresql://exp03-pg:5432/liquibase_db --username=postgres --password=postgres \
    --search-path=/liquibase/changelog --changelog-file=changelog.sql update'
```

**Expected (verified)**

```text
Running Changeset: changelog.sql::1::exp03
Running Changeset: changelog.sql::2::exp03
UPDATE SUMMARY
Run:                          2
Previously run:               0
Liquibase command 'update' was executed successfully.
```

Without the `lpm` line, Liquibase fails with `Cannot find database driver: org.postgresql.Driver` (verified).

**Now roll back the last changeset.** Run the same command with `rollback-count --count=1` instead of `update`.

**Expected (verified):** `Rolling Back Changeset: changelog.sql::2::exp03` and `rollback-count was executed successfully`. Afterwards `orders` has only `order_id, cust_id, order_amount, ordered_at`.

**Record:** the rollback worked by **dropping `customer_key` and its backfilled values**. On a table with real data, a "successful" rollback is still lost data. That's why teams roll forward.

### Step 7c: Atlas, the declarative approach (20 min)

```bash
brew install ariga/tap/atlas
atlas schema apply \
  --url "postgres://postgres:postgres@localhost:5432/atlas_db?sslmode=disable" \
  --to file://variants/atlas/schema.sql \
  --dev-url "docker://postgres/16/dev"
```

**Expected (from docs):** Atlas prints the planned SQL (`CREATE TABLE "orders" …`) and asks you to approve or abort. Choose **Apply**.

**Now the rename test.** In `variants/atlas/schema.sql`, rename `cust_id` to `customer_key` and run the same command.

**Expected (from docs):** the plan contains `DROP COLUMN "cust_id"` and `ADD COLUMN "customer_key"`, not a rename. Atlas may also warn that the drop destroys data. **Choose Abort.**

**Record:** a diff engine compares shapes; it can't know your intent. Declarative tools need hints or an imperative step for renames and data moves. That's the rule of thumb from Day 3: declarative for things you can recreate, imperative for things holding data.

**Clean up Part B:**

```bash
docker rm -f exp03-pg && docker network rm exp03
```

---

## Part C: migrations in CI

### Step 8: Dry run on PRs, deploy on merge (20 min)

```bash
cd ~/Documents/GitProjects/_DE_Projects/exp-devops-cicd
cp experiments/03-schema-migration-schemachange/workflows/exp03-migrate.yml .github/workflows/
git switch -c exp03/ci
```

Add a new migration, `V1.4.0__add_channel.sql`, containing `ALTER TABLE core.orders ADD COLUMN IF NOT EXISTS channel VARCHAR;`. Commit, push and open a PR.

**Expected (from docs):**
- **On the PR:** the `migrate` job runs `--dry-run` and lists `V1.4.0` as pending. Snowflake is unchanged.
- **After merge:** the push run applies it, and `DESC TABLE EXP_03.CORE.ORDERS` shows `CHANNEL`.

**Why it matters:**
- **The dry run is the reviewer's evidence.** It shows which scripts will run, but not what the schema will look like afterwards.
- **`concurrency: cancel-in-progress: false`** queues a second migration behind the first instead of cancelling it. Cancelling a migration halfway is the one place cancellation is dangerous.

---

## Step 9: Write it up (25 min)

**What I tested** (README.md):

| # | Scenario | Expected | Result |
|---|---|---|---|
| 1 | schemachange dry run, then deploy | 3 scripts listed, then applied | |
| 2 | Re-deploy with no changes | Nothing applied | |
| 3 | Expand/contract rename over 2 releases | No reader breaks | |
| 4 | Failure halfway through on Snowflake | Table left behind | |
| 5 | Flyway: edit an applied migration | Checksum mismatch, blocked | |
| 6 | Liquibase rollback | Column and data dropped | |
| 7 | Atlas: rename in desired state | Planned as DROP + ADD | |
| 8 | CI: dry run on PR, deploy on merge | As described | |

**Paper exercise for DCM:** in `variants/snowflake-declarative-dcm/`, write the final `core.orders` as a single `CREATE OR ALTER TABLE`. Note what it can't express: the backfill in `V1.1.0`.

Write `docs/adr/ADR-003-schema-change.md`. Name the approach (imperative for data-bearing tables, re-runnable scripts), and state when you'd accept declarative.

## Done when

- [ ] You've seen each of the four failure modes yourself
- [ ] The CI dry run and deploy work
- [ ] ADR-003 is written
