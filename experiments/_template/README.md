<!--
TEMPLATE: exp- repo (one technique each)
Repo name: exp-<technique>-<main-tool>[-<source>]   e.g. exp-cdc-debezium-postgres
Delete these comments when filling in.
-->

# exp-<technique>-<tool>

> One-line answer to the question this repo asks. Write it last.

![status](https://img.shields.io/badge/status-<working|wip|abandoned>-<green|yellow|lightgrey>)

## Question

<What exactly did you want to find out? One or two sentences. A question, not a topic.>
Example: "Can Debezium capture deletes from Postgres and land them in a queryable table without losing ordering?"

## Setup

| Component | Version | Why this one |
|---|---|---|
| <tool> | <x.y> | <one reason> |
| <tool> | <x.y> | <one reason> |

```
<ASCII or mermaid diagram of the data flow, 3 to 6 boxes>
```

## Run it

Prerequisites: <Docker, Python 3.x, make>

```bash
git clone https://github.com/<you>/exp-<...>.git
cd exp-<...>
make up        # start services
make seed      # load sample data
make demo      # run the scenario this repo tests
make down      # clean up
```

## What I tested

| # | Scenario | Expected | Result |
|---|---|---|---|
| 1 | <insert / update / delete / late record / schema change> | <what should happen> | ✅ / ❌ / ⚠️ <short note> |
| 2 | | | |

## Verdict

<Three to five sentences. Does the technique work for the question? Under what conditions? Would you use it in production, and what would you change first?>

## Gotchas

- **<Short title>**: <what broke, why, how you fixed it or worked around it>.
- **<Short title>**: <...>

## Not covered

- <What you deliberately left out, so readers don't assume you tested it>

## Used in

- [<showcase-repo>](https://github.com/<you>/<showcase-repo>): <one line on how>

## Layout

```
exp-<...>/
├── README.md
├── Makefile              # up / seed / demo / test / down
├── docker-compose.yml
├── config/               # connector, tool, or warehouse config
├── sql/                  # DDL and seed data
├── src/                  # scripts that drive the scenario
├── tests/                # assertions for each row of "What I tested"
└── docs/
    └── notes.md          # raw notes, screenshots, dead ends
```
