# Run sheet: exp 12, securing the pipeline itself

**Day 6 · about 70 minutes · Docker on your laptop + GitHub**

**What you're proving:**
- **Each scanner covers a different threat.**
- **Each has blind spots,** and you'll find two real ones in this repo.
- **The workflow itself is attack surface:** token permissions, action pinning, and which events get secrets.

**How to read the expected outcomes**
- **Expected (verified):** I ran this step against this repo on 5 Dec 2026 (gitleaks, Checkov 3.4.14 and Trivy, all via Docker images), and the output is real.
- **Expected (from docs):** not run here.

---

## Step 1: Fill in the threat model as you go (5 min)

Open `docs/threat-model.md`. Each row is a threat, the control for it, and the lab that proves the control works. You'll add to it as you go, and it's the main write-up for this lab.

---

## Step 2: Secrets across the whole history (10 min)

```bash
cd ~/Documents/GitProjects/_DE_Projects/exp-devops-cicd
docker run --rm -v "$PWD:/repo" zricethezav/gitleaks:latest git /repo
docker run --rm -v "$PWD:/repo" zricethezav/gitleaks:latest dir /repo
```

**Expected (verified)**

```text
INF 2 commits scanned.
INF no leaks found
...
INF no leaks found
```

Your commit count will be higher.

**Why both modes:**
- **`git`** scans every commit ever made. A secret deleted in a later commit is still found.
- **`dir`** scans the files as they are now, including uncommitted ones.

**Record:** the exp 00 run sheet builds its fake key from pieces. That's why the history is clean. GitHub push protection blocked the first version, which had the literal key.

---

## Step 3: Infrastructure and dependency scanners, and their blind spots (20 min)

### 3a. Checkov on two Terraform folders

```bash
docker run --rm -v "$PWD:/repo" -w /repo bridgecrew/checkov:latest \
  -d experiments/04-iac-terraform-snowflake/variants/terraform --framework terraform --compact
docker run --rm -v "$PWD:/repo" -w /repo bridgecrew/checkov:latest \
  -d experiments/14-platform-deploy-frameworks/variants/terraform --framework terraform --compact
```

**Expected (verified)**
- **exp 04 (Snowflake only):** the Checkov banner, then **no results at all**. Checkov 3.4.14 has no policies for Snowflake resources.
- **exp 14 (Snowflake + Databricks + AWS):**
  - **Totals:** `Passed checks: 4, Failed checks: 7`.
  - **Every failure is on `aws_s3_bucket.raw`:** replication, event notifications, public access block, versioning, KMS encryption, access logging and lifecycle.

**Record:**
- **Blind spot #1:** a green Checkov run on Snowflake Terraform means "nothing checked", not "secure". Snowflake security (network policies, MFA, role design) needs its own checks, such as a SQL test or a custom Checkov policy.
- **Noise:** for AWS, several of the 7 aren't relevant to a lab bucket (replication, event notifications). That's why this lab starts Checkov in **report** mode (`--soft-fail`).

### 3b. Trivy on every dependency file

```bash
docker run --rm -v "$PWD:/repo:ro" aquasec/trivy:latest fs --scanners vuln /repo
```

**Expected (verified):** it finds and reports **clean** for these files:
- `requirements.txt` in exp 01, 05, 07, and both exp 11 variants

**It never mentions `experiments/10-containerize-pipeline-docker/requirements.lock`.** That's the file with a CRITICAL certifi and 6 HIGH urllib3 findings (exp 10, Step 5).

**Prove it's the file name:**

```bash
T=$(mktemp -d) && cp experiments/10-containerize-pipeline-docker/requirements.lock $T/requirements.txt
docker run --rm -v "$T:/scan:ro" aquasec/trivy:latest fs --scanners vuln --severity HIGH,CRITICAL --ignore-unfixed --exit-code 1 /scan; echo "exit: $?"
```

**Expected (verified):** the findings are listed, then `exit: 1`.

**Record:**
- **Blind spot #2:** scanners only check files whose names they recognise. Either name lock files the way your scanner expects, or scan the *built image* as well (exp 10 does).
- **Coverage:** for each scanner, write down what it actually looked at.

