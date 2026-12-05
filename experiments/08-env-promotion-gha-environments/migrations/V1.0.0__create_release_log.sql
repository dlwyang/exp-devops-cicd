CREATE SCHEMA IF NOT EXISTS core;

CREATE TABLE IF NOT EXISTS core.release_log (
    release_sha VARCHAR,
    deployed_at TIMESTAMP_NTZ
);
