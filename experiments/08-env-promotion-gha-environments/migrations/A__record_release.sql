-- Always runs: records which commit this environment received.
INSERT INTO core.release_log (release_sha, deployed_at)
SELECT
    '{{ release_sha }}' AS release_sha,
    CAST(CURRENT_TIMESTAMP() AS TIMESTAMP_NTZ) AS deployed_at;
