"""The same pipeline as assets: you declare what data should exist, not which tasks run."""
import dagster as dg


@dg.asset
def raw_orders() -> list[dict]:
    return [
        {"order_id": 1, "status": "completed", "amount": 100},
        {"order_id": 2, "status": "refunded", "amount": 40},
    ]


@dg.asset
def daily_revenue(raw_orders: list[dict]) -> float:
    return float(sum(o["amount"] for o in raw_orders if o["status"] == "completed"))


daily_job = dg.define_asset_job("daily_job", selection=[raw_orders, daily_revenue])

defs = dg.Definitions(
    assets=[raw_orders, daily_revenue],
    schedules=[dg.ScheduleDefinition(job=daily_job, cron_schedule="0 6 * * *")],
)
