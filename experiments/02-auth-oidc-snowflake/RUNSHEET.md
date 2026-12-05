# Run sheet: exp 02, CI auth to Snowflake: key-pair vs OIDC

**Day 2 morning · about 2.5 hours · GitHub + Snowflake trial**

**What you're proving:** a pipeline can log in to Snowflake with nothing stored in GitHub. Snowflake trusts GitHub's short-lived OIDC token when its claims match a policy. You'll set up key-pair first (the common baseline), then OIDC, then show that the policy rejects the wrong environment.

**How to read the expected outcomes**
- **Expected (verified):** I ran this step, and the output is real.
- **Expected (from docs):** not run here (no Snowflake account). Snowflake's workload identity feature is new, so check its syntax against the docs if a step errors.

**Before you start**
- Day 0 is done (`shared/snowflake/RUNSHEET.md`).
- `source .env.snowflake` in your terminal.

**Files**

| File | What it is |
|---|---|
| `sql/01_ci_users.sql` | Two CI users: `GHA_DEPLOYER` (key-pair) and `GHA_OIDC` (workload identity) |
| `src/verify.py` | Checks a GitHub token the same way Snowflake does |
| `src/whoami_oidc.py` | Logs in to Snowflake with the token |
| `workflows/exp02-auth.yml` | Five jobs: key-pair login, token checks, OIDC login, and two negative tests |
| `.github/actions/setup-snowflake/` (repo root) | Shared action that sets up a key-pair connection in CI |

---

## Step 1: Create the CI key pair (5 min)

**Do**

```bash
cd ~/.snowflake/keys
openssl genrsa 2048 | openssl pkcs8 -topk8 -inform PEM -out gha_deployer.p8 -nocrypt
openssl rsa -in gha_deployer.p8 -pubout -out gha_deployer.pub
chmod 600 gha_deployer.p8
grep -v "PUBLIC KEY" gha_deployer.pub | tr -d '\n'; echo
```

**Expected:** one line starting with `MIIBIjAN…`. Copy it.

---

## Step 2: Create the key-pair CI user (5 min)

**Do:** open `sql/01_ci_users.sql`. Paste the public key into the `RSA_PUBLIC_KEY` line. Run **only part (a)** in Snowsight.

**Expected (from docs):** `User GHA_DEPLOYER successfully created.` and `Statement executed successfully.`

**Check:** `DESC USER gha_deployer;` shows `TYPE = SERVICE` and a populated `RSA_PUBLIC_KEY_FP`.

**Why it matters:** `TYPE = SERVICE` users can't log in with a password or use Snowsight. Even if this user's details leaked, there's no password to try.

---

## Step 3: Create GitHub environments and the secret (10 min)

**Do**

```bash
cd ~/Documents/GitProjects/_DE_Projects/exp-devops-cicd
gh api -X PUT "repos/{owner}/{repo}/environments/dev"  > /dev/null
gh api -X PUT "repos/{owner}/{repo}/environments/prod" > /dev/null
gh secret set SNOWFLAKE_PRIVATE_KEY --env dev < ~/.snowflake/keys/gha_deployer.p8
gh secret list --env dev
```

**Expected (from docs):** `gh secret list --env dev` shows `SNOWFLAKE_PRIVATE_KEY`. The `prod` environment gets **no** secret. It will use OIDC.

**Why it matters:**
- An environment secret is only given to jobs that declare `environment: dev`. A repo-level secret would be available to every job in every workflow.
- Pull requests from forks never receive either kind.

---

## Step 4: Turn on the workflow (5 min)

`workflow_dispatch` workflows can only be started once the file is on the default branch.

**Do**

```bash
cp experiments/02-auth-oidc-snowflake/workflows/exp02-auth.yml .github/workflows/
git add .github/workflows/exp02-auth.yml
git commit -m "exp02: enable auth workflow" && git push
```

---

## Step 5: Key-pair login from CI (10 min)

**Do:** run only the first job. The OIDC user doesn't exist yet, so `oidc-login` will fail this time. That's expected.

```bash
gh workflow run exp02-auth.yml
gh run watch "$(gh run list --workflow exp02-auth.yml --limit 1 --json databaseId -q '.[0].databaseId')"
```

**Expected (from docs):** in the **keypair** job, the step **Check the connection** prints:

```text
+-----------------------------+
| WHO          | ROLE         |
|--------------+--------------|
| GHA_DEPLOYER | DEPLOYER     |
+-----------------------------+
```

