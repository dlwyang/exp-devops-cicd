# Run sheet: exp 04, Snowflake infrastructure as code

**Day 3 morning · about 2 hours · Snowflake trial + Terraform on your laptop**

**What you're proving:** a declarative tool keeps a platform in its declared state. It shows every change as a plan, detects drift, and lets you test guardrails with no account at all. You'll also find what it *can't* see.

**How to read the expected outcomes**
- **Expected (verified):** I ran this step on 5 Dec 2026 (Terraform 1.15.3, Snowflake provider 2.24), and the output is real.
- **Expected (from docs):** not run here. All steps against Snowflake fall in this group.

**Before you start:** Day 0 is done. `cd experiments/04-iac-terraform-snowflake/variants/terraform`.

---

## Step 1: Install Terraform (5 min)

```bash
brew tap hashicorp/tap && brew install hashicorp/tap/terraform
terraform -version
```

**Expected:** `Terraform v1.15.x` or later. OpenTofu (`brew install opentofu`, then use `tofu` instead of `terraform`) works the same for this lab.

---

## Step 2: Guardrail tests with no account (15 min)

Do this first. It needs no credentials and shows Terraform's test framework on its own.

```bash
terraform init
terraform test
```

**Expected (verified)**

```text
tests/guardrails.tftest.hcl... in progress
  run "experiment_warehouses_stay_cheap"... pass
  run "oversized_warehouse_is_rejected"... pass
tests/guardrails.tftest.hcl... tearing down
tests/guardrails.tftest.hcl... pass

Success! 2 passed, 0 failed.
```

**Then break it on purpose:** in `variables.tf`, delete the `validation { … }` block and run `terraform test` again.

**Expected (verified)**

```text
Error: Missing expected failure
The checkable object, var.warehouse_size, was expected to report an error but did not.
Failure! 1 passed, 1 failed.
```

Put the block back.

**Why it matters:** `mock_provider` lets CI test the *intent* of the config (sizes, naming, required settings) on every PR, in seconds, with no credentials. I found the missing `validation` block exactly this way while writing this lab.

---

## Step 3: Point Terraform at your account (5 min)

```bash
cp terraform.tfvars.example terraform.tfvars      # gitignored
# edit terraform.tfvars with ORG_NAME, ACCOUNT_NAME and your username from Day 0
git check-ignore terraform.tfvars && echo "ignored: good"
```

**Expected (verified):** `terraform.tfvars` and `ignored: good`.

---

## Step 4: Plan (10 min)

```bash
terraform plan -out tfplan
```

**Expected (from docs):** three resources to create, `snowflake_warehouse.transform`, `snowflake_account_role.transformer` and `snowflake_grant_privileges_to_account_role.transformer_wh_usage`, ending with:

```text
Plan: 3 to add, 0 to change, 0 to destroy.
Saved the plan to: tfplan
```

**If it fails:**
- **Auth errors:** check the org/account names (not the combined identifier) and the key path.
- **`Insufficient privileges`:** re-run the Day 0 bootstrap, which grants `INFRA_ADMIN` the account privileges.

**Why it matters:** the saved `tfplan` file is what gets reviewed and then applied, so what you approved is exactly what runs.

---

## Step 5: Apply, then plan again (10 min)

```bash
terraform apply tfplan
terraform plan
```

**Expected (from docs)**
- `Apply complete! Resources: 3 added, 0 changed, 0 destroyed.`
- The second plan says `No changes. Your infrastructure matches the configuration.`

**Check:** `snow sql -c exp -q "SHOW GRANTS TO ROLE TRANSFORMER"` lists `USAGE` on `TRANSFORM_WH`.

**Record:** the local `terraform.tfstate` file now maps each resource to a real Snowflake object. If you lose it, Terraform forgets it owns them.

---

## Step 6: Drift on a managed attribute (10 min)

In Snowsight (as `INFRA_ADMIN`):

```sql
ALTER WAREHOUSE TRANSFORM_WH SET WAREHOUSE_SIZE = 'SMALL';
```

```bash
terraform plan -detailed-exitcode; echo "exit code: $?"
```

**Expected (from docs):** the plan shows `~ warehouse_size = "SMALL" -> "XSMALL"`, then `Plan: 0 to add, 1 to change, 0 to destroy.`, then `exit code: 2`.

Run `terraform apply` to put it back.

**Why it matters:** exit code 2 means "drift found". A nightly `plan -detailed-exitcode` job that opens an issue on exit code 2 is the closest a warehouse gets to GitOps.

---

## Step 7: Drift Terraform can't see (10 min)

In Snowsight:

