# Run sheet: exp 14, one workload, five deploy tools

**Day 3 afternoon · about 2 hours, strictly time-boxed · Snowflake trial, Databricks Free Edition, AWS optional**

**What you're proving:** each platform's own deploy tool treats "deploy" differently, as infrastructure, a workload or a product. They also differ in where state lives and how rollback works. Terraform can describe all three platforms in one plan, but it can't ship your code.

**The workload:** a daily job that turns raw orders into daily revenue.

**Time box:** about 20 minutes per tool. If a tool fights you past that, write down where it stopped and move on. Getting stuck is itself a result worth recording.

**How to read the expected outcomes**
- **Expected (verified):** I ran this step on 5 Dec 2026 (Terraform 1.15.3 with Snowflake 2.24, Databricks 1.146 and AWS 6.75 providers), and the output is real.
- **Expected (from docs):** not run here.

**Before you start:** Day 0 and exp 02 are done, and `source .env.snowflake`.

---

## Tool 1: Terraform across all three platforms (15 min)

```bash
cd experiments/14-platform-deploy-frameworks/variants/terraform
terraform init
terraform test
```

**Expected (verified):** all three providers install, then:

```text
  run "one_plan_across_three_platforms"... pass
  run "prod_names_follow_env"... pass
Success! 2 passed, 0 failed.
```

**Look at `main.tf`:** the Databricks job points at a notebook path, but nothing in Terraform puts the notebook there.

**Record:**
- **Strength:** one language, one plan and one review flow across three vendors.
- **Gap:** code delivery, which the native tools below handle.

---

## Tool 2: Snowflake native, Git integration plus `EXECUTE IMMEDIATE FROM` (25 min)

### Step 2.1: Connect Snowflake to the repo

Run `variants/snowflake-native/setup_git.sql` in Snowsight. It runs as ACCOUNTADMIN for the integration, then switches to DEPLOYER.

**Expected (from docs):** `Integration GIT_API successfully created.` and `Git Repository EXP_REPO was successfully created.`

**Check**

```sql
LS @EXP_14_ADMIN.PUBLIC.EXP_REPO/branches/main/experiments/14-platform-deploy-frameworks/;
```

This lists the folder's files, read straight from GitHub.

### Step 2.2: Deploy dev from your laptop

```bash
snow sql -c exp -q "ALTER GIT REPOSITORY EXP_14_ADMIN.PUBLIC.EXP_REPO FETCH"
snow sql -c exp -q "EXECUTE IMMEDIATE FROM @EXP_14_ADMIN.PUBLIC.EXP_REPO/branches/main/experiments/14-platform-deploy-frameworks/variants/snowflake-native/deploy.sql USING (env => 'dev')"
snow sql -c exp -q "SHOW TASKS IN DATABASE EXP_14_DEV"
```

**Expected (from docs):** `EXP_14_DEV` exists with `RAW_ORDERS` and `DAILY_REVENUE`. `SHOW TASKS` lists `REFRESH_DAILY_REVENUE` in state `suspended`. New tasks start suspended, so nothing runs or costs money until you resume them.

Then run it again with `env => 'prod'`. **Expected:** a separate `EXP_14_PROD` from the same file.

### Step 2.3: Deploy from CI

```bash
cd ~/Documents/GitProjects/_DE_Projects/exp-devops-cicd
cp experiments/14-platform-deploy-frameworks/workflows/exp14-deploy.yml .github/workflows/
git add -A && git commit -m "exp14: deploy workflow" && git push
gh run watch "$(gh run list --workflow exp14-deploy.yml --limit 1 --json databaseId -q '.[0].databaseId')"
```

**Expected (from docs):** both jobs pass. In `snowflake-native`, the FETCH step reports what it fetched, then the deploy succeeds.

**Record:**
- **State:** none apart from the account itself. Nothing remembers what was deployed or tells you what changed.
- **Rollback:** run an older commit's file (`…/commits/<sha>/…`) or fix forward.
- **Preview:** none.

---

## Tool 3: Snowflake Native App (30 min)

### Step 3.1: Create an app from the CLI template

```bash
cd experiments/14-platform-deploy-frameworks/variants/snowflake-native-app
snow init exp14_app --template app_basic
cd exp14_app && ls -R
```

**Expected (from docs):** `snowflake.yml`, plus an `app/` folder with `manifest.yml`, `setup_script.sql` and `README.md`. The template files change with CLI versions, so use what it generates.

### Step 3.2: Install it in dev mode

```bash
snow app run -c exp
```

**Expected (from docs):** the CLI creates an application package and an application in your account, then prints a Snowsight URL for the app.

**If it fails with a privilege error:** the trial or `DEPLOYER` may not be allowed to create application packages. Run it with `--role ACCOUNTADMIN` once, or record that the trial blocks it and do the rest on paper.

### Step 3.3: Versions and patches

1. Cut a version:

   ```bash
   snow app version create v1 -c exp
   snow app version list -c exp
   ```

   **Expected (from docs):** `V1` with patch `0`.

2. Edit `app/setup_script.sql`, for example by adding a comment or a view, then run `snow app version create v1 -c exp` again. When asked whether to add a patch to the existing version, answer **yes**.

   **Expected (from docs):** `snow app version list` now shows `V1` patches `0` and `1`.

### Step 3.4: Release, then roll back

In Snowsight (use the package name from `snowflake.yml`):