**If not:**
- `JWT token is invalid`: the public key in Step 2 doesn't match `gha_deployer.p8`.
- `account … not found`: check the `SNOWFLAKE_ACCOUNT` variable from Day 0.

**Record:** where the credential lives. There's a private key in GitHub, and it never expires. You'd have to rotate it by hand.

---

## Step 6: Read the OIDC token's claims (10 min)

**Do:** in the same run, open the **oidc-inspect** job log.

**Expected (from docs)**

```text
{'sub': 'repo:dlwyang/exp-devops-cicd:environment:prod', 'ref': 'refs/heads/main',
 'environment': 'prod', 'repository': 'dlwyang/exp-devops-cicd', 'run_id': '...'}
ACCEPTED: token matches the trust policy
```

Then open **oidc-inspect-wrong-env**. It runs in `dev`, so its token carries a different subject:

```text
REJECTED: sub='repo:dlwyang/exp-devops-cicd:environment:dev' does not match trust policy 'repo:dlwyang/exp-devops-cicd:environment:prod'
```

That job shows a failure, but the run stays green because of `continue-on-error`.

**Why it matters:** this is the whole trust model. GitHub signs a token that states *which repo, which environment and which ref* the job is running for. Snowflake (or AWS, or Azure) only has to check the signature and compare the `sub` claim with a policy. Nothing is stored, and the token expires within minutes.

**Record:** the full list of claims you see. Consider which ones you'd base a policy on (`environment`, `ref`, `job_workflow_ref`) and why `environment` is the strongest for prod: it can require a human approval (exp 08).

---

## Step 7: Create the OIDC user and log in with no secret (15 min)

**Do:** in `sql/01_ci_users.sql`, check that the `SUBJECT` matches your repo path exactly. Run **part (b)** in Snowsight. Then run the workflow again:

```bash
gh workflow run exp02-auth.yml
```

**Expected (from docs):** the **oidc-login** job prints

```text
('GHA_OIDC', 'DEPLOYER')
```

and **oidc-login-wrong-env** fails to authenticate, with an error saying the workload identity couldn't be matched to a user.

**If oidc-login fails:**
- The `SUBJECT` doesn't match character for character. Compare it with the `sub` printed in Step 6.
- Your connector is older than workload identity support. The workflow installs `>=3.17`.
- The feature isn't available on your trial. Record that, keep key-pair for prod, and move on.

**Check in Snowsight:**

```sql
SELECT user_name, first_authentication_factor, is_success, error_message
FROM SNOWFLAKE.ACCOUNT_USAGE.LOGIN_HISTORY
WHERE user_name IN ('GHA_DEPLOYER', 'GHA_OIDC')
ORDER BY event_timestamp DESC LIMIT 10;
```

`ACCOUNT_USAGE` can lag by up to two hours. If it's empty, check again later. You should see `RSA_KEYPAIR` for one user and a workload-identity factor for the other, including the failed attempt.

---

## Step 8 (optional): Rotate the key-pair with no downtime (15 min)

Snowflake allows two public keys per user so you can rotate without breaking CI:

1. Generate `gha_deployer_v2.p8` and `gha_deployer_v2.pub` (Step 1 commands).
2. `ALTER USER gha_deployer SET RSA_PUBLIC_KEY_2 = '<new pub>';`
3. `gh secret set SNOWFLAKE_PRIVATE_KEY --env dev < gha_deployer_v2.p8`, then re-run. Expect a green **keypair** job.
4. `ALTER USER gha_deployer UNSET RSA_PUBLIC_KEY;`. The old key is now dead.

**Record:** the four steps rotation needed. OIDC needs none of them. That's the operational argument for federation.

---

## Step 9: Write it up (20 min)

**What I tested** table in this experiment's README:

| # | Scenario | Expected | Result |
|---|---|---|---|
| 1 | Key-pair login from `dev` | `GHA_DEPLOYER / DEPLOYER` | |
| 2 | OIDC token claims from `prod` | `sub` ends in `environment:prod` | |
| 3 | Token from `dev` checked against the prod policy | Rejected | |
| 4 | OIDC login from `prod` | `GHA_OIDC / DEPLOYER` | |
| 5 | OIDC login from `dev` | Fails | |
| 6 | Key rotation (optional) | No failed runs | |

Then write `docs/adr/ADR-002-ci-auth.md`: OIDC with an environment-scoped subject for prod, and key-pair where OIDC isn't available, with rotation steps.

## Done when

- [ ] Both CI users exist, and you can explain the difference in one sentence
- [ ] You saw an OIDC token accepted for `prod` and rejected for `dev`
- [ ] ADR-002 is written
