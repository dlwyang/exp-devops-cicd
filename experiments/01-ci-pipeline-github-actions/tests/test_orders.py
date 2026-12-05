from orders import net_revenue


def test_counts_completed_orders():
    orders = [{"amount": 100, "status": "completed"}, {"amount": 50, "status": "completed"}]
    assert net_revenue(orders) == 150


def test_ignores_refunds_and_cancellations():
    orders = [
        {"amount": 100, "status": "completed"},
        {"amount": 40, "status": "refunded"},
        {"amount": 25, "status": "cancelled"},
    ]
    assert net_revenue(orders) == 100


def test_empty_input_is_zero():
    assert net_revenue([]) == 0
