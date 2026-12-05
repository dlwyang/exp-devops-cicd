# Run sheet: exp 13, DORA metrics and freshness alerts

**Day 7 morning · about 1.5 hours · GitHub + Snowflake trial**

**What you're proving:**
- **DORA without new tooling:** the four DORA metrics come from data GitHub already recorded during the week.
- **Alert on what consumers notice:** a freshness alert fires on stale data. Its incident issue opens when the alert fires and closes when you resolve it, which gives you time to restore.
- **Two places a check can live:** compare a check in CI with one that lives next to the data.

**How to read the expected outcomes**
- **Expected (verified):** I ran this step on 5 Dec 2026 against this repo, and the output is real.
- **Expected (from docs):** not run here.

**Before you start:** exp 08 has run at least twice, with prod approved, so there are deployments to measure. The seed data from exp 06 exists. `source .env.snowflake`.

---

## Step 1: DORA from GitHub's own records (20 min)

```bash
cd ~/Documents/GitProjects/_DE_Projects/exp-devops-cicd
python3 experiments/13-observability-dora-alerts/src/dora.py --days 30
```

**Expected:** a markdown table of the four metrics.
- **From docs:** after exp 08, deployment frequency counts your approved prod runs. Lead time is roughly commit to prod, including your approval wait. Change failure rate counts failed `exp08-release` runs.
- **Verified, before exp 08 existed:**

```text
warning: gh run list failed: HTTP 404: workflow exp08-release.yml not found on the default branch ...
| Deployment frequency | 0 prod deploys (0.0/week) | deployments API |
| Lead time for changes (median) | n/a | commit time to deploy |
| Change failure rate | n/a | exp08-release.yml runs |
| Time to restore (median) | n/a | closed `incident` issues |
```

**Read `src/dora.py`:** every number comes from a `gh` call (deployments, commits, runs and issues). That's why exp 08 used Environments: they create the deployment records.

**Record:**
- **The four numbers.**
- **Which ones mislead.** For example, does a failed run that never reached prod count as a "change failure"? DORA counts failures *in production*.

---

## Step 2: The freshness check locally (10 min)

```bash
pip install "snowflake-connector-python>=3.17"
python3 experiments/13-observability-dora-alerts/src/check_freshness.py; echo "exit: $?"
FRESHNESS_SLA_HOURS=1000 python3 experiments/13-observability-dora-alerts/src/check_freshness.py; echo "exit: $?"
```

**Expected (from docs):** the seed data's `loaded_at` is when you ran the seed.
- **First run:** probably `BREACH: orders are N h old, SLA is 2 h` and `exit: 1`.
- **Second run, with a huge SLA:** `OK` and `exit: 0`.

---

## Step 3: Freshness in CI, opening an incident (20 min)

```bash
cp experiments/13-observability-dora-alerts/workflows/exp13-freshness.yml .github/workflows/
git add -A && git commit -m "exp13: freshness alert" && git push
gh workflow run exp13-freshness.yml -f sla_hours=0.01
```

**Expected (from docs):** the run fails on purpose, and **one** issue appears, labelled `incident`:

```bash
gh issue list --label incident
```

**Run it again** with the same command.

**Expected:** the run fails again, with `An incident is already open; not opening another.`, and still only one issue.

**Restore:** re-run the seed (`snow sql -c exp -f shared/snowflake/seed/01_raw_data.sql`), then `gh workflow run exp13-freshness.yml -f sla_hours=2`.

**Expected:** a green run. Then close the issue:

```bash
gh issue close <number> --comment "Data reloaded"
```

**Record:**
- **Time to restore:** issue opened to issue closed. This is the number `dora.py` reports.
- **The duplicate guard:** without it, a 6-hourly schedule would open four issues a day for one incident.

---

## Step 4: The same check as a Snowflake ALERT (15 min)

Run `sql/alert.sql` in Snowsight as `DEPLOYER`, then:

```sql
ALTER ALERT EXP_13.OPS.ORDERS_FRESHNESS RESUME;
EXECUTE ALERT EXP_13.OPS.ORDERS_FRESHNESS;           -- run now instead of waiting an hour
SELECT * FROM EXP_13.OPS.INCIDENTS;
SELECT name, state, scheduled_time, completed_time
FROM TABLE(EXP_13.INFORMATION_SCHEMA.ALERT_HISTORY())
ORDER BY scheduled_time DESC LIMIT 5;
ALTER ALERT EXP_13.OPS.ORDERS_FRESHNESS SUSPEND;     -- stop spending credits
```

**Expected (from docs):** if the data is over 2 hours old, `INCIDENTS` gets a row and `ALERT_HISTORY` shows `TRIGGERED`. Otherwise the state is `CONDITION_FALSE`.

**Record:** compare the GHA check and the ALERT:

| | GitHub Actions check | Snowflake ALERT |
|---|---|---|
| Where it runs | GitHub runner | Next to the data |
| Timing | Best effort; scheduled runs can be delayed, and are disabled after 60 days without repo activity | Snowflake schedule |
| Cost | Free minutes on a public repo | Warehouse credits per run |
| Who gets told | GitHub issue, which is visible to engineers | A table, unless you add a notification integration |

---

## Step 5: DORA again (5 min)

Run `dora.py` again.

**Expected:** **Time to restore** now has a value from the issue you closed in Step 3.

Save the output to `docs/dora-week1.md`.

---

## Step 6: Write it up (10 min)

**What I tested** (README.md): one row per step.

**Clean up:**

```bash
gh workflow disable exp13-freshness.yml
snow sql -c exp -q "DROP DATABASE EXP_13"
```

## Done when

- [ ] `docs/dora-week1.md` has four real numbers, or "n/a" with the reason
- [ ] A breach opened exactly one incident, and closing it produced a time to restore
- [ ] The ALERT ran once and was suspended
