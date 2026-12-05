# Run sheet: exp 11, testing and deploying orchestration code

**Day 6 · about 70 minutes · laptop + GitHub + Snowflake trial**

**What you're proving:**
- **Orchestration code can be tested in CI without a scheduler.** Airflow's DAG integrity and policy tests and Dagster's in-memory materialisation both do this.
- **Each orchestrator deploys a different kind of thing:**
  - **Airflow:** DAG files in a folder.
  - **Dagster:** code locations built around assets.
  - **Snowflake Tasks:** SQL objects deployed by migrations, so the schedule becomes part of the schema.

**How to read the expected outcomes**
- **Expected (verified):** I ran this step on 5 Dec 2026 (Airflow 3.4.0 and Dagster 1.13.32 on Python 3.13), and the output is real.
- **Expected (from docs):** not run here. All Snowflake steps fall in this group.

**Two things the verification caught while I wrote this lab**
- **Airflow 3.4 changed `DagBag`.** It no longer accepts `include_examples`, and it now lives in `airflow.dag_processing.dagbag` (still importable from `airflow.models`).
- **Dagster type-checks return annotations at runtime.** An asset annotated `-> float` that returned an `int` failed with `DagsterTypeCheckDidNotPass`.

---

## Part A: Airflow (25 min)

### Step 1: Install Airflow with its constraints file

```bash
cd experiments/11-orchestrator-deploy-airflow/variants/airflow
python3 -m venv .venv && source .venv/bin/activate
PY=$(python -c 'import sys;print(f"{sys.version_info.major}.{sys.version_info.minor}")')
pip install -r requirements.txt --constraint "https://raw.githubusercontent.com/apache/airflow/constraints-3.4.0/constraints-$PY.txt"
python -c "import airflow; print(airflow.__version__)"
```

**Expected (verified):** `3.4.0`. The install took about 35 seconds.

**Why constraints:** Airflow pins hundreds of dependencies per release. Installing without the constraints file lets pip pick newer versions that Airflow wasn't tested with. That's the most common reason "it works on my laptop, not in the image".

### Step 2: Run the DAG tests

```bash
export AIRFLOW_HOME=$(mktemp -d) AIRFLOW__CORE__LOAD_EXAMPLES=False
pytest -q
```

**Expected (verified)**

```text
....                                                                     [100%]
4 passed in 1.05s
```

**Read `tests/test_dags.py`:** the tests only *parse* the DAG folder, with no scheduler, database or workers. That's why they're fast enough for every PR.

### Step 3: Break the DAG two ways

**(a) A policy break.** In `dags/orders_daily.py`, delete `"owner": "data-platform", ` from `default_args`, then run `pytest -q`.

**Expected (verified)**

```text
E           AssertionError: orders_daily: set an owner
FAILED tests/test_dags.py::test_every_dag_has_a_real_owner_and_retries - Asse...
1 failed, 3 passed
```

**(b) A syntax break.** Put the owner back, then add a line `this is not python(` at the end of the file and run `pytest -q`.

**Expected (verified)**

```text
SyntaxError: '(' was never closed
FAILED tests/test_dags.py::test_no_import_errors - AssertionError: assert {'/...
FAILED tests/test_dags.py::test_at_least_one_dag - assert {}
2 failed, 2 passed
```

Undo with `git checkout dags/`.

**Record:** without these tests, a syntax error only shows up as a DAG that silently disappears from the Airflow UI after deploy. The policy test is where team rules live: an owner, retries, tags, no catchup.

---

## Part B: Dagster (15 min)

### Step 4: Run the asset tests

```bash
deactivate
cd ../dagster
python3 -m venv .venv && source .venv/bin/activate
pip install -r requirements.txt
pytest -q
```

**Expected (verified)**

```text
2 passed
```

**Read `orders_assets/assets.py`:** you declare *what data should exist* (`raw_orders`, `daily_revenue`), and Dagster works out the order to build them in. In Airflow you declare *tasks* and wire their order yourself.

### Step 5: See the runtime type check

In `assets.py`, change `return float(sum(...))` back to `return sum(...)`. Run `pytest -q`.

**Expected (verified)**