```sql
GRANT OPERATE ON WAREHOUSE TRANSFORM_WH TO ROLE TRANSFORMER;
```

```bash
terraform plan -detailed-exitcode; echo "exit code: $?"
```

**Expected (from docs, check carefully):** `No changes` and `exit code: 0`. The grant resource only tracks the privileges it declared (`USAGE`), so an extra privilege added by hand is invisible to it.

**Record:** whether the extra grant showed up. If it didn't, that's a hole in "Terraform detects drift": it only detects drift in what it manages. Clean up with `REVOKE OPERATE ON WAREHOUSE TRANSFORM_WH FROM ROLE TRANSFORMER;`.

---

## Step 8: Same objects, three ways (35 min)

Manage a warehouse and a table with an imperative script, Terraform and `CREATE OR ALTER`, then put each through the same changes.

```bash
cd ../three-ways
snow sql -c exp -q "CREATE DATABASE IF NOT EXISTS EXP_04"
snow sql -c exp -f a_imperative.sql
snow sql -c exp -f c_declarative.sql
```

For Terraform, you already have `TRANSFORM_WH` and `TRANSFORMER` from Steps 4–5.

Work through each row and fill in the table:

| Change | (a) Script `a_imperative.sql` | (b) Terraform | (c) `c_declarative.sql` |
|---|---|---|---|
| 1. Run again, nothing changed | *Expected: fails, "already exists"* | *Expected: No changes* | *Expected: succeeds, no change* |
| 2. Warehouse size to SMALL | Need a new `ALTER` statement | Edit `warehouse_size` (allowed by the validation) | Edit the statement, re-run |
| 3. Remove the object from code | Need an explicit `DROP` | *Expected: plan shows destroy* | *Expected: object stays; nothing drops it* |
| 4. Manual change in Snowsight | Invisible | *Expected: plan shows it (Step 6)* | Overwritten on next run, silently |
| 5. Drop `channel` from the table definition | Need `ALTER … DROP COLUMN` | n/a (tables aren't Terraform's job here) | **Re-run, then check whether `channel` and its data are gone** |

Row 5 is the important one. Insert a row first:

```bash
snow sql -c exp -q "INSERT INTO EXP_04.PUBLIC.ORDERS_COA VALUES (1, 10.00, 'web')"
```

Then remove `channel VARCHAR` (and the comma before it) from `c_declarative.sql`, re-run it, and `SELECT * FROM EXP_04.PUBLIC.ORDERS_COA`.

**Expected (from docs, verify yourself):** `CREATE OR ALTER TABLE` makes the table match the definition, which means dropping a column left out of it, along with its data.

**Record:** write the finished table into `docs/comparisons/imperative-vs-declarative.md`. Row 5 is why the course's rule of thumb sends data-bearing objects through reviewed, imperative changes.

---

## Step 9: Terraform checks in CI (15 min)

```bash
cd ~/Documents/GitProjects/_DE_Projects/exp-devops-cicd
cp experiments/04-iac-terraform-snowflake/workflows/exp04-terraform.yml .github/workflows/
git switch -c exp04/ci
```

Change `auto_suspend` to `120` in `main.tf`. Commit, push and open a PR.

**Expected (from docs):** the `checks` job fails at `terraform test` with `auto_suspend must be 60 seconds or less`. Revert the change and push. **Expected:** green.

**Why CI doesn't run `plan` or `apply` here:** your state file is on your laptop. A CI runner would start with empty state and plan to *create* everything again, which is wrong and dangerous. Real teams keep state in a shared, locked backend (an S3 bucket with locking, or HCP Terraform's free tier) and then run `plan` on PRs and `apply` on merge.

**Record:** the shared state backend is the piece missing from this setup, and what it would cost you.

---

## Step 10 (optional): Pulumi comparison (20 min)

```bash
brew install pulumi && pulumi login --local
```

Recreate `TRANSFORMER` with `pulumi_snowflake` in Python, then compare `pulumi preview` with `terraform plan`. **Record:** which one you'd rather review in a PR, and why.

---

## Step 11: Write it up (15 min)

**What I tested** (README.md): one row per step (2, 4–9). Then write `docs/adr/ADR-004-object-ownership.md` as a table of object type, owning tool, and imperative or declarative. For example:
- warehouses, roles and grants: Terraform, declarative
- tables: migrations, imperative
- models: dbt, declarative

**Leave the resources in place.** Later labs don't need them, but run `terraform destroy` at the end of the week.

## Done when

- [ ] Guardrail tests pass with no account, and fail when you break them
- [ ] You saw drift detected (Step 6) and drift missed (Step 7)
- [ ] The three-ways table is filled in, including what happened in row 5
- [ ] ADR-004 is written
