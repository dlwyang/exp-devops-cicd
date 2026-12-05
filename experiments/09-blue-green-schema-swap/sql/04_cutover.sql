-- Atomic cutover. Run the same statement again to roll back.
ALTER SCHEMA exp_09.analytics_green SWAP WITH exp_09.analytics;
