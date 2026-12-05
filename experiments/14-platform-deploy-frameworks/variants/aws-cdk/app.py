"""Imperative Python that produces declarative CloudFormation, one stack per environment."""
import aws_cdk as cdk
from orders_stack import OrdersStack

app = cdk.App()
for env_name in ("dev", "prod"):
    OrdersStack(app, f"orders-{env_name}", env_name=env_name)
app.synth()
