# Run sheet: exp 00, shift-left with pre-commit

**Day 1 · about 45 minutes · runs on your laptop, no cloud accounts**

**What you're proving:** a pre-commit hook catches bad SQL and leaked secrets before they reach Git, and anyone can bypass it, so CI has to run the same checks again.

**How to read the expected outcomes**

- **Expected (verified):** I ran this step on 5–6 Dec 2026 with the versions pinned in this repo, and the output below is real.
- **Expected (from docs):** not run here. The outcome comes from the tool's documentation, so small wording differences are possible.

---

**Before you start:** the Day 1 starter files (`.pre-commit-config.yaml`, `.sqlfluff`, `.github/workflows/exp01-ci.yml` and the exp 00/01 folders) must be committed and pushed to `main`.

---

## Step 0: Set up (5 min)

**Do**

```bash
cd ~/Documents/GitProjects/_DE_Projects/exp-devops-cicd
git switch main && git pull
git switch -c exp00/precommit
python3 -m venv .venv
source .venv/bin/activate
pip install pre-commit==4.7.0 sqlfluff==4.6.0
```

**Expected (verified):** `pre-commit --version` prints `pre-commit 4.7.0`.

**If not:** check `which pre-commit`. It should point inside `.venv/`. If it doesn't, run `source .venv/bin/activate` again.

---

## Step 1: Read the two config files (5 min)

**Do:** open `.pre-commit-config.yaml` and `.sqlfluff` at the repo root.

**Expected:**

- `.pre-commit-config.yaml` has three hooks: `sqlfluff-lint`, `ruff-check` and `gitleaks`. Each one is pinned with `rev:` to an exact version.
- `.sqlfluff` sets `dialect = snowflake` and requires upper-case keywords and function names.

**Why it matters:** the pinned versions are what make the hooks give the same result on every machine. CI installs the same versions from `requirements.txt` in exp 01. If the two drift apart, a commit can pass locally and fail in CI.

---

## Step 2: Install the hook into Git (1 min)

**Do**

```bash
pre-commit install
```

**Expected (verified)**

```text
pre-commit installed at .git/hooks/pre-commit
```

**Why it matters:** this writes a script into `.git/hooks/`, which Git doesn't track. Every clone has to run `pre-commit install` again. This is the first reason pre-commit alone isn't enough.

---

## Step 3: Run every hook on the whole repo (2 min)

**Do**

```bash
pre-commit run --all-files
```

**Expected (verified):** the first run takes about a minute while pre-commit builds an environment for each hook (gitleaks downloads Go). Then:

```text
sqlfluff-lint............................................................Passed
ruff check...............................................................Passed
Detect hardcoded secrets.................................................Passed
```

**Record:** how long the first run took and how long a second run takes. The second is a few seconds because the environments are cached in `~/.cache/pre-commit`.

---

## Step 4: Commit bad SQL and watch it get blocked (5 min)

**Do:** create `experiments/00-shift-left-precommit-sqlfluff/sql/bad_orders.sql` with exactly this content:

```sql
select order_id, Customer_ID,sum(order_amount) as total
from raw.orders
   where order_status = 'completed'
group by 1,2
```

Then:

```bash
git add experiments/00-shift-left-precommit-sqlfluff/sql/bad_orders.sql
git commit -m "add bad sql"
```

**Expected (verified):** the commit is refused. sqlfluff reports 12 violations:

```text
sqlfluff-lint............................................................Failed
- hook id: sqlfluff-lint
- exit code: 1

== [experiments/00-shift-left-precommit-sqlfluff/sql/bad_orders.sql] FAIL
L:   1 | P:   1 | CP01 | Keywords must be upper case. [capitalisation.keywords]
L:   1 | P:   1 | LT09 | Select targets should be on a new line unless there is
                       | only one select target. [layout.select_targets]
L:   1 | P:  18 | CP02 | Unquoted identifiers must be consistently lower case.
                       | [capitalisation.identifiers]
L:   1 | P:  30 | CP03 | Function names must be upper case.
                       | [capitalisation.functions]
L:   1 | P:  30 | LT01 | Expected single whitespace between comma ',' and
                       | function name identifier. [layout.spacing]
L:   1 | P:  48 | CP01 | Keywords must be upper case. [capitalisation.keywords]
L:   2 | P:   1 | CP01 | Keywords must be upper case. [capitalisation.keywords]
L:   3 | P:   1 | LT02 | Line should not be indented. [layout.indent]
L:   3 | P:   4 | CP01 | Keywords must be upper case. [capitalisation.keywords]
L:   4 | P:   1 | CP01 | Keywords must be upper case. [capitalisation.keywords]
L:   4 | P:   7 | CP01 | Keywords must be upper case. [capitalisation.keywords]
L:   4 | P:  12 | LT01 | Expected single whitespace between comma ',' and numeric
                       | literal. [layout.spacing]
ruff check...........................................(no files to check)Skipped
Detect hardcoded secrets.................................................Passed
```

