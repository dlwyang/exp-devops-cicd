# Run sheet: exp 06, a Snowflake clone per pull request

**Day 4 start · about 1.5 hours · GitHub + Snowflake trial**

**What you're proving:** each PR can get a full, isolated copy of production in seconds and at almost no storage cost. The hard part is the lifecycle around the clone: creating it, refreshing it, dropping it, and cleaning up after missed events. You'll build and break each of these.

**How to read the expected outcomes**
- **Expected (verified):** I ran this step, and the output is real.
- **Expected (from docs):** not run here (no Snowflake account).

**Before you start:** Day 0 and exp 02 are done (the `dev` environment has `SNOWFLAKE_PRIVATE_KEY`). `source .env.snowflake`.

---

## Step 1: Seed production raw data (10 min)

```bash
snow sql -c exp -f shared/snowflake/seed/01_raw_data.sql
```

**Expected (from docs):** the last statement returns:

| TABLE_NAME | ROW_COUNT |
|---|---|
| customers | 200 |
| orders | 5000 |

**Why it matters:** exp 05, 06, 07 and 13 all read `ANALYTICS_PROD.RAW`. This is your stand-in for "real production data".

---

## Step 2: Clone by hand and measure it (15 min)

```sql
-- Snowsight, as DEPLOYER
CREATE DATABASE PR_MANUAL CLONE ANALYTICS_PROD;
SELECT COUNT(*) FROM PR_MANUAL.RAW.ORDERS;
SELECT table_name, active_bytes, clone_group_id
FROM PR_MANUAL.INFORMATION_SCHEMA.TABLE_STORAGE_METRICS
WHERE table_schema = 'RAW';
```

**Expected (from docs)**
- The clone finishes in seconds and counts 5000 rows.
- `ACTIVE_BYTES` is 0, or close to it, for the cloned tables. The clone shares storage with prod until something changes.

**Now change the clone:**

```sql
DELETE FROM PR_MANUAL.RAW.ORDERS WHERE order_id <= 100;
SELECT COUNT(*) FROM ANALYTICS_PROD.RAW.ORDERS;   -- prod
SELECT COUNT(*) FROM PR_MANUAL.RAW.ORDERS;        -- clone
```

**Expected (from docs):** prod still has 5000 rows and the clone has 4900. The storage metrics take a while to refresh, but `ACTIVE_BYTES` for the clone's `ORDERS` grows once the changed data is written.

**Check grants:**

```sql
SHOW GRANTS ON DATABASE ANALYTICS_PROD;
SHOW GRANTS ON DATABASE PR_MANUAL;
SHOW GRANTS ON TABLE PR_MANUAL.RAW.ORDERS;
```

**Record:**
- **Container vs child grants:** grants on the database itself are *not* copied to the clone, while grants on child objects (schemas, tables) are.
- **Ownership:** the clone is owned by whoever created it, here `DEPLOYER`.
- **Real accounts:** masking and row access policies come along with child objects. Check that before giving PR clones to people who can't see prod data.

`DROP DATABASE PR_MANUAL;`

---

## Step 3: Automate it on pull requests (20 min)

```bash
cd ~/Documents/GitProjects/_DE_Projects/exp-devops-cicd
git switch main && git pull
cp experiments/06-ephemeral-env-zero-copy-clone/workflows/exp06-pr-env.yml .github/workflows/
git add .github/workflows/exp06-pr-env.yml && git commit -m "exp06: PR environments" && git push
git switch -c exp06/try-clone
echo "" >> experiments/06-ephemeral-env-zero-copy-clone/docs/notes.md
git commit -am "exp06: trigger" && git push -u origin exp06/try-clone
gh pr create --fill
```

**Expected (from docs):** the `exp06-pr-env` run shows `up` succeeding, while `down` and `reap` are skipped. Then:

```bash
snow sql -c exp -q "SHOW DATABASES LIKE 'PR\_%'"
```

lists `PR_<your PR number>`.

**Push again:** add a line to `notes.md`, commit and push.

**Expected:** `up` runs again but changes nothing (`IF NOT EXISTS`). Any data you changed in the clone is still there.

**Record:** the refresh trade-off.
- `IF NOT EXISTS` keeps the PR's work between pushes, but the clone drifts away from prod.
- `CREATE OR REPLACE` gives a fresh copy on every push, but throws away what the PR built.

Write down which you'd choose, and for what kind of PR.

---

## Step 4: Close the PR (5 min)

```bash
gh pr close --delete-branch
```

**Expected (from docs):** a new run where `down` succeeds, after which `SHOW DATABASES LIKE 'PR\_%'` no longer lists the database.

---

## Step 5: The reaper catches what `down` misses (15 min)

Simulate a missed close event. A clone could be orphaned because `down` failed, because the workflow file changed, or because someone created a clone by hand.

```sql
CREATE DATABASE PR_999 CLONE ANALYTICS_PROD;
```

```bash
gh workflow run exp06-pr-env.yml
gh run watch "$(gh run list --workflow exp06-pr-env.yml --limit 1 --json databaseId -q '.[0].databaseId')"
```

**Expected (from docs):** the `reap` job log shows

```text
drop  PR_999 (PR #999 is NOT_FOUND)
```

and any clone for a still-open PR shows `keep`.

**If `reap` fails on the `snow sql --format json` line:** check what your Snowflake CLI version outputs for `SHOW DATABASES` (`snow sql -c exp --format json -q "SHOW DATABASES LIKE 'PR\_%'"`). The key may be `name` or `"name"` in a nested structure. Adjust the `jq` filter in `src/reap.sh`.

**Record:** the reaper is the real safety net. Event-driven cleanup alone always leaks eventually.

---

## Step 6: Write it up (15 min)

**What I tested** (README.md):

| # | Scenario | Expected | Result |
|---|---|---|---|
| 1 | Manual clone: time and storage | Seconds, about 0 bytes | |
| 2 | Change in clone | Prod unaffected | |
| 3 | Grants on cloned DB vs child objects | Container grants not copied | |
| 4 | PR opened | `PR_<n>` created | |
| 5 | PR pushed again | Clone kept | |
| 6 | PR closed | `PR_<n>` dropped | |
| 7 | Orphaned clone | Reaper drops it | |

Write `docs/adr/ADR-006-pr-environments.md`. Cover:
- **Isolation level:** clone per PR, compared with schema per PR.
- **Refresh policy:** keep the clone between pushes, or replace it on every push.
- **Cleanup:** the `down` job plus the reaper.
- **Who may see prod-cloned data.**

## Done when

- [ ] You've seen a clone's storage start near zero and grow after a change
- [ ] A PR created and dropped its own database
- [ ] The reaper dropped an orphan
- [ ] ADR-006 is written
