# exp-devops-cicd

DevOps and CI/CD patterns for data engineering, tested one question at a time.
Home stack: **GitHub Actions + Snowflake**. Each experiment also compares the alternatives under `variants/`.

**Course outline:** [docs/course-outline.md](docs/course-outline.md), the 7-day learning roadmap (readable on GitHub mobile). A styled version is in [docs/course-outline.html](docs/course-outline.html); open that one in a browser.

## Experiments

| # | Experiment | Theme | Status |
|---|---|---|---|
| 00 | [shift-left-precommit-sqlfluff](experiments/00-shift-left-precommit-sqlfluff) | Local dev loop | todo |
| 01 | [ci-pipeline-github-actions](experiments/01-ci-pipeline-github-actions) | CI fundamentals | todo |
| 02 | [auth-oidc-snowflake](experiments/02-auth-oidc-snowflake) | Secrets & identity | todo |
| 03 | [schema-migration-schemachange](experiments/03-schema-migration-schemachange) | Database change mgmt | todo |
| 04 | [iac-terraform-snowflake](experiments/04-iac-terraform-snowflake) | Infrastructure as code | todo |
| 05 | [dbt-slim-ci-snowflake](experiments/05-dbt-slim-ci-snowflake) | Transformation CI | todo |
| 06 | [ephemeral-env-zero-copy-clone](experiments/06-ephemeral-env-zero-copy-clone) | Environments | todo |
| 07 | [data-quality-gates](experiments/07-data-quality-gates) | Testing | todo |
| 08 | [env-promotion-gha-environments](experiments/08-env-promotion-gha-environments) | Release flow | todo |
| 09 | [blue-green-schema-swap](experiments/09-blue-green-schema-swap) | Deploy & rollback | todo |
| 10 | [containerize-pipeline-docker](experiments/10-containerize-pipeline-docker) | Packaging | todo |
| 11 | [orchestrator-deploy-airflow](experiments/11-orchestrator-deploy-airflow) | Orchestration | todo |
| 12 | [security-scanning-policy](experiments/12-security-scanning-policy) | DevSecOps | todo |
| 13 | [observability-dora-alerts](experiments/13-observability-dora-alerts) | Ops & metrics | todo |
| 14 | [platform-deploy-frameworks](experiments/14-platform-deploy-frameworks) | Deploy tools: Terraform vs Snowflake vs Native Apps vs DABs vs CDK | todo |

## Layout

```
exp-devops-cicd/
├── .github/
│   ├── workflows/        # ALL GHA workflows live here (GitHub only reads root). Name: expNN-<what>.yml, scope with `paths:`
│   └── actions/          # reusable composite actions shared by experiments
├── shared/
│   ├── snowflake/bootstrap/  # one-time account setup: EXP_* roles, warehouse, resource monitor (cost guardrail)
│   ├── data/             # seed datasets reused across experiments
│   ├── python/           # shared helpers (connection, config)
│   └── docker/           # base images
├── experiments/
│   ├── _template/        # copy this to start a new experiment
│   └── NN-<technique>-<tool>/
│       ├── README.md     # Question / Setup / What I tested / Verdict / Gotchas
│       ├── config/  sql/  src/  tests/
│       ├── variants/<tool>/   # alternative implementations for trade-off comparison
│       └── docs/notes.md
└── docs/
    ├── comparisons/      # cross-experiment tool trade-off matrices
    ├── adr/              # decision records: "for X I'd pick Y because..."
    └── cheatsheets/      # quick reference per tool
```

## Conventions

- One Snowflake database per experiment: `EXP_NN_<NAME>`, so teardown is a single `DROP DATABASE`.
- Credentials only in `.env` (gitignored) locally and in GitHub Environments secrets in CI.

