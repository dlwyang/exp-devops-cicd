# Run sheet: exp 10, the image as the unit of deployment

**Day 6 · about 70 minutes · Docker on your laptop + GitHub (GHCR is free for public images)**

**What you're proving:**
- **One immutable, scanned image runs the same on your laptop and in CI.**
- **The scanner gate has to be tuned,** or it blocks every build. Most findings come from the base image and have no fix yet.

**How to read the expected outcomes**
- **Expected (verified):** I ran this step on 5 Dec 2026 on Apple Silicon, with Docker 28.4 and Trivy via its Docker image. The output is real. Vulnerability counts change daily as new CVEs are published, so yours will differ. What should match is the pattern.
- **Expected (from docs):** not run here.

**Before you start:** Docker is running. `cd experiments/10-containerize-pipeline-docker`.

---

## Step 1: Read the Dockerfile (5 min)

Find these four decisions:
1. **Two stages.** The build stage turns `requirements.lock` into wheels, and the runtime stage gets only the wheels and `src/`. No compilers or caches ship.
2. **A fully pinned lock file,** including transitive dependencies. It's deliberately out of date, for Step 5.
3. **`USER 1000`.** The container doesn't run as root.
4. **The base is `python:3.12-slim` by tag.** Step 4 pins it by digest.

---

## Step 2: Build and run (10 min)

```bash
docker build -t exp10-pipeline:local .
docker run --rm -e ENV=laptop exp10-pipeline:local
docker images exp10-pipeline:local --format '{{.Repository}}:{{.Tag}} {{.Size}}'
```

**Expected (verified)**

```text
pipeline ok | env=laptop | python=3.12.16 | requests=2.32.3 | uid=1000
exp10-pipeline:local 221MB
```

`uid=1000` confirms the non-root user. Your Python patch version depends on the day you pull the base image.

**Record:** the image size. Optional: build a single-stage version with `FROM python:3.12` (not slim) and compare.

---

## Step 3: Same code, same image, different config (5 min)

```bash
docker run --rm -e ENV=staging exp10-pipeline:local
```

**Expected (verified behaviour):** identical output apart from `env=staging`.

**Why it matters:** this is "build once, deploy many" from Day 5, applied to an image. Config comes from the environment, and the image never changes.

---

## Step 4: Pin the base image by digest (10 min)

```bash
docker buildx imagetools inspect python:3.12-slim | grep -m1 Digest
```

**Expected (from docs):** `Digest: sha256:…`.

Change both `FROM` lines to `FROM python:3.12-slim@sha256:<digest>` and rebuild.

**Record:** a tag like `3.12-slim` is a pointer the publisher moves whenever they rebuild. A digest never changes. Pinning makes the build reproducible, and it also means you **stop receiving base-image security fixes** until you bump the digest yourself. Dependabot (exp 12) can do that for you.

---

## Step 5: Scan it (15 min)

```bash
brew install trivy      # or use the Docker image below
trivy image --scanners vuln --pkg-types library --severity HIGH,CRITICAL exp10-pipeline:local
```

Without installing anything:

```bash
docker run --rm -v /var/run/docker.sock:/var/run/docker.sock aquasec/trivy:latest \
  image --scanners vuln --pkg-types library --severity HIGH,CRITICAL exp10-pipeline:local
```

**Expected (verified on 5 Dec 2026):** findings in the Python libraries, for example:

| Package | Installed | Severity | Fixed in |
|---|---|---|---|
| certifi | 2024.8.30 | CRITICAL (1) | 2026.10.18 |
| urllib3 | 2.2.3 | HIGH (6) | 2.6.0 – 2.8.0 |

Then scan the operating-system layer:

```bash
trivy image --scanners vuln --pkg-types os --severity HIGH,CRITICAL exp10-pipeline:local
```

**Expected (verified):** about **54 HIGH** findings in Debian packages, of which only about **7 have a fix available**. The rest are waiting on upstream fixes.

**Why it matters:** a gate that fails on *any* HIGH would block every build for weeks, through no fault of yours. The practical gate is "fail on HIGH/CRITICAL **that has a fix**" (`--ignore-unfixed`). Your own dependencies are the part you can fix today.

---

## Step 6: Fix and rescan (10 min)

Update `requirements.lock` to current versions. On 5 Dec 2026 these were:

```text
certifi==2026.11.20
charset-normalizer==3.5.3
idna==3.21
requests==2.34.2
urllib3==2.8.0
```

Check PyPI for newer ones. Then:

```bash
docker build -t exp10-pipeline:local .
docker run --rm exp10-pipeline:local
trivy image --scanners vuln --pkg-types library --severity HIGH,CRITICAL --exit-code 1 exp10-pipeline:local; echo "exit: $?"
```

**Expected (verified)**

```text
pipeline ok | env=local | python=3.12.16 | requests=2.34.2 | uid=1000
exit: 0
```

Exit code 0 means no HIGH or CRITICAL library findings, so the gate passes.

Commit the updated lock file.

---

## Step 7: Build, scan and push from CI (15 min)

```bash
cd ~/Documents/GitProjects/_DE_Projects/exp-devops-cicd
cp experiments/10-containerize-pipeline-docker/workflows/exp10-image.yml .github/workflows/
git add -A && git commit -m "exp10: image pipeline" && git push
gh run watch "$(gh run list --workflow exp10-image.yml --limit 1 --json databaseId -q '.[0].databaseId')"
```

**Expected (from docs):**
- **Scan step:** passes. The library findings are fixed (Step 6), and unfixed OS findings are ignored. If a *fixable* OS finding appears, the step fails. That's the gate working: bump the base digest and push again.
- **"Same image runs in CI":** prints `pipeline ok | env=ci | … | uid=1000`.
- **Push:** the image appears under your profile's **Packages** as `exp10-pipeline`, tagged with the commit SHA.

Make the package public (**Package settings → Change visibility**), then on your laptop:

```bash
docker run --rm ghcr.io/dlwyang/exp10-pipeline:<full commit sha>
```

**Record:** the tag is the commit SHA, so every image traces back to a commit, and nothing ever overwrites `latest`.

---

## Step 8: Snowpark Container Services, on paper (10 min)

In `variants/snowpark-container-services/spec.yaml`, write the service spec you'd use. Snowflake's docs list the exact fields. Note what changes compared with GHCR:
- The image is pushed to a Snowflake **image repository**, not GHCR.
- It runs on a **compute pool**, which you size and suspend.
- Secrets come from Snowflake `SECRET` objects.
- The same image digest can be promoted unchanged.

If your trial lets you create a compute pool, keep it `CPU_X64_XS`, set `AUTO_SUSPEND_SECS = 60`, and drop it when you're done.

---

## Step 9: Write it up (10 min)

**What I tested** (README.md): image size, non-root, digest pinning, the scan before and after fixing, and pushed and pulled from GHCR.

`docs/comparisons/`: add a row to your security notes. **Gate rule:** fail on fixable HIGH/CRITICAL, report everything else.

## Done when

- [ ] The image runs as uid 1000 on your laptop and in CI
- [ ] You saw library findings, fixed them, and the gate passed
- [ ] You can explain why the gate ignores unfixed OS findings
- [ ] The image is in GHCR, tagged with the commit SHA