If you fixed `requirements.lock` in exp 10 Step 6, this step shows exit 0. Use `git show HEAD~N:…` to get the old version, or accept the result from this sheet.

---

## Step 4: Pin actions by commit SHA (10 min)

A tag like `actions/checkout@v7` can be moved to different code by whoever controls the repo. A full commit SHA can't.

```bash
gh api repos/actions/checkout/commits/v7.0.1 -q .sha
```

**Expected (verified):** `3d3c42e5aac5ba805825da76410c181273ba90b1`.

The workflows in exp 10, 11 and 12 already use the form `uses: actions/checkout@3d3c42e…  # v7.0.1`. Pick one older workflow in `.github/workflows/` (for example `exp01-ci.yml`) and convert all its `uses:` lines the same way. For the other repos, look up each SHA with the same `gh api` command.

**Record:** the trade-off. A pinned SHA is safe, but you stop receiving fixes until something bumps it. Step 6 sets that up.

---

## Step 5: Run the security workflow (10 min)

```bash
cp experiments/12-security-scanning-policy/workflows/exp12-security.yml .github/workflows/
git switch -c exp12/security && git add -A && git commit -m "exp12: security workflow" && git push -u origin exp12/security
gh pr create --fill && gh pr checks --watch
```

**Expected (from docs, based on the verified local runs)**
- **`secrets`:** passes.
- **`dependencies`:** passes, because of blind spot #2.
- **`iac`:** passes with findings listed, because `--soft-fail` means report only.

**Then try a leak.** Commit a fake key built the exp 00 way (`printf` with pieces), push with `--no-verify`, and watch two things:
- **GitHub push protection** may reject the push before CI even runs.
- **If the push gets through,** the `secrets` job fails.

Remove the commit afterwards with `git reset --hard HEAD~1` and `git push --force-with-lease`.

**Read the `permissions: {}` line** at the top of the workflow. Each job gets `contents: read` and nothing else. Try adding a step that runs `gh issue list` with `GH_TOKEN: ${{ github.token }}` to the `iac` job.

**Expected (from docs):** it fails with a 403 or a "Resource not accessible by integration" error, because the token has no `issues` permission.

---

## Step 6: Dependabot (10 min)

```bash
cp experiments/12-security-scanning-policy/config/dependabot.yml .github/dependabot.yml
git add .github/dependabot.yml && git commit -m "exp12: dependabot" && git push
```

Merge the PR first if you're still on the branch. Then in GitHub, go to **Insights → Dependency graph → Dependabot**, and choose **Check for updates** for each entry.

**Expected (from docs):** within minutes, PRs appear, for example:
- one grouped PR bumping GitHub Actions, which updates SHA pins too
- one grouped pip PR across the three experiment folders
- a Docker PR for exp 10's base image

**Record:** how many PRs appeared and how many you'd actually merge this week. Grouping is what makes Dependabot bearable.

---

## Step 7: The `pull_request_target` trap, on paper (5 min)

Read GitHub Security Lab's "Preventing pwn requests". In `docs/threat-model.md`, explain in two sentences why this combination is dangerous:

```yaml
on: pull_request_target        # runs with the base repo's secrets and a write token
steps:
  - uses: actions/checkout@...
    with:
      ref: ${{ github.event.pull_request.head.sha }}   # ...on code from a stranger's fork
```

Don't run it.

---

## Step 8: Write it up (10 min)

1. Finish `docs/threat-model.md`. Every row should have a control and a "proven by" lab.

2. **What I tested** (README.md):

| # | Scanner | Expected | Result |
|---|---|---|---|
| 1 | gitleaks, git and dir modes | No leaks | |
| 2 | Checkov on Snowflake TF | Nothing checked | |
| 3 | Checkov on AWS TF | 7 S3 findings | |
| 4 | Trivy fs | Skips `requirements.lock` | |
| 5 | Token with `permissions: {}` | 403 on issues | |
| 6 | Dependabot | Grouped PRs | |

3. `docs/comparisons/security-scanners.md`: gate or report for each scanner, and why.

## Done when

- [ ] You found both blind spots yourself
- [ ] At least one workflow has every action pinned by SHA
- [ ] Dependabot opened grouped PRs
- [ ] The threat model is complete