```text
DagsterTypeCheckDidNotPass: Type check failed for step output "result" - expected type "Float". Description: Value "100" of python type "int" must be a float.
1 failed, 1 passed
```

Put `float(...)` back.

**Record:**
- **Dagster** checks types at runtime and catches a class of bug before deploy.
- **Airflow** passes whatever a task returns.

**Optional:** run `dagster dev -m orders_assets.assets` and open http://localhost:3000 to see the asset graph and the schedule.

---

## Part C: Snowflake Tasks, where the schedule is schema (20 min)

### Step 6: Deploy the task graph with schemachange

```bash
deactivate
cd ../snowflake-tasks
source ~/Documents/GitProjects/_DE_Projects/exp-devops-cicd/.env.snowflake
snow sql -c exp -q "CREATE DATABASE IF NOT EXISTS EXP_11"
schemachange deploy --root-folder migrations --connection-name exp \
  --snowflake-database EXP_11 \
  --change-history-table EXP_11.SCHEMACHANGE.CHANGE_HISTORY --create-change-history-table
snow sql -c exp -q "SHOW TASKS IN SCHEMA EXP_11.CORE"
```

**Expected (from docs):** two tasks, `REFRESH_DAILY_REVENUE` (with the cron schedule) and `LOG_REFRESH` (with a predecessor), both `suspended`.

### Step 7: Run it once, then suspend it

```sql
-- Snowsight, as DEPLOYER
SELECT SYSTEM$TASK_DEPENDENTS_ENABLE('EXP_11.CORE.REFRESH_DAILY_REVENUE');  -- resumes the whole graph
EXECUTE TASK EXP_11.CORE.REFRESH_DAILY_REVENUE;                             -- run now, don't wait for 06:00
-- wait about a minute
SELECT name, state, scheduled_time, completed_time, error_message
FROM TABLE(EXP_11.INFORMATION_SCHEMA.TASK_HISTORY())
ORDER BY scheduled_time DESC LIMIT 5;
SELECT * FROM EXP_11.CORE.REFRESH_LOG;
ALTER TASK EXP_11.CORE.REFRESH_DAILY_REVENUE SUSPEND;                       -- stop spending credits
```

**Expected (from docs):** `TASK_HISTORY` shows both tasks `SUCCEEDED`, child after root. `REFRESH_LOG` has one row.

### Step 8: Redeploy while the graph is running

Resume the root again with `SYSTEM$TASK_DEPENDENTS_ENABLE`. Edit a comment in `R__orders_task_graph.sql` and run the `schemachange deploy` command from Step 6 again.

**Expected (from docs, verify):** changing a task while its root task is resumed may fail. Snowflake wants the root suspended before tasks in the graph change.

**Record:** what you saw. If it failed, a production deploy of task graphs has to suspend, deploy, then resume. That's an imperative step that a purely declarative script can't express. Suspend the root afterwards.

---

## Step 9: Orchestration tests in CI (10 min)

```bash
cd ~/Documents/GitProjects/_DE_Projects/exp-devops-cicd
cp experiments/11-orchestrator-deploy-airflow/workflows/exp11-orchestration.yml .github/workflows/
git switch -c exp11/ci && git add -A && git commit -m "exp11: orchestration tests" && git push -u origin exp11/ci
gh pr create --fill && gh pr checks --watch
```

**Expected (from docs):** `airflow` and `dagster` both pass. Push the policy break from Step 3a and `airflow` turns red.

---

## Step 10: Write it up (10 min)

**What I tested** (README.md): one row per step 2, 3a, 3b, 4, 5, 6, 7 and 8.

Write `docs/adr/ADR-010-orchestrator.md`. Pick one orchestrator for a Snowflake-centric team and justify it on:
- how deploys work
- testability in CI
- what you'd have to run and operate yourself
- how close the schedule sits to the data

**Clean up:** `DROP DATABASE EXP_11;`, and close the PR.

## Done when

- [ ] Airflow tests caught a policy break and a syntax error
- [ ] Dagster tests caught a type error
- [ ] A Snowflake task graph was deployed by a migration, ran once, and was suspended
- [ ] ADR-010 is written
