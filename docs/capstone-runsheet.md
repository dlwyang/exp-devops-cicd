# Run sheet: Day 7 capstone, one change through the whole pipeline

**Day 7 afternoon · about 3.5 hours · everything from the week**

**What you're proving:** the pieces you built separately work as one delivery system. You'll push one change through every stage, break it once on purpose, and time the recovery.

Every stage below points to the lab where you built it. If a stage doesn't work, the fix lives in that lab's run sheet.

---

## The path

```text
pre-commit (00)
  → PR CI: lint + tests (01)
  → PR clone (06) → slim dbt build + quality gates (05, 07)
  → merge
  → build bundle once (08) → dev → uat → prod with approval (08)
  → blue/green cutover (09)
  → deployment recorded → DORA (13)
```

---

## Step 1: Pick the change (10 min)

Add a column `is_high_value` (`order_amount >= 300`) to `fct_orders` in the exp 05 dbt project. Then add a test that it's never null.

---

## Step 2: Local and PR stages (45 min)

1. **Commit locally.** Expect pre-commit to pass, after fixing anything it flags. *(exp 00)*
2. **Push and open a PR.** Expect:
   - `exp06-pr-env/up` creates `PR_<n>`
   - `exp05-dbt/ci` builds `fct_orders` and its downstream into the clone, plus tests
   - `exp12-security` jobs pass

   *(exp 05, 06, 12)*
3. **Check the clone:** `SELECT is_high_value, COUNT(*) FROM PR_<n>.ANALYTICS.FCT_ORDERS GROUP BY 1`.

**Record:** time from push to all checks green.

---

## Step 3: Break it on purpose (30 min)

Push a commit that makes the new test fail, for example by changing the column to `NULL` for some rows.

**Expected:** `exp05-dbt/ci` fails and downstream models are skipped *(exp 07)*. Merging is blocked if you turned branch protection back on *(exp 07, step 8)*.

Fix it and push. **Record:**
- **Time to detect:** push to red.
- **Time to fix:** red to green.

---

## Step 4: Merge and promote (45 min)

1. **Merge the PR.** Expect:
   - `exp06-pr-env/down` drops the clone
   - `exp05-dbt/prod` rebuilds prod and saves new state
2. **Ship a migration with it.** Add a matching migration in exp 08, for example a view exposing `is_high_value`. Push it to `main`. Expect build → dev → uat → prod waiting → approve → prod. *(exp 08)*
3. **Check prod.** The same release SHA appears in `EXP_08_DEV`, `EXP_08_UAT` and `EXP_08_PROD`. *(exp 08, step 5)*

---

## Step 5: Cut over with blue/green (30 min)

Rebuild the exp 09 setup. Build green with the new column, audit it, swap it in, then roll back and swap forward again. *(exp 09)*

**Record:**
- **Grant behaviour:** what happened to grants after the swap.
- **Rollback time.**

---

## Step 6: Measure (20 min)

Run `python3 experiments/13-observability-dora-alerts/src/dora.py --days 7`. Append the result to `docs/dora-week1.md` *(exp 13)*.

---

## Step 7: Write up the week (40 min)

1. **README index:** set each experiment's status, and add a one-line verdict to its row.
2. **Pipeline diagram:** in `docs/capstone.md`, draw the pipeline you actually ran, with real timings per stage.
3. **ADR check:** go through `docs/adr/`. Are ADR-001 to ADR-010 all written, and do they still agree with each other?
4. **Open questions for week 2:** candidates include SQLMesh, Iceberg branching, data contracts, a remote Terraform state backend, and OIDC for every environment.

**Clean up for the end of the trial:**
- `terraform destroy` (exp 04)
- `gh workflow disable` for scheduled workflows (exp 06 reaper, exp 13)
- drop the experiment databases

Keep `ANALYTICS_PROD` until the trial ends.

## Done when

- [ ] One change went from commit to prod through every stage
- [ ] A deliberate failure was caught before merge, and its recovery was timed
- [ ] DORA numbers are recorded and the README index is complete
