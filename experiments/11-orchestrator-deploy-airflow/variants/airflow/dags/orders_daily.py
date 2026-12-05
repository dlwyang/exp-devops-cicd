"""Daily orders pipeline. The DAG that the CI tests in ../tests check."""
from datetime import datetime

from airflow.sdk import dag, task


@dag(
    dag_id="orders_daily",
    schedule="0 6 * * *",
    start_date=datetime(2026, 12, 1),
    catchup=False,
    default_args={"owner": "data-platform", "retries": 2},
    tags=["exp11", "orders"],
)
def orders_daily():
    @task
    def extract() -> int:
        return 5000

    @task
    def transform(row_count: int) -> int:
        return row_count

    transform(extract())


orders_daily()