```sql
ALTER APPLICATION PACKAGE <package_name> SET DEFAULT RELEASE DIRECTIVE VERSION = v1 PATCH = 1;
-- roll back:
ALTER APPLICATION PACKAGE <package_name> SET DEFAULT RELEASE DIRECTIVE VERSION = v1 PATCH = 0;
```

**Expected (from docs):** both succeed. Consumers installed from the default directive move to the patch it names.

**Record:**
- The setup script runs on **every** install and upgrade, so it must be safe to re-run. That's the same lesson as exp 03 Step 5.
- Rollback is a pointer move, and it's the only tool here with versioned releases built in.

**Clean up:** `snow app teardown -c exp`.

---

## Tool 4: Databricks Asset Bundle on Free Edition (30 min)

### Step 4.1: Account and CLI

Sign up for **Databricks Free Edition** at https://www.databricks.com/learn/free-edition. It's free with no trial period. Then:

```bash
brew tap databricks/tap && brew install databricks
databricks auth login --host https://<your-workspace>.cloud.databricks.com
```

**Expected (from docs):** a browser login, then `Profile DEFAULT was successfully saved`.

### Step 4.2: Create a bundle

```bash
cd ~/Documents/GitProjects/_DE_Projects/exp-devops-cicd/experiments/14-platform-deploy-frameworks/variants/databricks-asset-bundles
databricks bundle init default-python
```

Answer the prompts:
- **Project name:** `exp14_orders`
- **Notebook:** yes
- **Pipeline:** no
- **Python package:** no
- **Serverless:** yes. Free Edition is serverless only.

**Expected (from docs):** a folder `exp14_orders/` with `databricks.yml`, `resources/` and `src/`.

### Step 4.3: Validate and deploy to dev

```bash
cd exp14_orders
databricks bundle validate
databricks bundle deploy -t dev
databricks bundle run -t dev      # pick the job if asked
```

**Expected (from docs)**
- `validate` prints the bundle name, target `dev` and `Validation OK!`.
- In the workspace **Jobs** page, the job is named `[dev <your name>] exp14_orders_job`, and its schedule is **paused**. That's `mode: development` working: every developer gets their own copy, and none of the copies run on a schedule.
- `run` finishes with the run's URL and a success status.

### Step 4.4: Deploy to prod

```bash
databricks bundle deploy -t prod
```

**Expected (from docs):** a second job without the `[dev …]` prefix, with its schedule active. If Free Edition refuses the prod target's settings, record which setting was refused.

**Record:**
- **State:** stored in the workspace under the bundle's root path.
- **Per-developer isolation:** built in.
- **Rollback:** redeploy an older commit.
- **CI:** would use a service principal with GitHub OIDC (paper only here).

**Clean up:** `databricks bundle destroy -t dev` and `databricks bundle destroy -t prod`.

---

## Tool 5: AWS CDK (20 min, synth only unless you have an AWS account)

```bash
npm install -g aws-cdk
cd ~/Documents/GitProjects/_DE_Projects/exp-devops-cicd/experiments/14-platform-deploy-frameworks/variants/aws-cdk
python3 -m venv .venv && source .venv/bin/activate
pip install aws-cdk-lib constructs
cdk synth orders-dev --app "python3 app.py" > orders-dev.template.yaml
grep "Type: AWS::" orders-dev.template.yaml | sort | uniq -c
```

**Expected (from docs):** CloudFormation YAML with roughly these resource types:
- `AWS::S3::Bucket` and `AWS::S3::BucketPolicy`
- `AWS::IAM::Role` and `AWS::IAM::Policy`
- `AWS::Lambda::Function` and `AWS::Lambda::Permission`
- `AWS::Events::Rule`
- some custom resources for `auto_delete_objects`

`orders-dev.template.yaml` is a generated file, so don't commit it.

**Look at:** `app.py` is about 10 lines of Python with a loop. The template is hundreds of lines, including an IAM policy you never wrote (`grant_read_write`).

**Record:**
- **Imperative code in, declarative template out.** The loop is the imperative part; the template is the declarative part.
- **AWS holds the state.** CloudFormation stacks live in AWS, not in a file you manage.
- **Failed updates roll back automatically.** That's a CloudFormation feature, not a CDK one.

**Optional real deploy:** only with an AWS free-plan account and a billing alarm set. Run `cdk bootstrap`, `cdk deploy orders-dev`, then `cdk destroy orders-dev`. For an offline option, LocalStack may now require a free account token.

---

## Write it up (20 min)

1. Fill in the comparison table in `docs/comparisons/platform-deploy-tools.md`. The rows are listed under Day 3 of the course outline: definition, deploys, state, preview, environments, rollback, drift, lock-in and free to try. Use only what you observed; leave a cell blank rather than copying the outline.

2. **What I tested** in README.md: one row per tool, with how far you got and how long it took.

3. Write `docs/adr/ADR-005-deploy-tool-per-layer.md`. Use this structure:
   - Context
   - Decision: for example, Terraform for accounts, warehouses and IAM; DABs for Databricks workloads; migrations or Git integration for Snowflake objects
   - Consequences: two tools to learn, and a boundary to police

## Done when

- [ ] Terraform's mocked plan passed for all three providers
- [ ] Snowflake deploy ran from your laptop and from CI
- [ ] You tried the Native App lifecycle and the Databricks dev/prod deploy, or recorded where each stopped
- [ ] CDK synth output was inspected
- [ ] ADR-005 is written
