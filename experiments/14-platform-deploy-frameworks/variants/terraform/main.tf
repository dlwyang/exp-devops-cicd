# One root module, three platforms. Tested with mock providers only (see tests/).
terraform {
  required_version = ">= 1.7"
  required_providers {
    snowflake  = { source = "snowflakedb/snowflake", version = "~> 2.24" }
    databricks = { source = "databricks/databricks", version = "~> 1.146" }
    aws        = { source = "hashicorp/aws", version = "~> 6.75" }
  }
}

variable "env" {
  type    = string
  default = "dev"
}

# Snowflake: the platform layer Terraform is good at
resource "snowflake_warehouse" "orders" {
  name           = "EXP14_${upper(var.env)}_WH"
  warehouse_size = "XSMALL"
  auto_suspend   = 60
}

# Databricks: a job that runs a notebook daily. Note what is missing: the notebook
# itself. Terraform can point at code, but shipping the code is someone else's job.
resource "databricks_job" "orders_daily" {
  name = "exp14_orders_daily_${var.env}"

  schedule {
    quartz_cron_expression = "0 0 6 * * ?"
    timezone_id            = "UTC"
  }

  task {
    task_key = "transform"
    notebook_task {
      notebook_path = "/Workspace/Shared/exp14/transform"
    }
  }
}

# AWS: the landing bucket
resource "aws_s3_bucket" "raw" {
  bucket = "exp14-raw-${var.env}-change-me"
}
