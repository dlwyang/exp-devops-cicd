"""Lambda handler: in a real pipeline this would read raw files and write curated ones."""
import os


def handler(event, context):
    print(f"transform ran in {os.environ['ENV']} against bucket {os.environ['BUCKET']}")
    return {"status": "ok"}
