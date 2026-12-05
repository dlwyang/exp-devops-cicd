# Run sheet: exp 05, dbt slim CI on Snowflake

**Day 4 middle · about 2 hours · GitHub + Snowflake trial**

**What you're proving:** with prod's `manifest.json` saved as state, a PR builds only the models it changed plus their downstream, into its own clone. Everything else is read from prod (`--defer`).

**How to read the expected outcomes**
- **Expected (verified):** I ran this step offline on 5 Dec 2026 (dbt-core 1.12.8, dbt-snowflake 1.12.6), with `dbt parse` and `dbt ls`, which need no Snowflake connection. The output is real.
- **Expected (from docs):** not run here. All steps against Snowflake fall in this group.

**Before you start:** exp 06 is done (seed data exists, and the PR environment workflow is on `main`). `source .env.snowflake`.

**The project** (`dbt/`)

| Layer | Models |
|---|---|
| staging (views) | `stg_orders`, `stg_customers` |
| marts (tables) | `fct_orders`, `fct_daily_revenue`, `dim_customers` |
| tests | 13 generic tests in YAML, plus 1 singular test (`assert_orders_volume_stable`) |

`profiles.yml` has three targets:
- `prod`: `ANALYTICS_PROD`
- `dev`: `EXP_05_DEV`, for your laptop
- `ci`: `PR_<n>`, the PR clone

---

## Step 1: Install and parse (10 min)

```bash
cd experiments/05-dbt-slim-ci-snowflake
source ../../.venv/bin/activate
pip install -r requirements.txt
cd dbt
export DBT_PROFILES_DIR=.
dbt parse
dbt ls --resource-type model
```

**Expected (verified):** parse finishes with no warnings, then `dbt ls` lists the five models. Run it again with `--resource-type test` and you'll see 14 tests.

---

## Step 2: Build dev, then prod, from your laptop (15 min)

```bash
snow sql -c exp -q "CREATE DATABASE IF NOT EXISTS EXP_05_DEV"
dbt build --target dev
dbt build --target prod
```

**Expected (from docs):** both runs end with

```text
Completed successfully
Done. PASS=19 WARN=0 ERROR=0 SKIP=0 TOTAL=19
```

That's 5 models plus 14 tests. Your timings will vary.

**Check:** `snow sql -c exp -q "SELECT * FROM ANALYTICS_PROD.ANALYTICS.FCT_DAILY_REVENUE ORDER BY order_date DESC LIMIT 5"`.

**Record:** the wall-clock time of a full build. This is the baseline slim CI has to beat.

---

## Step 3: Try state selection offline (15 min)

You don't need Snowflake for this step. It shows what slim CI will select before you wire it into CI.

```bash
mkdir -p prod-state && cp target/manifest.json prod-state/
echo "-- tweak" >> models/marts/fct_daily_revenue.sql
dbt ls --select state:modified+ --state prod-state
```

**Expected (verified)**

```text
fct_daily_revenue
not_null_fct_daily_revenue_order_date
unique_fct_daily_revenue_order_date
```

Undo that change, then edit an upstream model:

```bash
git checkout models/marts/fct_daily_revenue.sql
echo "-- tweak" >> models/staging/stg_orders.sql
dbt ls --select state:modified+ --state prod-state --resource-type model
```

**Expected (verified)**

```text
dim_customers
fct_daily_revenue
fct_orders
stg_orders
```

Then run `git checkout models/staging/stg_orders.sql`.

**Why it matters:** the `+` means "and everything downstream". A change near the source rebuilds most of the DAG, and a change at the edge rebuilds one model. Slim CI saves the most on wide, deep projects.

---

## Step 4: Turn on CI (15 min)

```bash
cd ~/Documents/GitProjects/_DE_Projects/exp-devops-cicd
git switch main && git pull
cp experiments/05-dbt-slim-ci-snowflake/workflows/exp05-dbt.yml .github/workflows/
git add -A && git commit -m "exp05: dbt slim CI" && git push
gh run watch "$(gh run list --workflow exp05-dbt.yml --limit 1 --json databaseId -q '.[0].databaseId')"
```

**Expected (from docs):** the `prod` job runs a full `dbt build --target prod` with `PASS=19`, then uploads the artifact `dbt-prod-state`. Check with `gh run view --log | grep -i artifact`.

**Why it matters:** the prod manifest now lives in GitHub, tied to the run that built prod. Every PR will compare against it.

---

## Step 5: A PR that changes one mart (20 min)

```bash
git switch -c exp05/edge-change
```

In `models/marts/fct_daily_revenue.sql`, add a column: `AVG(net_revenue) AS avg_order_revenue,` after `order_count`. Then:

```bash
git commit -am "exp05: add avg_order_revenue" && git push -u origin exp05/edge-change
gh pr create --fill
gh pr checks --watch
```

**Expected (from docs):** two workflows run, `exp06-pr-env` (`up`) and `exp05-dbt` (`ci`). In the `ci` log:

```text
prod manifest from run: <run id>
...
Found 5 models, 14 data tests, 2 sources, ...
1 of 3 START sql table model ANALYTICS.fct_daily_revenue ............ [RUN]
...
Done. PASS=3 WARN=0 ERROR=0 SKIP=0 TOTAL=3
```

That's 1 model and 2 tests, against 19 nodes for a full build.

**Check:** `snow sql -c exp -q "SELECT * FROM PR_<n>.ANALYTICS.FCT_DAILY_REVENUE LIMIT 3"` shows the new column, and prod doesn't have it.

**Record:** node count and duration compared with Step 2.

---

## Step 6: A PR that changes staging (10 min)

On the same branch, edit `models/staging/stg_orders.sql`. For example, add `UPPER(customer_id) AS customer_id_upper,`. Push.

**Expected (from docs):** `PASS` covers 4 models plus their tests. `stg_customers` is not rebuilt, because the unchanged parent is read from prod through `--defer`.

---

## Step 7: Merge and watch the state move forward (10 min)

```bash
gh pr merge --squash --delete-branch
```

**Expected (from docs):**
- `exp06-pr-env` runs `down` and drops `PR_<n>`.
- `exp05-dbt` runs `prod`, which rebuilds prod with the new column and uploads a **new** `dbt-prod-state`.

The next PR compares against this new manifest.

**Record:** what happens if two PRs merge close together and the second PR's CI ran against the *older* manifest. Look up whether "merge queue" solves it.

---

## Step 8: Write it up (15 min)

**What I tested** (README.md):

| # | Scenario | Expected | Result |
|---|---|---|---|
| 1 | Full build | 19 nodes | |
| 2 | Offline: change a mart | 1 model + 2 tests selected | |
| 3 | Offline: change staging | 4 models selected | |
| 4 | PR: change a mart | 3 nodes built in `PR_<n>` | |
| 5 | PR: change staging | Downstream only, parent deferred | |
| 6 | Merge | Prod rebuilt, new state uploaded | |

**Paper (dbt Cloud):** in `variants/dbt-cloud-ci/README.md`, list what dbt Cloud CI does for you that this workflow does by hand:
- keeping the prod state
- deferral
- PR schemas and cleaning them up
- commenting on PRs

Then note what that costs.

ADR-007 comes after exp 07, which covers both.

## Done when

- [ ] Offline selection matched the expected lists
- [ ] A PR built only the changed nodes into its clone
- [ ] Merging produced a new prod manifest
