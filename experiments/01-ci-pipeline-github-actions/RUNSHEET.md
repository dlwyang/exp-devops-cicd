# Run sheet: exp 01, one CI pipeline on four platforms

**Day 1 · about 3 hours · GitHub (free, public repo) + Docker on your laptop**

**What you're proving:** every CI platform is built from the same primitives (trigger, runner, job graph, cache, artifact, secret, environment). Only the syntax and the operating cost differ. You run one pipeline (sqlfluff, ruff, pytest) on GitHub Actions, `act`, GitLab and Jenkins, then translate it to Azure Pipelines.

**How to read the expected outcomes**
- **Expected (verified):** I ran this step on 5 Dec 2026 with the versions pinned in this repo, and the output below is real.
- **Expected (from docs):** not run here. The outcome comes from the tool's documentation, so small wording differences are possible.

**Files this lab uses**

| File | Platform |
|---|---|
| `sql/`, `src/orders.py`, `tests/test_orders.py`, `requirements.txt`, `pyproject.toml` | The project being checked |
| `.github/workflows/exp01-ci.yml` (repo root) | GitHub Actions |
| `variants/gitlab-ci/.gitlab-ci.yml` | GitLab CI |
| `variants/jenkins/Dockerfile`, `variants/jenkins/Jenkinsfile` | Jenkins |
| `variants/azure-pipelines/azure-pipelines.yml` | Azure Pipelines (read only) |

---

**Before you start:** the Day 1 starter files (`.pre-commit-config.yaml`, `.sqlfluff`, `.github/workflows/exp01-ci.yml` and the exp 00/01 folders) must be committed and pushed to `main`.

---

## Step 0: Set up (5 min)

**Do**

```bash
cd ~/Documents/GitProjects/_DE_Projects/exp-devops-cicd
git switch main && git pull
git switch -c exp01/ci
source .venv/bin/activate          # created in exp 00
cd experiments/01-ci-pipeline-github-actions
pip install -r requirements.txt
```

**Expected:** the install ends with `Successfully installed …` and includes pytest 9.2.0, ruff 0.17.6 and sqlfluff 4.6.0.

---

## Step 1: Run the checks locally first (5 min)

The pipeline should only ever run commands you can also run on your laptop. This step proves those commands work before any CI system runs them.

**Do**

```bash
sqlfluff lint sql
ruff check .
pytest -q
```

**Expected (verified)**

```text
All Finished!
All checks passed!
...                                                                      [100%]
3 passed in 0.01s
```

**Why it matters:** each CI file in this lab is a thin wrapper around these three commands. Keep the logic in commands like these and the YAML only describes order, runner and caching, which keeps the move between platforms cheap. Embed logic in platform-specific YAML and every migration becomes a rewrite.

---

## Step 2: First GitHub Actions run, with a cold cache (15 min)

**Do:** read `.github/workflows/exp01-ci.yml` and find each primitive: trigger (`on:`), runner (`runs-on:`), job graph (`needs:`), matrix, cache, permissions. Then open a PR:

```bash
cd ~/Documents/GitProjects/_DE_Projects/exp-devops-cicd
echo "" >> experiments/01-ci-pipeline-github-actions/docs/notes.md
git add -A && git commit -m "exp01: first CI run"
git push -u origin exp01/ci
gh pr create --fill
gh pr checks --watch
```

**Expected (from docs):** three checks appear and pass:

```text
lint            pass
test (3.11)     pass
test (3.12)     pass
```

In the PR's **Checks** tab, the graph shows `lint` first, with both `test` jobs fanning out after it.

**Look at:** the `setup-python` step of the `lint` job. On this first run, it reports that no pip cache was found. The **Post Run actions/setup-python** step at the end saves one.

**Record:** total run time, and the duration of the `pip install` step.

---

## Step 3: Re-run with a warm cache (5 min)

**Do**

```bash
gh run list --workflow exp01-ci.yml --limit 1      # copy the run ID
gh run rerun <run-id>
gh run watch <run-id>
```

**Expected (from docs):** `setup-python` now logs `Cache restored from key: setup-python-…-pip-<hash>`, and `pip install` is faster.

**Record:** cold vs warm duration for `pip install`. With three small packages the difference is only a few seconds. With dbt plus a warehouse adapter it's often a minute or more. Write down both the number and that context.

