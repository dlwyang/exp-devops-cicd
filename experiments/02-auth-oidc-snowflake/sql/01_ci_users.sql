-- exp 02: two CI identities. Run in Snowsight as ACCOUNTADMIN (USERADMIN is enough for users).
USE ROLE ACCOUNTADMIN;

-- (a) Key-pair: a stored private key in GitHub, public key here.
CREATE USER IF NOT EXISTS GHA_DEPLOYER
    TYPE = SERVICE                      -- no password, no MFA, no Snowsight login
    DEFAULT_ROLE = DEPLOYER
    DEFAULT_WAREHOUSE = EXP_WH
    RSA_PUBLIC_KEY = 'MIIB...paste gha_deployer.pub without header/footer...';
GRANT ROLE DEPLOYER TO USER GHA_DEPLOYER;

-- (b) Workload identity: nothing stored anywhere. Snowflake trusts GitHub's
--     OIDC token when its subject matches exactly. Check current syntax:
--     https://docs.snowflake.com/en/user-guide/workload-identity-federation
CREATE USER IF NOT EXISTS GHA_OIDC
    TYPE = SERVICE
    DEFAULT_ROLE = DEPLOYER
    DEFAULT_WAREHOUSE = EXP_WH
    WORKLOAD_IDENTITY = (
        TYPE = OIDC
        ISSUER = 'https://token.actions.githubusercontent.com'
        SUBJECT = 'repo:dlwyang/exp-devops-cicd:environment:prod'
    );
GRANT ROLE DEPLOYER TO USER GHA_OIDC;
