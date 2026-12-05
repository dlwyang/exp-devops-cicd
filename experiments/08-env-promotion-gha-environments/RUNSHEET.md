# Run sheet: exp 08, build once, promote through environments

**Day 5 morning · about 2.5 hours · GitHub (public repo) + Snowflake trial**

**What you're proving:**
- **One bundle, built once, travels dev → uat → prod.** Each environment adds only its own config and secrets, plus approval rules.
- **Prod waits for a human,** and only accepts deploys from `main`.
- **Every deploy is recorded.** That record feeds the DORA metrics on Day 7.

**How to read the expected outcomes**
- **Expected (verified):** I ran this step, and the output is real.
- **Expected (from docs):** not run here.

**Before you start:** exp 02 and 03 are done. This repo must be **public**: Environments with required reviewers aren't available for private repos on the free plan.

**Files**

| File | What it is |
|---|---|
| `migrations/` | Two versioned migrations, plus `A__record_release.sql`, which always runs and writes the release SHA into `CORE.RELEASE_LOG` |
| `workflows/exp08-release.yml` | `build` → `dev` → `uat` → `prod` |
| `workflows/_deploy.yml` | The reusable deploy job, called three times |

---

## Step 1: Create the uat and prod environments with their own config (15 min)

```bash
cd ~/Documents/GitProjects/_DE_Projects/exp-devops-cicd
gh api -X PUT "repos/{owner}/{repo}/environments/uat" > /dev/null
for env in dev uat prod; do
  gh variable set WAREHOUSE_DB --env $env --body "EXP_08_$(echo $env | tr a-z A-Z)"
done
gh secret set SNOWFLAKE_PRIVATE_KEY --env uat  < ~/.snowflake/keys/gha_deployer.p8
gh secret set SNOWFLAKE_PRIVATE_KEY --env prod < ~/.snowflake/keys/gha_deployer.p8
gh variable list --env prod
```

**Expected (from docs):** `WAREHOUSE_DB  EXP_08_PROD`.

**Why it matters:** the deploy job is identical everywhere. `vars.WAREHOUSE_DB` and `secrets.SNOWFLAKE_PRIVATE_KEY` resolve to different values depending on which `environment:` the job declares. That's 12-factor config.

**Note:** for the lab, all three environments share one key. In a real team each would have its own identity, with prod on OIDC as in exp 02.

---

## Step 2: Protect prod (10 min)

```bash
ME=$(gh api user -q .id)
gh api -X PUT "repos/{owner}/{repo}/environments/prod" --input - <<EOF
{"reviewers":[{"type":"User","id":$ME}],
 "deployment_branch_policy":{"protected_branches":false,"custom_branch_policies":true}}
EOF
gh api -X POST "repos/{owner}/{repo}/environments/prod/deployment-branch-policies" -f name=main -f type=branch
```

**Expected (from docs):** in **Settings → Environments → prod**, **Required reviewers** lists you, and **Deployment branches** allows only `main`.

---

## Step 3: Turn on the release workflow (5 min)

```bash
cp experiments/08-env-promotion-gha-environments/workflows/_deploy.yml .github/workflows/
cp experiments/08-env-promotion-gha-environments/workflows/exp08-release.yml .github/workflows/
git add -A && git commit -m "exp08: release pipeline" && git push
```

The push includes `migrations/`, so the release starts on its own.

---

## Step 4: Watch it promote, then approve prod (20 min)

```bash
gh run watch "$(gh run list --workflow exp08-release.yml --limit 1 --json databaseId -q '.[0].databaseId')"
```

**Expected (from docs)**
- `build` → `dev / deploy` → `uat / deploy` all pass.
- `prod / deploy` shows **Waiting**, and the run page has a **Review deployments** button. You also get an email.

**Approve it:** open the run in the browser, choose **Review deployments**, tick `prod`, then **Approve and deploy**.

**Expected (from docs):** `prod / deploy` runs and passes.

**Record:** how long the run waited for approval. That wait counts towards lead time on Day 7.

---

## Step 5: Prove it was the same bundle everywhere (10 min)

In the run log, open the step **Same digest in every environment** in each of the three deploy jobs.

**Expected (from docs):** the same `sha256` hash appears three times.

Then in Snowflake:

```bash
for env in DEV UAT PROD; do
  snow sql -c exp -q "SELECT '$env' AS env, release_sha, deployed_at FROM EXP_08_$env.CORE.RELEASE_LOG ORDER BY deployed_at DESC LIMIT 1"
done
```

**Expected (from docs):** all three show the same 7-character `release_sha`, which is the commit you pushed.

**Why it matters:** UAT tested exactly what prod received. If each environment rebuilt from source, a dependency or base image could change in between, and "tested in UAT" would no longer mean "tested what shipped".

---

## Step 6: Prod refuses a deploy from a branch (10 min)

```bash
git switch -c exp08/not-main && git push -u origin exp08/not-main
gh workflow run exp08-release.yml --ref exp08/not-main
```

**Expected (from docs):** dev and uat deploy, because they have no branch rule. `prod / deploy` fails straight away with a message like `Branch "exp08/not-main" is not allowed to deploy to prod due to environment protection rules.`

**Record:** the rule lives in the environment, not in the workflow file. Someone who edits the YAML can't remove it.

```bash
git switch main && git push origin --delete exp08/not-main
```

---

## Step 7: The deployment record (10 min)

```bash
gh api "repos/{owner}/{repo}/deployments?environment=prod" --jq '.[] | {sha: .sha[0:7], created_at, creator: .creator.login}'
```

Also open **Code → Environments** on the repo page.

**Expected (from docs):** one prod deployment per approved run, with the SHA and time. The Environments page shows the active deployment for each environment.

**Why it matters:** Day 7 computes deploy frequency and lead time from exactly this API.

---

## Step 8: A second release to see the flow again (15 min)

Add `migrations/V1.2.0__add_index_comment.sql` containing `COMMENT ON VIEW core.orders_summary IS 'exp08 v1.2';`. Push to main and approve prod again.

**Expected (from docs):** `CHANGE_HISTORY` in each database now includes `1.2.0`, and `RELEASE_LOG` has two rows with different SHAs.

---

## Step 9: Branching strategy on paper (20 min)

In `variants/`, write one short file per model. Each file should say which branch triggers which environment, where approvals sit, and how a hotfix reaches prod:
- `trunk-based/README.md`: this lab's model, with main plus environment gates.
- `gitflow/README.md`: `develop` → dev, `release/*` → uat, `main` → prod.
- `release-tags/README.md`: main deploys to dev and uat, and a `v*` tag deploys to prod.

**Record:** which model gets one artifact through all environments with the least effort. Under gitflow, does prod get the commit that UAT tested?

---

## Step 10: Write it up (15 min)

**What I tested** (README.md): one row per step 4–8.

Write `docs/adr/ADR-008-promotion.md`: trunk-based, build once, environment-scoped config, a prod approval gate, and main-only prod.

## Done when

- [ ] The same digest and SHA showed up in all three environments
- [ ] Prod waited for your approval
- [ ] Prod refused a branch deploy
- [ ] ADR-008 is written
