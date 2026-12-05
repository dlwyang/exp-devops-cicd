# Run sheet: Day 0, Snowflake trial and local connection

**About 45 minutes · do this before exp 02**

**What you end up with:** a trial account with cost guardrails, two pipeline roles (`DEPLOYER`, `INFRA_ADMIN`), a key-pair login for your own user, and a working `snow` CLI connection named `exp`. Every later lab assumes all of this.

**How to read the expected outcomes**
- **Expected (verified):** I ran this step, and the output is real.
- **Expected (from docs):** not run here, because I have no Snowflake account. Check the details against the Snowflake docs if they differ.

---

## Step 1: Create the trial (10 min)

**Do:** sign up at https://signup.snowflake.com. Choose **Enterprise** edition (it gives you up to 90 days of Time Travel for Day 5) and the cloud region closest to you. Activate the account from the email and log in to Snowsight.

**Expected:** Snowsight opens with a trial banner showing the days and credits left.

**Record:** the account URL from the email. You need it if you lose the tab.

---

## Step 2: Run the bootstrap script (5 min)

**Do:** in Snowsight, open a SQL worksheet. Paste in the whole of `shared/snowflake/bootstrap/00_account.sql` and choose **Run All**.

**Expected (from docs):** each statement succeeds. The final `SELECT` returns one row, for example:

| ORG_NAME | ACCOUNT_NAME | ACCOUNT_IDENTIFIER |
|---|---|---|
| ABCDEFG | XY12345 | ABCDEFG-XY12345 |

**Record:** all three values. `ACCOUNT_IDENTIFIER` goes into `connections.toml` and GitHub. `ORG_NAME` and `ACCOUNT_NAME` go into Terraform (exp 04).

**Check:** `SHOW ROLES LIKE '%E%R';` lists `DEPLOYER` and `INFRA_ADMIN`. `SHOW RESOURCE MONITORS;` lists `EXP_MONITOR` with a quota of 50.

**If a statement fails:** the script is safe to re-run. If `CREATE RESOURCE MONITOR` is refused on your trial, skip the two resource-monitor lines and set a credit alert in the Snowsight Admin pages instead.

---

## Step 3: Create a key pair for your own user (5 min)

Password logins for people now require MFA, which gets in the way of CLI tools. A key pair is the standard way to connect from scripts.

**Do**

```bash
mkdir -p ~/.snowflake/keys && cd ~/.snowflake/keys
openssl genrsa 2048 | openssl pkcs8 -topk8 -inform PEM -out me.p8 -nocrypt
openssl rsa -in me.p8 -pubout -out me.pub
chmod 600 me.p8
grep -v "PUBLIC KEY" me.pub | tr -d '\n'; echo
```

The keys live in `~/.snowflake/keys`, outside the repo, so they can never be committed.

**Expected (verified behaviour of openssl):** the last command prints one long line that starts with `MIIBIjAN…`. That's your public key with the header and footer lines removed.

**Then in Snowsight:**

```sql
ALTER USER <your_username> SET RSA_PUBLIC_KEY = 'MIIBIjAN...paste...';
DESC USER <your_username>;
```

**Expected (from docs):** `DESC USER` shows `RSA_PUBLIC_KEY_FP` populated with a `SHA256:` fingerprint.

---

## Step 4: Install Snowflake CLI and add the connection (10 min)

**Do**

```bash
brew install pipx && pipx install snowflake-cli
snow --version
mkdir -p ~/.snowflake
cat >> ~/.snowflake/connections.toml <<'EOF'
[exp]
account = "ABCDEFG-XY12345"          # your ACCOUNT_IDENTIFIER
user = "YOUR_USERNAME"
authenticator = "SNOWFLAKE_JWT"
private_key_file = "~/.snowflake/keys/me.p8"
role = "DEPLOYER"
warehouse = "EXP_WH"
EOF
chmod 600 ~/.snowflake/connections.toml
snow connection test -c exp
```

**Expected (from docs):** `snow connection test` prints a table ending with `Status | OK`.

**If not:**
- **Permission warnings:** the file needs `chmod 600`.
- **`JWT token is invalid`:** the public key in Step 3 was pasted with extra characters, or into the wrong user.
- **`~` not expanded:** replace it with the full path, `/Users/<you>/.snowflake/keys/me.p8`.

---

## Step 5: Create a local env file for other tools (5 min)

dbt, schemachange and the Python scripts in later labs read `SNOWFLAKE_*` environment variables. Keep them in a gitignored file at the repo root:

```bash
cd ~/Documents/GitProjects/_DE_Projects/exp-devops-cicd
cat > .env.snowflake <<'EOF'
export SNOWFLAKE_DEFAULT_CONNECTION_NAME=exp
export SNOWFLAKE_ACCOUNT=ABCDEFG-XY12345
export SNOWFLAKE_USER=YOUR_USERNAME
export SNOWFLAKE_PRIVATE_KEY_PATH=$HOME/.snowflake/keys/me.p8
export SNOWFLAKE_ROLE=DEPLOYER
export SNOWFLAKE_WAREHOUSE=EXP_WH
EOF
git check-ignore .env.snowflake && echo "ignored: good"
```

**Expected (verified):** prints `.env.snowflake` and `ignored: good`. The repo's `.gitignore` covers `.env.*`.

From now on, start each session with `source .env.snowflake`.

---

## Step 6: Add the account to GitHub (5 min)

**Do**

```bash
gh variable set SNOWFLAKE_ACCOUNT --body "ABCDEFG-XY12345"
gh variable list
```

**Expected (from docs):** `gh variable list` shows `SNOWFLAKE_ACCOUNT`. It's a repo variable, not a secret, because the account identifier isn't a credential. Secrets come in exp 02.

---

## Done when

- [ ] `snow connection test -c exp` reports OK
- [ ] `DEPLOYER` and `INFRA_ADMIN` exist, and your user has both
- [ ] `.env.snowflake` exists and is ignored by git
- [ ] `SNOWFLAKE_ACCOUNT` is set as a GitHub repo variable

**Cost check:** Admin → Cost Management in Snowsight. After Day 0 you should have used well under 1 credit.
