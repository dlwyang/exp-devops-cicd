"""Order transformations checked by the exp01 CI pipeline."""


def net_revenue(orders: list[dict]) -> float:
    """Sum the amount of completed orders, ignoring refunds and cancellations."""
    return sum(order["amount"] for order in orders if order["status"] == "completed")