**Why it matters:** the cache key includes a hash of `requirements.txt`. Change one pin and the next run starts cold. That's the trade-off between pinning exact versions and getting cache hits.

---

## Step 4: Break lint and watch the job graph stop (10 min)

**Do:** in `sql/fct_daily_revenue.sql`, change `SELECT` to `select`. Commit and push with `--no-verify`, so pre-commit doesn't catch it locally first:

```bash
git commit -am "break lint" --no-verify && git push
gh pr checks --watch
```

**Expected (from docs)**

```text
lint            fail
test (3.11)     skipping
test (3.12)     skipping
```

The failing step is `sqlfluff lint sql`, with the error `CP01 | Keywords must be upper case`.

**Then fix it:** change it back to `SELECT`, commit and push. All three checks are green again.

**Record:** how long it took from push to red. That's your feedback time for a lint error, compared with seconds at pre-commit.

---

## Step 5: The path filter (10 min)

**Do:** from `main`, create a second branch and PR that touches only the root `README.md`:

```bash
git switch main && git switch -c exp01/readme-only
echo "" >> README.md
git commit -am "readme only" && git push -u origin exp01/readme-only
gh pr create --fill
gh pr checks
```

**Expected (from docs):** no `exp01-ci` checks at all. `gh pr checks` reports that no checks were found.

**Record:** this saves runner minutes in a monorepo. Note the trap too: if `exp01-ci` were a **required** status check in branch protection, this PR would wait forever for a check that never starts. Teams usually work around it with a small always-run job.

**Clean up:** `gh pr close --delete-branch` and `git switch exp01/ci`.

---

## Step 6: Concurrency cancels the older run (10 min)

**Do:** push two commits within a few seconds of each other:

```bash
git commit --allow-empty -m "push one" && git push
git commit --allow-empty -m "push two" && git push
gh run list --workflow exp01-ci.yml --limit 3
```

Empty commits still trigger the workflow. For `pull_request` events, the path filter compares the whole PR against its base, not each commit.

**Expected (from docs):** the run for "push one" ends as **cancelled**, with an annotation like `Canceling since a higher priority waiting request for 'exp01-ci-refs/pull/<n>/merge' exists`. The run for "push two" completes.

**Record:** without `concurrency:`, both runs would finish and both would use minutes.

---

## Step 7: Run the same workflow locally with act (25 min)

**Do**

```bash
brew install act
cd ~/Documents/GitProjects/_DE_Projects/exp-devops-cicd
act -l
act pull_request -W .github/workflows/exp01-ci.yml --container-architecture linux/amd64
```

On first launch act asks which default image to use. Choose **Medium**. On Apple Silicon you need `--container-architecture linux/amd64`.

**Expected (from docs)**
- `act -l` lists `lint` in stage 0 and `test` in stage 1.
- Each job runs in a Docker container, and the output ends with `🏁  Job succeeded` lines for `lint` and both matrix legs of `test`.

**Look for:**
- whether the cache step actually restores anything
- whether `paths:` and `concurrency:` have any effect
- what would happen to a step that needed OIDC (`id-token: write`) or an environment approval

act can't produce real OIDC tokens or pause for approvals.

**Record:** act is good for fast iteration on workflow syntax and scripts. It doesn't prove the workflow will behave the same on GitHub.

---

## Step 8: GitLab CI with gitlab-ci-local (30 min, time-boxed)

**Do**

```bash
brew install gitlab-ci-local          # or: npm i -g gitlab-ci-local (needs a recent Node)
cd ~/Documents/GitProjects/_DE_Projects/exp-devops-cicd
cp experiments/01-ci-pipeline-github-actions/variants/gitlab-ci/.gitlab-ci.yml .gitlab-ci.yml
gitlab-ci-local --list
gitlab-ci-local
rm .gitlab-ci.yml                     # don't commit the root copy
```

The copy to the repo root is needed because GitLab, like GitHub, only reads the pipeline file from the repo root.

**Expected (from docs)**
- `--list` shows `lint` in stage `lint`, plus two parallel `test` jobs (one per Python version) in stage `test`.
- The run pulls `python:3.12` and `python:3.11` images and ends with every job marked as passed.