**Check:** `git log --oneline -1` still shows the previous commit. Nothing was committed.

**Record:** the rule codes. CP is capitalisation, LT is layout. Most violations are style; none of them is a logic bug. Linting enforces consistency, and it can't tell you the SQL is wrong.

---

## Step 5: Let the tool fix it (3 min)

**Do**

```bash
sqlfluff fix experiments/00-shift-left-precommit-sqlfluff/sql/bad_orders.sql
cat experiments/00-shift-left-precommit-sqlfluff/sql/bad_orders.sql
```

**Expected (verified)**

```sql
SELECT
    order_id,
    customer_id,
    SUM(order_amount) AS total
FROM raw.orders
WHERE order_status = 'completed'
GROUP BY 1, 2
```

Running `sqlfluff lint` on the file again prints only `All Finished!`.

**Clean up:** you don't need this file in the repo.

```bash
git rm -f experiments/00-shift-left-precommit-sqlfluff/sql/bad_orders.sql
```

---

## Step 6: Try to commit a secret (5 min)

**Do:** create `experiments/00-shift-left-precommit-sqlfluff/config/connection.py` containing fake keys. The `printf` below joins the pieces when you run it, so this run sheet never contains a complete key. Otherwise GitHub would block any push of this file (see Step 7).

```bash
printf 'SNOWFLAKE_ACCOUNT = "xy12345.ap-southeast-1"\nAWS_ACCESS_KEY_ID = "%s%s"\nAWS_SECRET_ACCESS_KEY = "%s%s"\n' \
  AKIA Z3MQRT7PX2LN4WQB kQ9vR2mT8xLp4sWn7bZc 1dYf6hJg3aEu5iOo0PqX \
  > experiments/00-shift-left-precommit-sqlfluff/config/connection.py
cat experiments/00-shift-left-precommit-sqlfluff/config/connection.py
```

`cat` shows three lines: the account identifier, a 20-character key ID starting with `AKIA`, and a 40-character secret.

```bash
git add experiments/00-shift-left-precommit-sqlfluff/config/connection.py
git commit -m "add creds"
```

**Expected (verified):** the commit is refused with two findings:

```text
Detect hardcoded secrets.................................................Failed
- hook id: gitleaks
- exit code: 1

Finding:     AWS_SECRET_ACCESS_KEY = "REDACTED"
RuleID:      generic-api-key
File:        experiments/00-shift-left-precommit-sqlfluff/config/connection.py
Line:        3

Finding:     ...WS_ACCESS_KEY_ID = "REDACTED
RuleID:      aws-access-token
File:        experiments/00-shift-left-precommit-sqlfluff/config/connection.py
Line:        2

WRN leaks found: 2
```

**Record:** the account identifier on line 1 was **not** flagged. Gitleaks finds credentials, not sensitive configuration. Also note two different detection methods: `aws-access-token` matches a known key format, while `generic-api-key` is triggered by randomness (entropy) next to a key-like name.

---

## Step 7: Bypass the hook (3 min)

**Do**

```bash
git commit --no-verify -m "add creds (bypassed)"
git log --oneline -1
```

**Expected (verified behaviour of `--no-verify`):** the commit succeeds. Your local history now holds the "secret".

**This step is the main lesson.** Pre-commit is a convenience for honest developers, not a control. Anyone can skip it, a new clone doesn't have it installed, and GitHub's web editor never runs it. Exp 01 and exp 12 run the same checks in CI, where they can't be skipped.

**Expected (verified):** if you push this commit, GitHub rejects it. Push protection (secret scanning) is free on public repos and runs on GitHub's side, so `--no-verify` can't skip it:

```text
remote: error: GH013: Repository rule violations found for refs/heads/...
remote: - GITHUB PUSH PROTECTION
remote:     - Push cannot contain secrets
remote:       —— Amazon AWS Access Key ID ——
remote:       —— Amazon AWS Secret Access Key ——
```

