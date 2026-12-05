# No Snowflake, Databricks or AWS credentials needed.
mock_provider "snowflake" {}
mock_provider "databricks" {}
mock_provider "aws" {}

run "one_plan_across_three_platforms" {
  command = plan

  assert {
    condition     = snowflake_warehouse.orders.name == "EXP14_DEV_WH"
    error_message = "Warehouse name should include the environment"
  }

  assert {
    condition     = databricks_job.orders_daily.schedule[0].quartz_cron_expression == "0 0 6 * * ?"
    error_message = "Job should run daily at 06:00"
  }

  assert {
    condition     = startswith(aws_s3_bucket.raw.bucket, "exp14-raw-dev")
    error_message = "Bucket name should include the environment"
  }
}

run "prod_names_follow_env" {
  command = plan

  variables {
    env = "prod"
  }

  assert {
    condition     = snowflake_warehouse.orders.name == "EXP14_PROD_WH"
    error_message = "Prod warehouse name is wrong"
  }
}
