# Runs with no Snowflake account and no credentials: the provider is mocked.
mock_provider "snowflake" {}

variables {
  organization_name = "MOCKORG"
  account_name      = "MOCKACCT"
  user              = "MOCKUSER"
  private_key_path  = "tests/dummy.p8"
}

run "experiment_warehouses_stay_cheap" {
  command = plan

  assert {
    condition     = snowflake_warehouse.transform.warehouse_size == "XSMALL"
    error_message = "Experiment warehouses must be XSMALL"
  }

  assert {
    condition     = snowflake_warehouse.transform.auto_suspend <= 60
    error_message = "auto_suspend must be 60 seconds or less"
  }
}

run "oversized_warehouse_is_rejected" {
  command = plan

  variables {
    warehouse_size = "LARGE"
  }

  expect_failures = [var.warehouse_size]
}