This blocked the push of this very run sheet when it first contained the literal keys. That's why Step 6 builds them with `printf`. Server-side checks are the layer a developer can't skip. On private repos on the free plan this protection isn't available, and CI scanning (exp 12) has to cover that gap.

**Undo it now:**

```bash
git reset --hard HEAD~1
git status            # should be clean
```

In real life, a secret that reached a pushed commit must be **rotated**. Deleting it in a later commit leaves it in Git history.

---

## Step 8 (optional): Handle a false positive (5 min)

Test fixtures sometimes contain values that look like secrets. This step shows a false positive and the quickest way to silence it.

**Do:** create `experiments/00-shift-left-precommit-sqlfluff/tests/test_fixture.py` containing a dummy key. As in Step 6, `printf` joins the pieces so this run sheet never contains the full value on a line gitleaks would flag.

```bash
printf 'API_KEY = "%s%s"\n' Xk9mP2vQ7r T4wL8nB3sD \
  > experiments/00-shift-left-precommit-sqlfluff/tests/test_fixture.py
cat experiments/00-shift-left-precommit-sqlfluff/tests/test_fixture.py
git add experiments/00-shift-left-precommit-sqlfluff/tests/test_fixture.py
git commit -m "add test fixture"
```

**Expected (verified):** the commit is refused with one finding:

```text
Finding:     API_KEY = "REDACTED"
RuleID:      generic-api-key
Entropy:     4.321928
File:        experiments/00-shift-left-precommit-sqlfluff/tests/test_fixture.py
Line:        1
```

This is the generic rule from Step 6: a key-like name next to a random-looking value. The entropy of 4.32 is above the rule's threshold of 3.5. Gitleaks can't tell that the value is a dummy.

**Do:** add `# gitleaks:allow` to the end of the line:

```python
API_KEY = "Xk9mP2vQ7rT4wL8nB3sD"  # gitleaks:allow
```

```bash
git add experiments/00-shift-left-precommit-sqlfluff/tests/test_fixture.py
git commit -m "add test fixture"
```

**Expected (verified):** the commit goes through. Gitleaks skips any line that contains `gitleaks:allow`.

```text
ruff check...............................................................Passed
Detect hardcoded secrets.................................................Passed
```

**Record:** where you stand on allowlisting. Is an inline allow comment acceptable, or should allowlisting go through a reviewed `.gitleaks.toml`?

|                    | Inline `# gitleaks:allow`                | `.gitleaks.toml` allowlist                                 |
| ------------------ | ---------------------------------------- | ---------------------------------------------------------- |
| Who can use it     | Anyone who's committing                  | Whoever can change that file, e.g. via CODEOWNERS review   |
| Visible in review? | Only if the reviewer notices the comment | Yes, it's a separate config change                         |
| Scope              | One line                                 | Rules, paths (e.g. `tests/fixtures/**`) or specific values |
| Risk               | Silences a real secret just as easily    | Slower, but reviewed in one place                          |

**Why it matters:** an inline allow is effectively a `--no-verify` for one line. A common position is that inline allows are fine in a personal repo, while a team repo routes allowlisting through `.gitleaks.toml` with required review.

Also note: GitHub push protection would **not** block this value. It only recognises provider formats, such as AWS keys, not generic high-entropy strings.

**Clean up:** remove the fixture so Step 9's `git add -A` doesn't push it.

```bash
git reset --hard HEAD~1
```

---

## Step 9: Write it up (10 min)

Fill in the **What I tested** table in this experiment's `README.md`:

| #   | Scenario                               | Expected                         | Result |
| --- | -------------------------------------- | -------------------------------- | ------ |
| 1   | Badly formatted SQL committed          | Blocked by sqlfluff              |        |
| 2   | `sqlfluff fix` on the same file        | All violations fixed             |        |
| 3   | AWS key committed                      | Blocked by gitleaks (2 findings) |        |
| 4   | Snowflake account identifier committed | Not flagged                      |        |
| 5   | `git commit --no-verify`               | Hook bypassed                    |        |

Also note the first-run and cached-run times from Step 3. Then commit your notes. Pre-commit will check that commit too.

```bash
git add -A && git commit -m "exp00: results" && git push -u origin exp00/precommit
```

## Done when

- [x] The hook blocked bad SQL and a fake secret
- [x] You bypassed it once and undid the bypass
- [x] The README table is filled in
