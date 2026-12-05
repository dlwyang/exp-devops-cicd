"""Asset tests: materialise the graph in memory and check the result."""
import dagster as dg

from orders_assets.assets import daily_revenue, defs, raw_orders


def test_definitions_load():
    assert defs.resolve_job_def("daily_job") is not None


def test_daily_revenue_counts_completed_only():
    result = dg.materialize([raw_orders, daily_revenue])
    assert result.success
    assert result.output_for_node("daily_revenue") == 100
