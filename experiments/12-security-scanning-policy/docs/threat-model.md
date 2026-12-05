# CI threat model (fill in during exp 12)

| Threat | Example in this repo | Control | Proven by |
|---|---|---|---|
| Secret committed to Git | AWS key in a config file | pre-commit gitleaks, push protection, CI gitleaks | exp 00, exp 12 step 2 |
| Long-lived CI credential stolen | `SNOWFLAKE_PRIVATE_KEY` | OIDC for prod, environment-scoped secrets | exp 02 |
| Compromised third-party action | a moved `@v4` tag | pin actions by commit SHA, Dependabot bumps | exp 12 step 4 |
| Over-privileged `GITHUB_TOKEN` | write access by default | `permissions: {}` + per-job grants | exp 12 step 5 |
| Untrusted PR code with secrets | `pull_request_target` + checkout of PR head | never check out PR code in `pull_request_target` | exp 12 step 7 (paper) |
| Vulnerable dependency | urllib3 2.2.3 | Trivy gate on fixable HIGH/CRITICAL | exp 10, exp 12 step 3 |
| Insecure infrastructure | public S3 bucket | Checkov (report), review | exp 12 step 3 |
