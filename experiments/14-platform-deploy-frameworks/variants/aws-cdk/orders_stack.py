"""The exp 14 workload on AWS: landing bucket, transform Lambda, daily schedule."""
from aws_cdk import Duration, RemovalPolicy, Stack
from aws_cdk import aws_events as events
from aws_cdk import aws_events_targets as targets
from aws_cdk import aws_lambda as lambda_
from aws_cdk import aws_s3 as s3
from constructs import Construct


class OrdersStack(Stack):
    def __init__(self, scope: Construct, construct_id: str, *, env_name: str, **kwargs) -> None:
        super().__init__(scope, construct_id, **kwargs)

        bucket = s3.Bucket(
            self,
            "Raw",
            removal_policy=RemovalPolicy.DESTROY,  # lab only: lets `cdk destroy` clean up
            auto_delete_objects=True,
        )

        fn = lambda_.Function(
            self,
            "Transform",
            runtime=lambda_.Runtime.PYTHON_3_12,
            handler="transform.handler",
            code=lambda_.Code.from_asset("lambda"),  # the code ships with the infrastructure
            environment={"BUCKET": bucket.bucket_name, "ENV": env_name},
            timeout=Duration.minutes(5),
        )
        bucket.grant_read_write(fn)  # CDK writes the IAM policy for you

        events.Rule(
            self,
            "Daily",
            schedule=events.Schedule.cron(hour="6", minute="0"),
            targets=[targets.LambdaFunction(fn)],
        )
