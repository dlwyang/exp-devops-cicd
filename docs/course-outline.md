# Seven-Day Data DevOps

A one-week course on the patterns behind CI/CD for data platforms, for an engineer who already ships pipelines. You learn the frameworks first and the syntax second. Snowflake runs for real on a 30-day free trial account. Everything else is free software or a free tier, and the few paid-only features are written up as designs instead of run.

**7 days · ~6 h per day · 15 experiments · $0 spend · GitHub Actions + Snowflake trial**

> Markdown copy of [course-outline.html](course-outline.html), for reading on GitHub mobile. The HTML version is the source; update both together.

**Lab tags:** `[real]` runs on the Snowflake trial or a public GitHub repo · `[local]` runs on your laptop · `[paper]` design only (paid or blocked on the trial)

## Contents

- [Week at a glance](#week-at-a-glance)
- [Ground rules](#ground-rules)
- [Seven ideas that run through every day](#seven-ideas-that-run-through-every-day)
- [Day 0: Snowflake trial setup](#day-0-snowflake-trial-setup)
- [Day 1: Fast feedback loops](#day-1-fast-feedback-loops)
- [Day 2: Identity and schema change](#day-2-identity-and-schema-change)
- [Day 3: Infra as code and platform deploy tools](#day-3-infra-as-code-and-platform-deploy-tools)
- [Day 4: PR environments, CI and quality gates](#day-4-pr-environments-ci-and-quality-gates)
- [Day 5: Promotion and atomic cutover](#day-5-promotion-and-atomic-cutover)
- [Day 6: Package, schedule, secure](#day-6-package-schedule-secure)
- [Day 7: Measure it, then wire it end to end](#day-7-measure-it-then-wire-it-end-to-end)
- [Library](#library)

## Week at a glance

- [ ] **Day 1**: Fast feedback loops (exp 00, 01)
- [ ] **Day 2**: Identity and schema change (exp 02, 03)
- [ ] **Day 3**: Infra as code and platform deploy tools (exp 04, 14)
- [ ] **Day 4**: PR environments, CI and quality gates (exp 06, 05, 07)
- [ ] **Day 5**: Promotion and atomic cutover (exp 08, 09)
- [ ] **Day 6**: Package, schedule, secure (exp 10, 11, 12)
- [ ] **Day 7**: Measure it, then wire it end to end (exp 13 + capstone)

## Ground rules

### Three lanes, chosen per lab

- **`[real]` Public GitHub repo + Snowflake trial.** Standard runners have unlimited free minutes on public repos, and they can reach Snowflake over the internet, so most labs run end to end here. Required reviewers on private repos need a paid plan, so keep the repo public. Put Snowflake credentials in *environment* secrets; fork PRs never receive them.
- **`[local]` Laptop tools.** Use `act`, gitlab-ci-local and Jenkins in Docker for the CI comparisons. Run Postgres in Docker only to compare migration tools that need a second database.
- **`[paper]` Design only.** For paid or trial-blocked features (dbt Cloud CI, Dagster+, possibly SPCS), write the real config and explain why it would work.

> **Treat trial expiry as a disaster-recovery drill.** The trial account ends after 30 days. If `shared/snowflake/bootstrap/` plus your Terraform and migrations can rebuild a fresh trial in one run, you have proven that your platform is fully defined in code. Run that rebuild on purpose at least once.

### Daily rhythm

- **1.5 h frameworks.** Read the models and sources for the day. Aim to explain the trade-off without notes.
- **3.5 h lab.** Fill in the experiment README: question, setup, the *What I tested* table and gotchas.
- **1 h write-up.** One ADR in `docs/adr/`, one matrix in `docs/comparisons/`. The write-up is the deliverable, not the code.

## Seven ideas that run through every day

Tools change every couple of years, but these ideas don't. When you compare tools on any day, ask which of these ideas each tool builds in and which it leaves to you.

1. **Code, state, data.** You deploy three different things. Code can be redeployed freely. Schema and grants are state, which you migrate. Data can't be redeployed at all. DevOps for data is mostly about managing the last two.
2. **The feedback ladder.** Checks run at four points: pre-commit (seconds), PR CI (minutes), deploy gate, runtime monitor. Every check belongs on the lowest step that can catch the problem.
3. **Build once, promote the artifact.** Dev, UAT and prod should receive the same pinned bundle, such as a compiled manifest, a migration set or an image digest. Rebuilding for each environment leads to drift.
4. **Imperative vs declarative.** Imperative tools run the steps you write. Declarative tools compare what you declared with what exists and apply the difference. The choice comes up at every layer: pipelines, infra, schema, transforms, orchestration, deploys. Each day has a short note on where it appears.
5. **The isolation spectrum.** From least to most isolated: shared dev, schema per developer, clone per PR, virtual or branched data. More isolation means more trust in CI, at the cost of more lifecycle work.
6. **Identity over secrets.** Replace a stored credential with a trust policy on claims: issuer, audience and subject. The best secret is one that never existed.
7. **Roll forward, cut over atomically.** Rolling data back is a myth. Build beside prod, check the result, then swap a pointer. Time Travel is a safety net, not a release mechanism.

---

## Day 0: Snowflake trial setup

Run sheet: [Day 0 setup](../shared/snowflake/RUNSHEET.md)

*30 minutes.* Before Day 1, create the trial (Enterprise edition, any cloud) and run the bootstrap below as ACCOUNTADMIN. Everything after that uses the roles it creates, never ACCOUNTADMIN.

`shared/snowflake/bootstrap/00_account.sql` `[real]`

```sql
-- Cost guardrail: hard stop well inside the trial credits
CREATE RESOURCE MONITOR exp_monitor WITH CREDIT_QUOTA = 50
  TRIGGERS ON 80 PERCENT DO NOTIFY
           ON 100 PERCENT DO SUSPEND_IMMEDIATE;

CREATE WAREHOUSE exp_wh WAREHOUSE_SIZE = XSMALL
  AUTO_SUSPEND = 60 AUTO_RESUME = TRUE INITIALLY_SUSPENDED = TRUE
  RESOURCE_MONITOR = exp_monitor;

-- One role per pipeline concern, not one god role
CREATE ROLE deployer;      -- CI: migrations, dbt, swaps
CREATE ROLE infra_admin;   -- Terraform: roles, warehouses, dbs
GRANT ROLE deployer, infra_admin TO ROLE SYSADMIN;
GRANT USAGE ON WAREHOUSE exp_wh TO ROLE deployer;
GRANT CREATE DATABASE ON ACCOUNT TO ROLE deployer;  -- PR clones

CREATE DATABASE analytics_prod;
GRANT OWNERSHIP ON DATABASE analytics_prod TO ROLE deployer;
```

### Secrets layout in GitHub

- **Repo variables** (not secret): `SNOWFLAKE_ACCOUNT`, `SNOWFLAKE_WAREHOUSE`.
- **Environment secrets** on `dev`, `uat`, `prod`: until Day 2 replaces them with OIDC, the key-pair private key for `gha_deployer`.
- **Locally**: `~/.snowflake/connections.toml` (gitignored), used by Snowflake CLI and the Python connector.

> **Keep credit use low.** The 30-day trial includes a few hundred dollars of credits. A week of XSMALL labs with 60-second auto-suspend uses a small fraction of that, so the resource monitor is a guardrail you hope never fires.

### What's real this week

| Capability | This week | Notes |
|---|---|---|
| SQL, RBAC, warehouses | `[real]` Snowflake trial | Use the deployer and infra_admin roles, never ACCOUNTADMIN, in CI |
| Zero-copy clone, SWAP, Time Travel | `[real]` | Enterprise edition trial gives up to 90-day Time Travel |
| Workload identity (OIDC) | `[real]` GitHub token to Snowflake service user | Falls back to key-pair if the feature isn't enabled on your trial |
| Tasks, Alerts | `[real]` | Deploy them through migrations like any other object |
| Fast local loop | `[local]` DuckDB, [fakesnow](https://github.com/tekumara/fakesnow) | Unit tests that need no warehouse or credits |
| Flyway, Liquibase, Atlas comparison | `[local]` Postgres in Docker | Try Snowflake too if the free edition supports it. Note that **Snowflake DDL auto-commits** while Postgres rolls back. |
| Databricks Asset Bundles | `[real]` Databricks Free Edition | Serverless only and has usage limits; check what bundles can deploy there |
| AWS (CDK, CloudFormation) | `[local]` `cdk synth` + LocalStack; `[real]` only with an AWS free-plan account | Set a billing alarm before deploying anything real |
| SPCS | `[paper]` | Usually unavailable on trial accounts; try it, then write the spec |
| dbt Cloud CI, Dagster+ branch deploys | `[paper]` | Compare against dbt Core and Dagster OSS |

---

## Day 1: Fast feedback loops

*Experiments 00, 01 · 1.5 h frameworks / 3.5 h lab / 1 h write-up*

Every CI platform is built from the same seven primitives: **trigger, runner, job graph, cache, artifact, secret, environment**. Learn them once and the four platforms become a syntax lookup. Today you build one pipeline and port it three times, so you can see the differences that are real.

> **Imperative vs declarative:** Pipeline YAML declares the job graph: triggers, needs, matrix. The `run:` steps inside it are imperative scripts. Jenkins offers both styles (Scripted Groovy vs Declarative pipeline). Keep the logic in scripts that the YAML calls, so it runs locally with one command and moves between platforms with little change.

### Frameworks

- **Feedback ladder in practice.** Lint and secret scans in pre-commit. Unit tests and compile in PR CI. Anything that needs a warehouse happens later.
- **Path-scoped CI in a monorepo.** Use `paths:` filters, `concurrency` to cancel superseded runs, and caching keyed on lock files.
- **How each platform shares pipeline code.** GHA uses reusable workflows and composite actions. GitLab uses `include` and CI components. Jenkins uses shared libraries. Azure uses templates. This is the most important difference between platforms at scale.
- **Hosted vs self-hosted runners.** Consider cost, network reach to private data, and isolation.

### Lab

Step-by-step run sheets with expected outcomes: [exp 00](../experiments/00-shift-left-precommit-sqlfluff/RUNSHEET.md) · [exp 01](../experiments/01-ci-pipeline-github-actions/RUNSHEET.md)

1. `[local]` pre-commit with sqlfluff (Snowflake dialect works offline, so this is a real check), ruff and gitleaks. Commit a bad SQL file and watch it get blocked.
2. `[real]` Workflow `exp01-ci.yml`: lint, then a pytest matrix with a pip cache. Record cold vs warm run times.
3. `[local]` Run the same workflow with `act`. Note what act can't do: OIDC, environment approvals, some contexts.
4. `[local]` Port it to `.gitlab-ci.yml` and run it with [gitlab-ci-local](https://github.com/firecow/gitlab-ci-local). Port it to a `Jenkinsfile` on `jenkins/jenkins:lts` in Docker.
5. `[paper]` Translate it to `azure-pipelines.yml`. Microsoft-hosted minutes need a request process, so don't run it.

### Snippets

`.github/workflows/exp01-ci.yml`

```yaml
name: exp01-ci
on:
  pull_request:
    paths: ["experiments/01-*/**", ".github/workflows/exp01-*.yml"]
concurrency:                     # kill superseded runs on the same PR
  group: ${{ github.workflow }}-${{ github.ref }}
  cancel-in-progress: true
permissions:
  contents: read                 # least privilege by default
jobs:
  lint:
    runs-on: ubuntu-latest
    steps:
      - uses: actions/checkout@v7
      - uses: actions/setup-python@v7
        with:
          python-version: "3.12"
          cache: pip
      - run: pip install sqlfluff ruff
      - run: sqlfluff lint experiments/01-*/sql --dialect snowflake
  test:
    needs: lint                  # the job graph
    runs-on: ubuntu-latest
    strategy:
      matrix:
        python: ["3.11", "3.12"]
    steps:
      - uses: actions/checkout@v7
      - uses: actions/setup-python@v7
        with:
          python-version: ${{ matrix.python }}
          cache: pip
      - run: pip install -r requirements.txt && pytest
```

`.gitlab-ci.yml`: the same primitives

```yaml
stages: [lint, test]            # job graph = stages (or needs:)

workflow:
  auto_cancel:
    on_new_commit: interruptible

lint:
  stage: lint
  image: python:3.12             # runner = container image
  interruptible: true
  rules:
    - changes: ["experiments/01-*/**"]   # = paths:
  cache:
    key:
      files: [requirements.txt]
    paths: [.cache/pip]
  variables:
    PIP_CACHE_DIR: .cache/pip
  script:
    - pip install sqlfluff ruff
    - sqlfluff lint experiments/01-*/sql --dialect snowflake

test:
  stage: test
  image: python:${PY}
  parallel:
    matrix:
      - PY: ["3.11", "3.12"]
  script:
    - pip install -r requirements.txt && pytest
```

`.pre-commit-config.yaml` (run `pre-commit autoupdate` to pin the latest versions)

```yaml
repos:
  - repo: https://github.com/sqlfluff/sqlfluff
    rev: 4.6.0
    hooks:
      - id: sqlfluff-lint
        args: [--dialect, snowflake]
  - repo: https://github.com/astral-sh/ruff-pre-commit
    rev: v0.17.6
    hooks:
      - id: ruff-check
  - repo: https://github.com/gitleaks/gitleaks
    rev: v8.30.1
    hooks:
      - id: gitleaks
```

### CI platform trade-offs (fill `docs/comparisons/ci-platforms.md`)

| | GitHub Actions | GitLab CI | Jenkins | Azure Pipelines |
|---|---|---|---|---|
| Hosting | SaaS, hosted or self-hosted runners | SaaS or fully self-managed | Self-managed only | SaaS, MS or self-hosted agents |
| Reuse | Reusable workflows, composite actions, Marketplace | `include`, CI/CD components | Groovy shared libraries | YAML templates, extends |
| Cloud identity | Native OIDC | Native OIDC (`id_tokens`) | Plugins | Workload identity service connections |
| Where it wins | Code already on GitHub, ecosystem | Single platform, air-gapped installs | Legacy, unusual on-prem needs | Microsoft / Azure shops |
| Pain | Third-party action supply chain | Rules syntax sprawl | Plugin upkeep, you run it | Classic vs YAML split |

**Deliverable:** ADR-001 "CI platform for a Snowflake data team". Defend GHA, and name the condition that would make you pick GitLab instead.

### Read

- [Continuous Integration](https://martinfowler.com/articles/continuousIntegration.html): Fowler, the original framing
- [Reusing workflows](https://docs.github.com/en/actions/using-workflows/reusing-workflows): GitHub docs
- [nektos/act](https://github.com/nektos/act): run GHA locally
- [GitLab CI/CD](https://docs.gitlab.com/ci/): skim pipelines and components
- [Jenkins Pipeline](https://www.jenkins.io/doc/book/pipeline/): declarative syntax
- [Azure Pipelines YAML schema](https://learn.microsoft.com/en-us/azure/devops/pipelines/yaml-schema/)
- [SQLFluff](https://docs.sqlfluff.com) · [pre-commit](https://pre-commit.com)

---

## Day 2: Identity and schema change

*Experiments 02, 03 · 1.5 h frameworks / 3.5 h lab / 1 h write-up*

These two topics decide whether a data CI system is safe to automate at all: how the pipeline proves who it is, and how it changes things that keep state. In the morning, learn the move from long-lived passwords to federated identity. In the afternoon, compare imperative and declarative schema change.

> **Imperative vs declarative:** Day 2 covers schema change. Flyway, Liquibase and schemachange are imperative: they replay a history of steps. Atlas and Snowflake DCM are declarative: they compare the target state with the database and apply the difference. The rename exercise shows each approach's weak spot.

### Frameworks

- **The secret-zero ladder.** Password secret, then key-pair (rotatable, still stored), then OIDC (nothing stored). Trust becomes a policy over `iss`, `aud` and `sub`.
- **Subject claim design.** `repo:o/r:environment:prod` ties prod access to a gated environment. `repo:o/r:ref:refs/heads/main` ties it to a branch. Pick environment-based subjects for prod.
- **Migration taxonomy.** Versioned (runs once, in order), repeatable (re-runs on checksum change), always. Every tool keeps a history table, and that table is your state file.
- **Expand/contract.** Split each breaking change into backwards-compatible steps, so deploys and consumers are decoupled.
- **Rollback is roll-forward.** Undo scripts rarely survive contact with real data.

### Lab

Step-by-step run sheets with expected outcomes: [exp 02](../experiments/02-auth-oidc-snowflake/RUNSHEET.md) · [exp 03](../experiments/03-schema-migration-schemachange/RUNSHEET.md)

1. `[real]` Start with key-pair: create `gha_deployer` with an RSA public key and store the private key as a `prod` environment secret. Connect from a workflow.
2. `[real]` Replace it with OIDC. First verify the GitHub token yourself (snippet below) so you know exactly what Snowflake checks. Then create the `WORKLOAD_IDENTITY` user and connect with no stored secret. Run from a different environment and watch the login fail.
3. `[real]` Run **schemachange** against Snowflake: three changes (create, add column, rename via expand/contract), applied from CI.
4. `[real]` Put a failing statement halfway through a multi-statement migration. Snowflake DDL auto-commits, so inspect the partial state left behind. Then make the script idempotent (`IF NOT EXISTS`, `CREATE OR ALTER`) so a re-run recovers.
5. `[local]` Run the same three changes through **Flyway CE**, **Liquibase** and **Atlas** (declarative) on Docker Postgres, and compare the experience.

### Snippets

OIDC: get a token without ever printing it

```yaml
permissions:
  id-token: write                # lets the job request a JWT
  contents: read
jobs:
  whoami:
    runs-on: ubuntu-latest
    environment: prod            # becomes part of the sub claim
    steps:
      - uses: actions/checkout@v7
      - run: |
          curl -sS -H "Authorization: bearer $ACTIONS_ID_TOKEN_REQUEST_TOKEN" \
            "$ACTIONS_ID_TOKEN_REQUEST_URL&audience=snowflakecomputing.com" \
            | jq -r .value > token.jwt
          pip install "pyjwt[crypto]"
          python experiments/02-auth-oidc-snowflake/src/verify.py token.jwt
```

`src/verify.py`: what Snowflake does for you

```python
import sys, jwt
from jwt import PyJWKClient

ISSUER = "https://token.actions.githubusercontent.com"
token = open(sys.argv[1]).read().strip()

key = PyJWKClient(f"{ISSUER}/.well-known/jwks") \
        .get_signing_key_from_jwt(token).key
claims = jwt.decode(token, key, algorithms=["RS256"],
                    audience="snowflakecomputing.com", issuer=ISSUER)

# The trust policy. In Snowflake this lives on the user object.
expected = "repo:<you>/exp-devops-cicd:environment:prod"
assert claims["sub"] == expected, f"rejected sub={claims['sub']}"
print({k: claims[k] for k in ("sub", "ref", "environment", "run_id")})
```

Snowflake side (check current docs for syntax) `[real]`

```sql
CREATE USER gha_deployer
  TYPE = SERVICE
  DEFAULT_ROLE = deployer
  WORKLOAD_IDENTITY = (
    TYPE    = OIDC
    ISSUER  = 'https://token.actions.githubusercontent.com'
    SUBJECT = 'repo:<you>/exp-devops-cicd:environment:prod'
  );
-- compare: key-pair = RSA_PUBLIC_KEY='MIIB...' + a stored private key
```

Imperative migrations: layout and expand/contract

```sql
migrations/
  V1.0.0__create_orders.sql      -- versioned: once, in order
  V1.1.0__expand_customer_key.sql
  V1.2.0__contract_cust_id.sql
  R__vw_orders_enriched.sql      -- repeatable: on checksum change
  A__grants.sql                  -- always (schemachange only)

-- V1.1.0 expand: add the new column, backfill, keep the old one
ALTER TABLE orders ADD COLUMN customer_key VARCHAR;
UPDATE orders SET customer_key = cust_id;
-- ...consumers move to customer_key over N releases...

-- V1.2.0 contract: drop the old column only once nobody reads it
ALTER TABLE orders DROP COLUMN cust_id;
```

Declarative: desired state, the tool computes the diff (Atlas on Postgres)

```bash
# schema.sql is the desired end state, not a change log
atlas schema apply \
  --url "postgres://postgres:postgres@localhost:5432/analytics_prod?sslmode=disable" \
  --to file://schema.sql \
  --dev-url "docker://postgres/16/dev"

# Exercise: rename a column in schema.sql and read the plan.
# A diff engine sees DROP + ADD, not RENAME. That is exactly
# the data-loss risk you must review in declarative tools.
```

### Migration tool trade-offs

| | schemachange | Flyway CE | Liquibase | Declarative (Atlas, Snowflake DCM) |
|---|---|---|---|---|
| Model | Imperative, V/R/A scripts + Jinja | Imperative, V/R scripts | Imperative changesets (SQL/YAML/XML) | Desired state + computed diff |
| Scope | Snowflake only, Python | Many databases, JVM/CLI | Many databases, JVM/CLI | Atlas: many; DCM: Snowflake |
| Strength | Simple, Snowflake-native, Snowflake Labs project | Mature conventions, wide adoption | Preconditions, contexts, rollback blocks | Reviewable end state, drift visible |
| Risk | Dry run lists scripts, not the resulting state; history table is the only state | Many useful features are paid editions | Verbose; license terms have shifted | Renames and data moves need hints |

**Deliverable:** ADR-002 "CI auth to Snowflake" (OIDC with environment-scoped subject, key-pair fallback). ADR-003 "Schema change approach": state when you'd pick declarative.

### Read

- [About OIDC in GitHub Actions](https://docs.github.com/en/actions/deployment/security-hardening-your-deployments/about-security-hardening-with-openid-connect): claims reference
- [Snowflake workload identity federation](https://docs.snowflake.com/en/user-guide/workload-identity-federation)
- [Snowflake key-pair auth](https://docs.snowflake.com/en/user-guide/key-pair-auth)
- [Evolutionary Database Design](https://martinfowler.com/articles/evodb.html): Sadalage & Fowler
- [Parallel Change](https://martinfowler.com/bliki/ParallelChange.html): expand/contract
- [schemachange](https://github.com/Snowflake-Labs/schemachange) · [Flyway](https://documentation.red-gate.com/fd) · [Liquibase](https://docs.liquibase.com) · [Atlas](https://atlasgo.io)

---

## Day 3: Infra as code and platform deploy tools

*Experiments 04, 14 · 1.5 h frameworks / 4 h lab (2 h IaC, 2 h exp 14) / 45 min write-up*

The main question today is who owns which objects, and which tool deploys them. On a mature Snowflake platform, IaC owns the account (warehouses, roles, grants, databases), migrations own the tables, and dbt owns the models. In the afternoon you deploy one small workload with five tools: Terraform, Snowflake's own tooling, a Snowflake Native App, a Databricks Asset Bundle and AWS CDK. Then compare how each handles state, environments and rollback.

> **Imperative vs declarative:** This is the main day for the topic. See *Imperative vs declarative across the stack* below. Run one set of changes through an imperative script, Terraform and `CREATE OR ALTER`, and note which approach breaks on which change.

### Frameworks

- **Imperative vs declarative, everywhere.** Declarative tools keep working toward a target state, while imperative scripts just run their steps. Pulumi is a hybrid: imperative code that *produces* a declarative desired state. Terraform still offers imperative escape hatches (`local-exec`, raw-SQL resources), and each use is a spot where drift detection goes blind.
- **The three-tool boundary.** IaC owns account objects, migrations own tables, dbt owns models. Write down which tool owns each object type.
- **Plan as the PR artifact.** Reviewers approve the plan, not the HCL. Apply only the plan file that was reviewed.
- **Platform layer vs workload layer.** Terraform is strongest at the platform layer: accounts, workspaces, IAM, networking, warehouses, grants. Native tools (Databricks Asset Bundles, Snowflake CLI and Git integration, Native Apps, AWS CDK) are strongest at the workload layer, where code and the jobs that run it are versioned and deployed as one unit. Most mature teams use both and split them along this line.
- **What gets deployed.** Infrastructure (Terraform), a workload (DABs, Snowflake CLI, CDK) or a product installed in other accounts (Native Apps). A product needs upgrade safety and versioning more than it needs environments.
- **Where state lives shapes how things fail.** A state file you host can be lost or locked. Server-side stacks (CloudFormation) roll back on their own but can get stuck. Bundle state stored in the workspace ties a deploy to that workspace. When the account itself is the state (Snowflake scripts), you get no drift view.
- **Per-developer isolation: built in or bolted on.** DAB `mode: development` and CDK stages give each developer a copy without extra work. With Snowflake scripts and Terraform you build it yourself with naming conventions.
- **State and blast radius.** Split state by lifecycle (account, then per-domain). Lock the state. Run drift detection on a schedule with `plan -detailed-exitcode`.

### Lab

Step-by-step run sheets with expected outcomes: [exp 04](../experiments/04-iac-terraform-snowflake/RUNSHEET.md) · [exp 14](../experiments/14-platform-deploy-frameworks/RUNSHEET.md)

1. `[real]` Terraform or OpenTofu with the Snowflake provider, running as `infra_admin`: roles, warehouse, grants. Plan on PR and post it as a comment; apply on merge. Keep state in a local file for the week and note why a team needs a remote, locked backend.
2. `[real]` Drift drill: run a `GRANT` by hand in Snowsight, then catch it with a scheduled `plan -detailed-exitcode` (exit code 2).
3. `[local]` Guardrail tests with `mock_provider` in `terraform test`. They run in seconds and need no credentials, so they can gate every PR.
4. `[real]` **Same objects, three ways.** Manage a warehouse, a role and a table with (a) a plain SQL script, (b) Terraform and (c) `CREATE OR ALTER`. Put each through the same changes: re-run with nothing changed, resize the warehouse, rename the role, delete the object from code, a manual change in Snowsight, and drop a column from the table definition. Record which approach is idempotent, shows a preview, detects drift and handles deletes, and which one loses data. Write it up in `docs/comparisons/imperative-vs-declarative.md`.
5. `[local]` *Optional:* Pulumi with a local backend (`pulumi login --local`), the same roles in Python. Compare the review experience.
6. `[real]` **Exp 14: one workload, five deploy tools.** The workload is a daily job that reads a CSV, transforms it and writes a table. Deploy it to a dev and a prod target from GitHub Actions with each tool below, then fill in the comparison table.
   - `[real]` **Snowflake native:** a Git repository object pointed at this public repo, then `EXECUTE IMMEDIATE FROM` with an `env` variable, creating a procedure and a task.
   - `[real]` **Snowflake Native App:** package the same logic as an app. Iterate with `snow app run`, cut version `v1`, ship a patch, then roll back by pointing the release directive at the old patch. Check that the trial allows the app framework.
   - `[real]` **Databricks Asset Bundle** on Databricks Free Edition: `databricks bundle init`, then deploy a `dev` target (development mode) and a `prod` target. Check Free Edition limits first.
   - `[local]` **AWS CDK:** S3 + Lambda + a daily EventBridge rule. Run `cdk synth` offline and read the CloudFormation it produces. Deploy for real only if you have an AWS free-plan account, using GitHub OIDC to assume a role. LocalStack is the offline option.
   - `[local]` **Terraform for all three:** the same resources with the Snowflake, Databricks and AWS providers in one root module, tested with `mock_provider`. Note what Terraform does well (one plan across clouds) and badly (shipping code).

### Snippets

`main.tf` + `tests/guardrails.tftest.hcl` (no account needed)

```hcl
terraform {
  required_providers {
    snowflake = { source = "snowflakedb/snowflake" }
  }
}

resource "snowflake_warehouse" "transform" {
  name           = "TRANSFORM_WH"
  warehouse_size = "XSMALL"
  auto_suspend   = 60
}

# tests/guardrails.tftest.hcl  (Terraform 1.7+ / OpenTofu)
mock_provider "snowflake" {}

run "experiment_warehouses_stay_cheap" {
  command = plan
  assert {
    condition     = snowflake_warehouse.transform.warehouse_size == "XSMALL"
    error_message = "Experiment warehouses must be XSMALL"
  }
  assert {
    condition     = snowflake_warehouse.transform.auto_suspend <= 60
    error_message = "auto_suspend must be 60s or less"
  }
}
```

The same warehouse, imperative vs declarative `[real]`

```sql
-- (a) IMPERATIVE: a sequence of commands. You own ordering,
--     re-run safety, and every future change is a new script.
CREATE WAREHOUSE transform_wh WAREHOUSE_SIZE = XSMALL;   -- fails on re-run
ALTER WAREHOUSE transform_wh SET WAREHOUSE_SIZE = SMALL; -- v2 script

-- (b) DECLARATIVE (Terraform): edit the value, plan shows
--     "~ warehouse_size: XSMALL -> SMALL", apply converges.
--     Watch plans for "-/+" = destroy and recreate.

-- (c) DECLARATIVE IN SQL: the statement is the end state.
--     Re-runnable; Snowflake works out the ALTERs itself.
CREATE OR ALTER WAREHOUSE transform_wh
  WAREHOUSE_SIZE = SMALL
  AUTO_SUSPEND   = 60;

-- Trap to test: CREATE OR ALTER TABLE with a column left out of
-- the definition. Check what happens to that column's data.
```

RBAC as code and the drift drill `[real]`

```hcl
# auth comes from env / connections.toml, never from .tf files
provider "snowflake" {
  role = "INFRA_ADMIN"
}

resource "snowflake_account_role" "transformer" {
  name = "TRANSFORMER"
}

resource "snowflake_grant_privileges_to_account_role" "wh_usage" {
  account_role_name = snowflake_account_role.transformer.name
  privileges        = ["USAGE"]
  on_account_object {
    object_type = "WAREHOUSE"
    object_name = "EXP_WH"
  }
}

# drift drill:
# Snowsight: GRANT OPERATE ON WAREHOUSE EXP_WH TO ROLE TRANSFORMER;
# terraform plan -detailed-exitcode   -> exit 2 = drift, open an issue
# Check: does the provider see grants it doesn't manage? (often not)
```

Snowflake native: Git repo + EXECUTE IMMEDIATE FROM `[real]`

```sql
-- one-time (public repo, so no git secret)
CREATE API INTEGRATION git_api
  API_PROVIDER = git_https_api
  API_ALLOWED_PREFIXES = ('https://github.com/<you>')
  ENABLED = TRUE;
CREATE GIT REPOSITORY exp_repo
  API_INTEGRATION = git_api
  ORIGIN = 'https://github.com/<you>/exp-devops-cicd.git';

-- every deploy, from CI: fetch then run the templated script
ALTER GIT REPOSITORY exp_repo FETCH;
EXECUTE IMMEDIATE FROM
  @exp_repo/branches/main/experiments/14-platform-deploy-frameworks/variants/snowflake-native/deploy.sql
  USING (env => 'prod');     -- Jinja: {{ env }} inside deploy.sql
```

Snowflake Native App: versions, patches, release directive `[real]` (check the trial supports it)

```sql
# manifest.yml
manifest_version: 1
artifacts:
  setup_script: setup.sql
  readme: README.md

-- setup.sql runs on EVERY install and upgrade: must be idempotent
CREATE APPLICATION ROLE IF NOT EXISTS app_user;
CREATE OR ALTER VERSIONED SCHEMA core;
CREATE OR REPLACE PROCEDURE core.refresh() ...;
GRANT USAGE ON SCHEMA core TO APPLICATION ROLE app_user;

# lifecycle
snow app run                        # dev mode: upload files, install/upgrade
snow app version create v1          # freeze v1 (patch 0); later patches add to it
-- release = point consumers at a version/patch; rollback = point back
ALTER APPLICATION PACKAGE exp_pkg
  SET DEFAULT RELEASE DIRECTIVE VERSION = v1 PATCH = 0;
```

`databricks.yml`: Databricks Asset Bundle (Free Edition)

```yaml
bundle:
  name: exp14_orders

include:
  - resources/*.yml

targets:
  dev:
    mode: development   # prefixes names per user, pauses schedules
    default: true
    workspace:
      host: https://<workspace>.cloud.databricks.com
  prod:
    mode: production
    workspace:
      host: https://<workspace>.cloud.databricks.com
      root_path: /Workspace/Shared/.bundle/${bundle.name}/${bundle.target}

# resources/job.yml
resources:
  jobs:
    orders_daily:
      name: orders_daily
      schedule:
        quartz_cron_expression: "0 0 6 * * ?"
        timezone_id: UTC
      tasks:
        - task_key: transform
          notebook_task:
            notebook_path: ../src/transform.ipynb

# databricks bundle validate -t dev
# databricks bundle deploy   -t dev
# databricks bundle run orders_daily -t dev
# databricks bundle destroy  -t dev
```

AWS CDK (Python): imperative code, declarative output (`cdk synth` offline)

```python
from aws_cdk import App, Stack, Duration
from aws_cdk import aws_lambda as lambda_, aws_s3 as s3
from aws_cdk import aws_events as events, aws_events_targets as targets

class OrdersStack(Stack):
    def __init__(self, scope, id, *, env_name: str, **kw):
        super().__init__(scope, id, **kw)
        bucket = s3.Bucket(self, "Raw")
        fn = lambda_.Function(self, "Transform",
            runtime=lambda_.Runtime.PYTHON_3_12,
            handler="transform.handler",
            code=lambda_.Code.from_asset("src"),   # code ships with infra
            environment={"BUCKET": bucket.bucket_name, "ENV": env_name},
            timeout=Duration.minutes(5))
        bucket.grant_read_write(fn)                # IAM generated for you
        events.Rule(self, "Daily",
            schedule=events.Schedule.cron(hour="6", minute="0"),
            targets=[targets.LambdaFunction(fn)])

app = App()
for env_name in ("dev", "prod"):                   # a loop: the imperative part
    OrdersStack(app, f"orders-{env_name}", env_name=env_name)
app.synth()

# cdk synth  -> cdk.out/*.template.json (the declarative part)
# cdk diff orders-prod ; cdk deploy orders-dev
# CI auth: aws-actions/configure-aws-credentials with role-to-assume (OIDC)
```

### Imperative vs declarative across the stack (fill `docs/comparisons/imperative-vs-declarative.md`)

| Layer | Imperative | Declarative | Note for data teams |
|---|---|---|---|
| Pipeline definition | Jenkins Scripted (Groovy), shell in `run:` | Jenkins Declarative, GHA / GitLab YAML | Declare the graph; keep step logic in scripts you can run locally |
| Infrastructure | SQL/CLI scripts (`snow sql`) | Terraform, OpenTofu, DCM, `CREATE OR ALTER`; Pulumi is a hybrid | Warehouses, roles, grants, integrations |
| Schema | schemachange, Flyway, Liquibase | Atlas, DCM, `CREATE OR ALTER TABLE` | Tables hold data, so renames and backfills need explicit steps |
| Transformations | Stored procs, hand-written DDL + `MERGE` | dbt, SQLMesh models | You write the `SELECT`, the tool writes the DDL |
| Orchestration | Airflow task graphs in Python | Dagster assets, task graphs via `CREATE OR ALTER TASK` | Task-centric vs data-asset-centric |
| Runtime deploy | `kubectl create`, push deploys from CI | `kubectl apply`, Argo CD / Flux (GitOps pull), SPCS spec | Few GitOps controllers exist for warehouses |

| | Imperative | Declarative |
|---|---|---|
| You write | The steps to get there | What should exist |
| State lives in | A history table, or in people's heads | A state file, or the live system compared with code |
| Re-run safety | Only if you make every script idempotent | Idempotent by design |
| Drift | Invisible | Shown by every plan |
| Preview | Read the script | Plan or diff output |
| Renames, data moves, backfills | Explicit, fine control | Weak; may drop and recreate |
| New environment | Replay the full history | Apply the end state directly |
| Typical failure | Partial runs, scripts that only work once | Unexpected destructive diffs, imperative escape hatches |

> **Rule of thumb.** Use declarative tools for anything you can drop and recreate without losing data: roles, warehouses, grants, views, tasks, alerts. Use imperative steps, or declarative plans that someone reviews line by line, for anything that holds data, and change it with expand/contract.

### Trade-offs

| | Terraform / OpenTofu | Pulumi | Snowflake CLI / DCM |
|---|---|---|---|
| Language | HCL | Python, TS, Go… | SQL + YAML |
| State | State file, you manage the backend | Local backend or Pulumi Cloud | The account itself |
| License | Terraform BSL; OpenTofu MPL fork | Apache 2.0 engine | Snowflake |
| Pick when | Multi-cloud estate, platform team | Engineers want loops and tests in a real language | Snowflake-only team that wants SQL people to own infra |

### Deploy tools compared (exp 14) (fill `docs/comparisons/platform-deploy-tools.md`)

| | Terraform | Snowflake CLI / Git / DCM | Snowflake Native Apps | Databricks Asset Bundles | AWS CDK / CloudFormation |
|---|---|---|---|---|---|
| Definition | HCL, declarative | SQL + Jinja scripts (imperative); DCM projects declarative | Manifest + idempotent setup script | YAML, declarative | Python/TS code that generates declarative templates |
| Deploys | Platform: accounts, IAM, warehouses, grants | Snowflake objects and code | A versioned product to consumer accounts | Jobs, pipelines and their code together | AWS infra and code assets together |
| State | State file you host and lock | The account itself | Versions and patches in the app package | Deployment state kept in the workspace | Stacks managed by AWS |
| Preview | `plan` | None for scripts; DCM has a plan | Dev mode install | `bundle validate` | `cdk diff`, change sets |
| Environments | Var files, workspaces, separate state | Jinja vars, separate databases | Dev mode vs released versions | `targets`; per-user dev mode built in | Separate stacks or accounts |
| Rollback | Re-apply the previous commit | Roll forward | Point the release directive back | Redeploy the previous commit | Automatic on a failed stack update |
| Drift | Every `plan` | None unless DCM | App owns its objects | Limited | CloudFormation drift detection |
| Lock-in | Low; one tool across clouds | Snowflake | Snowflake | Databricks | AWS |
| Free to try | Yes | Snowflake trial | Snowflake trial | Free Edition | `cdk synth` offline; free plan to deploy |

> **The pattern to take away.** Terraform for the platform, the native bundle tool for the workload. Each platform's own tool deploys code and its schedule as one versioned unit, which Terraform does awkwardly. Terraform gives you one plan, one state model and one review flow across Snowflake, Databricks and AWS, which no native tool does.

**Deliverable:** ADR-004 "Who owns which Snowflake objects": a table of object type, owning tool, and whether it is managed imperatively or declaratively. ADR-005 "Deploy tool per layer": which tool deploys the platform and which deploys workloads, for Snowflake, Databricks and AWS.

### Read

- [Terraform test mocking](https://developer.hashicorp.com/terraform/language/tests/mocking)
- [Snowflake Terraform provider](https://registry.terraform.io/providers/snowflakedb/snowflake/latest/docs): read the migration guide too
- [Databricks Asset Bundles](https://docs.databricks.com/aws/en/dev-tools/bundles/) · [Free Edition](https://docs.databricks.com/aws/en/getting-started/free-edition)
- [Snowflake Git integration](https://docs.snowflake.com/en/developer-guide/git/git-overview) · [EXECUTE IMMEDIATE FROM](https://docs.snowflake.com/en/sql-reference/sql/execute-immediate-from)
- [Snowflake Native App Framework](https://docs.snowflake.com/en/developer-guide/native-apps/native-apps-about): versions, patches, release directives
- [Snowflake CLI](https://docs.snowflake.com/en/developer-guide/snowflake-cli/index)
- [AWS CDK guide](https://docs.aws.amazon.com/cdk/v2/guide/home.html) · [CloudFormation drift](https://docs.aws.amazon.com/AWSCloudFormation/latest/UserGuide/using-cfn-stack-drift.html)
- [configure-aws-credentials](https://github.com/aws-actions/configure-aws-credentials): GHA OIDC to AWS · [LocalStack](https://docs.localstack.cloud)
- [OpenTofu](https://opentofu.org) · [Pulumi docs](https://www.pulumi.com/docs/)
- [Snowflake DevOps overview](https://docs.snowflake.com/en/developer-guide/builders/devops)
- [Snowflake CREATE OR ALTER](https://docs.snowflake.com/en/sql-reference/sql/create-or-alter): which objects support it and how
- [Kubernetes object management](https://kubernetes.io/docs/concepts/overview/working-with-objects/object-management/): the standard imperative vs declarative explainer
- [OpenGitOps principles](https://opengitops.dev): declarative + pulled + continuously reconciled

---

## Day 4: PR environments, CI and quality gates

*Experiments 06, 05, 07 · 1.5 h frameworks / 3.5 h lab / 1 h write-up*

Slim CI comes down to one idea: **prod's manifest is state**. Compare against it, build only what changed and its downstream models, and read everything else from prod. Quality gates then decide whether that build can be published. Write-Audit-Publish is the pattern that connects the two. All of it runs inside a per-PR clone of prod, so start the day by building that.

> **Imperative vs declarative:** dbt models are declarative: you write the `SELECT`, and dbt writes the DDL and decides how to materialise it. Slim CI is a *plan*: it compares the desired state in the manifest with what prod has. SQLMesh extends this by classifying each change as breaking or non-breaking before it applies anything. Hand-written `MERGE` stored procedures are the imperative alternative.

### Frameworks

- **Environment data strategy.** Clone of prod (realistic, exposes PII), sample (cheap, misses edge cases) or synthetic (safe, unrealistic). Masking policies and grants decide this more than cost does.
- **Ephemeral lifecycle.** Create on PR open, refresh on push, drop on close, plus a TTL reaper for environments whose close event was missed.
- **State-based selection.** `state:modified+` picks changed models and their downstream. `--defer` resolves unchanged `ref()`s to prod. You also need somewhere to keep prod's manifest.
- **Test taxonomy.** Unit (logic on fixed inputs), schema/contract (shape), data (assertions on real rows), reconciliation (prod vs PR diff). Each catches a different kind of bug.
- **Where gates sit.** Pre-merge on clone or sample data, pre-publish (WAP), post-load monitor. Severity `error` blocks; `warn` only makes noise.
- **Write-Audit-Publish.** Write to a staging location, audit it, publish only if the audit passes. This one pattern powers gates, blue/green and safe backfills.
- **dbt vs SQLMesh.** State diffing (dbt) vs change categorisation with virtual environments (SQLMesh).

### Lab

Step-by-step run sheets with expected outcomes: [exp 06](../experiments/06-ephemeral-env-zero-copy-clone/RUNSHEET.md) · [exp 05](../experiments/05-dbt-slim-ci-snowflake/RUNSHEET.md) · [exp 07](../experiments/07-data-quality-gates/RUNSHEET.md)

1. `[real]` **Per-PR environment first.** `CREATE DATABASE PR_N CLONE ANALYTICS_PROD` on open, drop on close, plus a reaper. Check what the clone carries with it: grants on child objects, policies, pipes, stages. Slim CI in the next step builds into this clone.
2. `[real]` A dbt-snowflake project of about 8 models on a small seed dataset. The prod job builds into `ANALYTICS_PROD` and saves `manifest.json`. Optionally keep a dbt-duckdb target for a fast local loop that costs no credits.
3. `[real]` The main workflow uploads the manifest as an artifact. The PR workflow downloads it with `actions/download-artifact@v8` (`run-id` + `github-token`) and runs slim CI. Compare model count and duration with a full build.
4. `[real]` Inject three failures: null keys, duplicate keys, a 40% row-count drop. Catch each with **dbt tests** and **Soda Core**, plus **GX Core** if time allows (all three connect to Snowflake). Score each tool on how clear its signal is and how much setup it needs.
5. `[local]` Add a dbt **unit test** and a model **contract**. Break each and compare which fails first.
6. `[paper]` List what dbt Cloud CI adds on top: managed state, deferral, PR comments.

### Snippets

Per-PR environment lifecycle `[real]`

```yaml
on:
  pull_request:
    types: [opened, synchronize, reopened, closed]
  schedule:
    - cron: "0 3 * * *"          # reaper for missed close events

env:
  ENV_DB: pr_${{ github.event.number }}

jobs:
  up:
    if: github.event_name == 'pull_request' && github.event.action != 'closed'
    runs-on: ubuntu-latest
    steps:
      - run: pip install snowflake-cli
      - run: snow sql -q "CREATE DATABASE IF NOT EXISTS $ENV_DB CLONE ANALYTICS_PROD"
  down:
    if: github.event.action == 'closed'
    runs-on: ubuntu-latest
    steps:
      - run: pip install snowflake-cli
      - run: snow sql -q "DROP DATABASE IF EXISTS $ENV_DB"
  reap:
    if: github.event_name == 'schedule'
    runs-on: ubuntu-latest
    steps:
      - run: ./reap.sh --older-than 72h --keep-open-prs   # SHOW DATABASES LIKE 'PR_%'
# connection: SNOWFLAKE_* env vars from environment secrets / OIDC
```

Slim CI in two commands (dbt-snowflake)

```bash
# on merge to main: the prod job persists its manifest as state
dbt build --target prod
mkdir -p state/prod && cp target/manifest.json state/prod/

# on PR: changed + downstream only; unchanged refs read prod
dbt build --target ci \
  --select state:modified+ \
  --defer --state state/prod
```

```yaml
# profiles.yml: only env_var() references, so it's safe to commit
# (un-ignore it in this experiment). CI schema = PR_<n>.
exp05:
  target: ci
  outputs:
    prod: &sf
      type: snowflake
      account: "{{ env_var('SNOWFLAKE_ACCOUNT') }}"
      user: "{{ env_var('SNOWFLAKE_USER') }}"
      private_key_path: "{{ env_var('SNOWFLAKE_PRIVATE_KEY_PATH') }}"
      role: DEPLOYER
      warehouse: EXP_WH
      database: ANALYTICS_PROD
      schema: ANALYTICS
      threads: 4
    ci:
      <<: *sf
      schema: "PR_{{ env_var('PR_NUMBER', 'LOCAL') }}"
```

dbt unit test: logic on fixed inputs (dbt 1.8+)

```yaml
unit_tests:
  - name: net_revenue_excludes_refunds
    model: fct_orders
    given:
      - input: ref('stg_orders')
        rows:
          - {order_id: 1, amount: 100, status: completed}
          - {order_id: 2, amount: 50,  status: refunded}
    expect:
      rows:
        - {order_id: 1, net_revenue: 100}
```

Soda v4 data contract: same assertions, different signal (validated offline with `soda contract test`)

```yaml
dataset: exp07/${DATABASE}/RAW/ORDERS     # Soda v4 data contract

columns:
  - name: ORDER_ID
    checks:
      - missing:
      - duplicate:

checks:
  - row_count:
      threshold:
        must_be_greater_than: 4000
  - freshness:
      column: LOADED_AT
      threshold:
        unit: day
        must_be_less_than: 1
```

Write-Audit-Publish skeleton `[real]`

```sql
-- WRITE: build into an audit location
CREATE OR REPLACE TABLE audit.fct_orders AS SELECT ...;

-- AUDIT: CI fails the job if any row returns
SELECT order_id FROM audit.fct_orders
GROUP BY order_id HAVING COUNT(*) > 1 OR order_id IS NULL;

-- PUBLISH: only after audit passes. Atomic, reversible.
ALTER TABLE audit.fct_orders SWAP WITH analytics.fct_orders;
```

### PR environment isolation levels

| Isolation level | How | Cost / effort | Catches |
|---|---|---|---|
| Shared dev | One DEV database | Lowest | Little; PRs collide |
| Schema per PR | `generate_schema_name` / schema suffix | Low | Model logic, not grants or db-level changes |
| Clone per PR | Zero-copy clone database | Low storage, needs a reaper | Realistic data, migrations, grants |
| Virtual / branched | SQLMesh virtual envs, lakeFS, Iceberg branches | New tool, new mental model | Same, with promotion by pointer swap |

### Quality tool trade-offs

| | dbt tests + unit tests | Great Expectations (GX Core) | Soda Core |
|---|---|---|---|
| Lives where | Inside the dbt DAG | Python, any dataframe or SQL source | YAML checks (SodaCL), any SQL source |
| Best at | Gates on models you build | Rich expectations, validation docs | Readable checks, fast to adopt |
| Weak at | Sources outside dbt, anomaly detection | Setup weight, API churn | History-based checks need the paid cloud |
| Use when | dbt is already the transform layer | Python-heavy ingestion, non-dbt stacks | Ops or analysts own the checks |

**Deliverable:** ADR-006 "PR environment strategy". A comparison matrix (`docs/comparisons/data-quality.md`) scoring each tool on the three injected failures. ADR-007 "Where quality gates sit in our pipeline".

### Read

- [dbt defer](https://docs.getdbt.com/reference/node-selection/defer) · [state method](https://docs.getdbt.com/reference/node-selection/methods#state)
- [dbt unit tests](https://docs.getdbt.com/docs/build/unit-tests) · [model contracts](https://docs.getdbt.com/docs/collaborate/govern/model-contracts)
- [dbt-duckdb](https://github.com/duckdb/dbt-duckdb)
- [Snowflake CREATE … CLONE](https://docs.snowflake.com/en/sql-reference/sql/create-clone): the "considerations" section
- [SQLMesh virtual environments](https://sqlmesh.readthedocs.io) · [lakeFS](https://lakefs.io)
- [Great Expectations docs](https://docs.greatexpectations.io) · [Soda Core](https://github.com/sodadata/soda-core)
- [dbt-audit-helper](https://github.com/dbt-labs/dbt-audit-helper): free prod vs PR reconciliation
- [SQLMesh](https://sqlmesh.readthedocs.io): plans and change categories

---

## Day 5: Promotion and atomic cutover

*Experiments 08, 09 · 1.5 h frameworks / 3.5 h lab / 1 h write-up*

Promotion should move one pinned artifact through environments, with each environment adding config and approvals, not new code. Cutover should be a pointer swap, so rolling back means swapping again. Most data teams get the first wrong by mapping a branch to each environment, and the second by deploying in place.

> **Imperative vs declarative:** GitHub Environments and protection rules are declarative. The deploy script and the `SWAP` are imperative steps. Deploys can also be push or pull. CI *pushes* changes, while GitOps tools (Argo CD, Flux) *pull* from Git and keep fixing anything that has drifted. Warehouses have no mature GitOps controller, so the scheduled drift `plan` from Day 3 is the closest equivalent.

### Frameworks

- **Build once, deploy many.** The bundle is keyed by commit SHA. Environments differ only in variables and secrets (12-factor config).
- **Branching vs environments.** Trunk-based development plus environment gates is the default. Gitflow maps release cadence to branches. A branch per environment is an anti-pattern, because merges drift and you end up testing something other than what you ship.
- **GitHub Environments.** Required reviewers, wait timers, branch rules, scoped secrets and vars, deployment history (which feeds Day 7's DORA metrics).
- **Data deploy strategies.** In-place (simple, risky), blue/green schema swap, view-pointer switch to versioned schemas, WAP per table. Rollback = swap back. Time Travel = recovery from disasters only.
- **Consumer stability.** BI tools and shares point at stable names, never at versioned ones.

### Lab

Step-by-step run sheets with expected outcomes: [exp 08](../experiments/08-env-promotion-gha-environments/RUNSHEET.md) · [exp 09](../experiments/09-blue-green-schema-swap/RUNSHEET.md)

1. `[real]` Create environments `dev`, `uat`, `prod`, with a required reviewer (you) and a `main`-only rule on prod. Put a different `WAREHOUSE_DB` var in each.
2. `[real]` One reusable `_deploy.yml` called three times with the same bundle. Prove prod received the exact bundle UAT tested (compare digests in the logs).
3. `[real]` Blue/green: build `ANALYTICS_GREEN`, audit it, then `SWAP WITH ANALYTICS`. Check that a consumer view in a `BI` schema now reads the new data, and that grants on the swapped schema behave as you expect.
4. `[real]` View-pointer variant: `ANALYTICS.FCT_ORDERS` is a view over `V_20261205.FCT_ORDERS`. Rollback = repoint the view.
5. `[real]` Disaster drill: deploy a bad table in place, then recover it with Time Travel (`CREATE … CLONE … AT(OFFSET => -600)`, `UNDROP`). Compare recovery time with swapping back.

### Snippets

`.github/workflows/_deploy.yml` (reusable)

```yaml
on:
  workflow_call:
    inputs:
      environment: {required: true, type: string}
      bundle:      {required: true, type: string}

jobs:
  deploy:
    runs-on: ubuntu-latest
    environment: ${{ inputs.environment }}   # gates + scoped vars
    steps:
      - uses: actions/download-artifact@v8
        with:
          name: ${{ inputs.bundle }}
      - run: sha256sum bundle.tgz            # same digest in every env
      - run: ./deploy.sh "${{ vars.WAREHOUSE_DB }}"
```

`.github/workflows/exp08-release.yml`

```yaml
on:
  push:
    branches: [main]
jobs:
  build:                       # the only place code is compiled
    runs-on: ubuntu-latest
    steps:
      - uses: actions/checkout@v7
      - run: ./build.sh > /dev/null && tar czf bundle.tgz dist/
      - uses: actions/upload-artifact@v7
        with:
          name: bundle-${{ github.sha }}
          path: bundle.tgz
  dev:
    needs: build
    uses: ./.github/workflows/_deploy.yml
    with: {environment: dev, bundle: "bundle-${{ github.sha }}"}
    secrets: inherit
  uat:
    needs: dev
    uses: ./.github/workflows/_deploy.yml
    with: {environment: uat, bundle: "bundle-${{ github.sha }}"}
    secrets: inherit
  prod:                        # pauses for your approval
    needs: uat
    uses: ./.github/workflows/_deploy.yml
    with: {environment: prod, bundle: "bundle-${{ github.sha }}"}
    secrets: inherit
```

Blue/green cutover and Time Travel recovery `[real]`

```sql
-- build next release beside prod
CREATE OR REPLACE SCHEMA analytics_green CLONE analytics;
-- ...dbt build --target green, run audits...

-- cut over atomically; rollback = run the same statement again
ALTER SCHEMA analytics_green SWAP WITH analytics;

-- disaster path (not a release mechanism):
-- restore a table as it was 10 minutes ago
CREATE OR REPLACE TABLE analytics.fct_orders_restored
  CLONE analytics.fct_orders AT(OFFSET => -600);

-- Views bind by name in Snowflake, so BI views follow the swap.
-- (In Postgres they bind by OID and would follow the old schema.)
```

### Deploy strategy trade-offs

| Strategy | Cutover | Rollback | Cost | Watch out for |
|---|---|---|---|---|
| In-place | Gradual, consumers see partial state | Restore / Time Travel | Lowest | Half-deployed windows |
| Schema swap | Atomic | Swap again (seconds) | 2× storage during build | Grants and objects that don't move with the schema |
| View pointer | Atomic per view | Repoint | Versioned copies | Cleaning up old versions |
| WAP per table | Atomic per table | Swap back | Low | Cross-table consistency |

**Deliverable:** ADR-008 "Branching and promotion model" (trunk + environments). ADR-009 "Release cutover strategy", with a rollback runbook of no more than five steps.

### Read

- [Using environments for deployment](https://docs.github.com/en/actions/deployment/targeting-different-environments/using-environments-for-deployment)
- [trunkbaseddevelopment.com](https://trunkbaseddevelopment.com)
- [Blue Green Deployment](https://martinfowler.com/bliki/BlueGreenDeployment.html): Fowler
- [12-factor: config](https://12factor.net/config)
- [ALTER SCHEMA … SWAP WITH](https://docs.snowflake.com/en/sql-reference/sql/alter-schema) · [Time Travel](https://docs.snowflake.com/en/user-guide/data-time-travel)
- [AT | BEFORE clause](https://docs.snowflake.com/en/sql-reference/constructs/at-before): Time Travel queries

---

## Day 6: Package, schedule, secure

*Experiments 10, 11, 12 · 1.5 h frameworks / 3.5 h lab (about 70 min per experiment) / 1 h write-up*

Today covers three topics, but they share one theme: **supply chain**. You learn what you ship (an image), what runs it (an orchestrator) and what can get into it (dependencies, actions, secrets). Keep each lab short and spend the time on trade-offs.

> **Imperative vs declarative:** A Dockerfile is an imperative list of steps that produces an immutable artifact. An SPCS or Kubernetes spec declares what should run, and the platform makes it so. In orchestration, Airflow defines tasks and their order in imperative code. Dagster assets declare what data should exist, and Snowflake task graphs can be declared with `CREATE OR ALTER TASK`.

### Frameworks

- **The image is the unit of deployment.** Lock files, pinned base image digests, multi-stage builds, non-root user. Tag with the SHA (immutable) and never deploy `latest` to prod.
- **Provenance.** SBOMs and build attestations (SLSA levels) answer "what is actually in prod?"
- **Deploy the code vs deploy the schedule.** Airflow syncs DAG files or bakes an image. Dagster deploys code locations. Snowflake Tasks are just objects, so you deploy them through migrations.
- **Orchestrator CI.** Import and integrity tests, policy tests (owner, retries, tags), and asset materialisation tests on fixtures.
- **CI threat model.** Secrets in logs, `pull_request_target` plus checking out untrusted code, third-party actions pinned by tag, an over-scoped `GITHUB_TOKEN`. Decide which scanners *gate* and which only *report*.

### Lab

Step-by-step run sheets with expected outcomes: [exp 10](../experiments/10-containerize-pipeline-docker/RUNSHEET.md) · [exp 11](../experiments/11-orchestrator-deploy-airflow/RUNSHEET.md) · [exp 12](../experiments/12-security-scanning-policy/RUNSHEET.md)

1. `[real]` Build a multi-stage image, push it to GHCR (free for public), scan it with Trivy and fail on CRITICAL. Run the same image with `docker run` locally and as a `container:` job.
2. `[paper]` Write the SPCS service spec for the same image. Note what changes: registry, compute pool, secrets. If your trial does allow SPCS, run it, but keep the compute pool tiny and suspend it straight away.
3. `[local]` Airflow: pytest `DagBag` integrity and policy tests in CI. Dagster: `materialize()` assets in a test.
4. `[real]` Snowflake Tasks: a task graph defined with `CREATE OR ALTER TASK` in a repeatable schemachange script, so your scheduling ships through the same pipeline as your schema.
5. `[real]` Security: plant a fake AWS key (gitleaks catches it), run Checkov on the Day 3 Terraform, enable Dependabot for `github-actions` and `pip`, and pin every action by SHA.

### Snippets

`Dockerfile`: multi-stage, locked, non-root

```dockerfile
FROM python:3.12-slim AS build
WORKDIR /app
COPY requirements.lock .
RUN pip wheel --no-cache-dir -r requirements.lock -w /wheels

FROM python:3.12-slim
COPY --from=build /wheels /wheels
RUN pip install --no-cache-dir /wheels/* && rm -rf /wheels
COPY src/ /app/src
WORKDIR /app
USER 1000
ENTRYPOINT ["python", "-m", "src.pipeline"]
```

Build, push, gate on scan (GHA + GHCR)

```yaml
permissions:
  contents: read
  packages: write
steps:
  - uses: actions/checkout@v7
  - uses: docker/login-action@v4
    with:
      registry: ghcr.io
      username: ${{ github.actor }}
      password: ${{ secrets.GITHUB_TOKEN }}
  - uses: docker/build-push-action@v7
    with:
      context: experiments/10-containerize-pipeline-docker
      push: true
      # GHCR names must be lowercase
      tags: ghcr.io/<you>/exp-pipeline:${{ github.sha }}
  - uses: aquasecurity/trivy-action@<pinned-sha>
    with:
      image-ref: ghcr.io/<you>/exp-pipeline:${{ github.sha }}
      severity: CRITICAL,HIGH
      exit-code: "1"           # gate, don't just report
```

`tests/test_dags.py`: Airflow integrity and policy

```python
from airflow.models import DagBag

bag = DagBag(dag_folder="dags")   # Airflow 3.4: include_examples was removed

def test_no_import_errors():
    assert bag.import_errors == {}

def test_every_dag_has_owner_and_retries():
    for dag_id, dag in bag.dags.items():
        assert dag.owner != "airflow", f"{dag_id}: set a real owner"
        assert dag.default_args.get("retries", 0) >= 1, dag_id

# Dagster equivalent: materialize([raw_orders, fct_orders]).success
```

Hardened workflow defaults

```yaml
permissions: {}                  # deny all; grant per job

jobs:
  scan:
    runs-on: ubuntu-latest
    permissions:
      contents: read
    steps:
      # pin by full SHA; a tag can be moved by whoever owns it
      - uses: actions/checkout@<40-char-sha>  # v4.x.y
        with:
          persist-credentials: false
      - run: docker run --rm -v "$PWD:/repo" zricethezav/gitleaks:latest git /repo
      - run: pip install checkov && checkov -d experiments/04-iac-terraform-snowflake

# .github/dependabot.yml
version: 2
updates:
  - package-ecosystem: github-actions
    directory: "/"
    schedule: {interval: weekly}   # bumps the pinned SHAs too
```

### Trade-offs

| | Airflow | Dagster | Snowflake Tasks |
|---|---|---|---|
| Unit of deploy | DAG files or baked image | Code location (image) | SQL objects via migrations |
| CI story | DagBag tests, linting, DAG parsing cost | Asset tests, definitions load; branch deploys are paid | Same as schema migrations |
| Pick when | Many external systems, big operator ecosystem | Asset-centric teams, strong local dev | Pure-Snowflake ELT, no extra infra |

| Scanner | Finds | Gate or report | Noise |
|---|---|---|---|
| Gitleaks | Committed secrets | Gate (pre-commit + CI) | Low; allowlist test fixtures |
| Checkov | IaC misconfig | Gate on high only | High; needs a curated skip list |
| Trivy | Image + dependency CVEs | Gate on CRITICAL with a fix available | Medium; base image drives most of it |
| Dependabot | Outdated dependencies and actions | Report (opens PRs) | PR volume; group the updates |

**Deliverable:** ADR-010 "Orchestrator for a Snowflake-centric team". A one-page CI threat model listing each threat, its control and the experiment that proves the control works.

### Read

- [Security hardening for GitHub Actions](https://docs.github.com/en/actions/security-for-github-actions/security-guides/security-hardening-for-github-actions)
- [Preventing pwn requests](https://securitylab.github.com/resources/github-actions-preventing-pwn-requests/): pull_request_target
- [SLSA](https://slsa.dev): supply-chain levels
- [Airflow best practices](https://airflow.apache.org/docs/apache-airflow/stable/best-practices.html): testing a DAG
- [Dagster docs](https://docs.dagster.io): testing assets
- [Snowflake tasks](https://docs.snowflake.com/en/user-guide/tasks-intro) · [SPCS overview](https://docs.snowflake.com/en/developer-guide/snowpark-container-services/overview)
- [Trivy](https://trivy.dev) · [Checkov](https://www.checkov.io) · [Gitleaks](https://github.com/gitleaks/gitleaks)

---

## Day 7: Measure it, then wire it end to end

*Experiment 13 + capstone · 1 h frameworks / 3.5 h capstone / 1.5 h write-up*

If you don't measure delivery, you can't tell whether all this pipeline work helped. In the morning, compute DORA metrics from the deployment history GitHub already recorded on Day 5. For the rest of the day, connect the week's pieces into one path and write the verdicts.

> **Imperative vs declarative:** Checks can be declared or scripted. Snowflake `ALERT`s and SodaCL declare a condition. A Python check script carries out steps. Drift is also something to measure: count how often the scheduled `plan` finds unmanaged changes, and track it as a platform health metric.

### Frameworks

- **DORA for data.** Deployment frequency, lead time for changes, change failure rate, time to restore. Add data-specific measures: freshness SLA breaches, failed quality gates per deploy, PR CI duration.
- **Where the numbers come from.** GitHub deployments and workflow runs give you most of DORA for free. Incidents need a label convention.
- **Alert on symptoms, not causes.** Alert on stale or wrong data that a consumer would notice, rather than on each task failure.
- **Scheduled checks are best-effort.** GHA cron jobs get delayed and are disabled after 60 days without repo activity. Snowflake Alerts live next to the data.

### Lab and capstone

Step-by-step run sheets with expected outcomes: [exp 13](../experiments/13-observability-dora-alerts/RUNSHEET.md) · [capstone](capstone-runsheet.md)

1. `[real]` Use `gh api` to pull deployments and runs for `prod`. Compute all four DORA keys for the week into `docs/dora-week1.md`.
2. `[real]` Freshness check on a cron schedule. On breach, open a GitHub issue labelled `incident`; closing it gives you time to restore.
3. `[real]` The same check written as a Snowflake `ALERT`, deployed through migrations. Compare the GHA cron check and the alert on latency, cost and who owns each.
4. **Capstone:** one PR goes through the whole path: pre-commit, CI lint and test, PR environment, slim dbt build with gates, merge, build the bundle once, dev, uat, prod with your approval, blue/green swap, a deployment recorded for DORA. Break it on purpose once and time the recovery.

### Snippets

DORA from data GitHub already has

```bash
# deployment frequency + lead time inputs
gh api "repos/{owner}/{repo}/deployments?environment=prod&per_page=100" \
  --jq '.[] | [.sha[0:7], .created_at] | @tsv' > prod_deploys.tsv

# change failure rate: share of release runs that failed
gh run list --workflow exp08-release.yml --limit 100 \
  --json conclusion \
  --jq 'group_by(.conclusion) | map({(.[0].conclusion): length}) | add'

# time to restore: incident issues, opened -> closed
gh issue list --label incident --state closed \
  --json createdAt,closedAt
```

Freshness alert as a GitHub issue

```yaml
on:
  schedule:
    - cron: "*/30 * * * *"      # best-effort timing
permissions:
  contents: read
  issues: write
jobs:
  freshness:
    runs-on: ubuntu-latest
    steps:
      - uses: actions/checkout@v7
      - env:
          GH_TOKEN: ${{ github.token }}
        run: |
          python experiments/13-observability-dora-alerts/src/check_freshness.py \
          || gh issue create --label incident \
               --title "fct_orders stale $(date -u +%FT%H:%MZ)" \
               --body "Freshness SLA (2h) breached. Run: $GITHUB_SERVER_URL/$GITHUB_REPOSITORY/actions/runs/$GITHUB_RUN_ID"
```

**Deliverable:** Update the root README table: status per experiment plus a one-line verdict. A capstone diagram in `docs/`. A list of open questions for week 2. Good candidates are SQLMesh, Iceberg branching and data contracts.

### Read

- [dora.dev](https://dora.dev): metrics definitions and research
- [Monitoring Distributed Systems](https://sre.google/sre-book/monitoring-distributed-systems/): SRE book, symptoms vs causes
- [Snowflake alerts](https://docs.snowflake.com/en/user-guide/alerts)
- [gh api manual](https://cli.github.com/manual/gh_api)
- [Elementary OSS](https://github.com/elementary-data/elementary): dbt-native observability

---

## Library

Longer sources that underpin the mental models. Read one a week after the course.

- **Accelerate**: Forsgren, Humble, Kim. The research behind DORA.
- **Continuous Delivery**: Humble & Farley. Build once, the deployment pipeline.
- **Fundamentals of Data Engineering**: Reis & Housley. The "undercurrents" chapters on DataOps.
- **Refactoring Databases**: Ambler & Sadalage. Expand/contract in depth.
- [Evolutionary Database Design](https://martinfowler.com/articles/evodb.html): the short version of the above
- [Snowflake DevOps guide](https://docs.snowflake.com/en/developer-guide/builders/devops): Snowflake's own CI/CD framing
- [dbt best practices](https://docs.getdbt.com/best-practices): environments and CI chapters
- [Google SRE book](https://sre.google/sre-book/table-of-contents/): free online

---

*Tool versions and preview features change. Check each `[paper]` snippet, and the syntax marked "check current docs", against the docs before relying on it.*