**If no jobs appear:** `rules: changes` didn't detect a change in the experiment folder. Comment out the two `rules:` lines and run again. Record that as a finding, because local and server evaluation of `rules` differ.

**Record:** map each GitLab keyword to its GitHub equivalent:

| GitHub Actions | GitLab CI |
|---|---|
| `on.pull_request.paths` | `rules: changes` |
| `runs-on` | `image` (plus runner tags) |
| `needs` | `stages` (or `needs`) |
| `strategy.matrix` | `parallel: matrix` |
| `concurrency.cancel-in-progress` | `interruptible` + `workflow:auto_cancel` |
| `setup-python` cache | `cache: key: files:` |
| Reusable workflow / composite action | `include`, CI/CD components, YAML anchors |

---

## Step 9: Jenkins in Docker (40 min, strictly time-boxed)

**Do:** build a Jenkins image that already has Python and the pipeline plugins, then start it with your repo mounted read-only:

```bash
cd ~/Documents/GitProjects/_DE_Projects/exp-devops-cicd
git push                                   # Jenkins builds committed code only
docker build -t exp01-jenkins experiments/01-ci-pipeline-github-actions/variants/jenkins
docker run -d --name exp01-jenkins -p 8080:8080 -v "$PWD":/repo:ro exp01-jenkins
```

Open http://localhost:8080. No login is needed, because the setup wizard and security are turned off for this local lab. Then:

1. **New Item**, enter `exp01`, choose **Pipeline**, then **OK**.
2. Under **Pipeline**, set **Definition** to *Pipeline script from SCM* and **SCM** to *Git*.
3. Set **Repository URL** to `file:///repo` and **Branch** to `*/exp01/ci`.
4. Set **Script Path** to `experiments/01-ci-pipeline-github-actions/variants/jenkins/Jenkinsfile`.
5. **Save**, then **Build Now**.

**Expected (from docs):** the build page shows three stages, **Setup**, **Lint** and **Test**, all green. The console output ends with `3 passed` and `Finished: SUCCESS`.

**If it fails:** read the console output. Common causes:
- the branch name doesn't match
- the code isn't committed
- the `docker build` step failed to download plugins

Time spent debugging here is part of what you're measuring. Stop at 40 minutes and write down where you got to.

**Record:**
- **Time to first green build.**
- **What *you* had to run or maintain.** Count the server, the plugins and the agent's Python. GitHub and GitLab hosted runners provide all of this for you.
- **Caching.** It's absent: each build creates a fresh venv.

That operational cost is the strongest argument against Jenkins for a new team.

**Clean up:** `docker rm -f exp01-jenkins`

---

## Step 10: Azure Pipelines (15 min, read only)

**Do:** read `variants/azure-pipelines/azure-pipelines.yml` next to the GitHub workflow.

**Expected:** the same shape, with different names: `pr.paths`, `pool.vmImage`, `dependsOn`, `strategy.matrix`, and an explicit `Cache@2` task.

**Record:** two differences. Caching is a separate task rather than a flag on the Python setup step. Shared pipeline code uses `template:` and `extends:`, which compare with GitHub's reusable workflows.

---

## Step 11: Write it up (20 min)

1. Fill in `docs/comparisons/ci-platforms.md` (repo root) using what you recorded:

   | | GitHub Actions | act | GitLab (local) | Jenkins | Azure |
   |---|---|---|---|---|---|
   | Lines of config | | | | | |
   | Time to first green | | | | | n/a |
   | Path filter syntax | | | | | |
   | Cache effort | | | | | |
   | Shared pipeline code | | | | | |
   | What you have to operate | | | | | |

2. Fill in the **What I tested** table in this experiment's `README.md`. Use one row each for Steps 2–9.

3. Write `docs/adr/ADR-001-ci-platform.md`. Answer: which platform for a Snowflake data team, and what condition would make you choose GitLab instead? Examples: a self-managed requirement, or source code already living in GitLab.

```bash
git add -A && git commit -m "exp01: results and ADR-001" && git push
```

## Done when

- [ ] GitHub Actions ran cold and warm, failed on lint, skipped on a README-only PR, and cancelled a superseded run
- [ ] The same pipeline ran under act, GitLab (local) and Jenkins, or you recorded where it stopped
- [ ] Comparison table and ADR-001 are written
