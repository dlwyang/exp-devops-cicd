"""Compute the four DORA metrics for this repo from data GitHub already holds.

Usage: python dora.py [--days 30]   (needs the gh CLI, logged in)
"""
import argparse
import json
import subprocess
import sys
from datetime import UTC, datetime, timedelta
from statistics import median


def gh(*args: str):
    """Run a gh command and parse its JSON. A missing source (e.g. a workflow that
    doesn't exist yet) counts as "no data" instead of crashing the report."""
    result = subprocess.run(["gh", *args], check=False, capture_output=True, text=True)
    if result.returncode != 0:
        print(f"warning: gh {' '.join(args[:2])} failed: {result.stderr.strip()[:120]}", file=sys.stderr)
        return []
    return json.loads(result.stdout) if result.stdout.strip() else []


def ts(value: str) -> datetime:
    return datetime.fromisoformat(value)


def hours(delta: timedelta) -> float:
    return delta.total_seconds() / 3600


def main() -> None:
    parser = argparse.ArgumentParser()
    parser.add_argument("--days", type=int, default=30)
    parser.add_argument("--workflow", default="exp08-release.yml")
    args = parser.parse_args()
    since = datetime.now(UTC) - timedelta(days=args.days)

    deployments = [
        d
        for d in gh("api", "repos/{owner}/{repo}/deployments?environment=prod&per_page=100")
        if ts(d["created_at"]) >= since
    ]

    lead_times = []
    for d in deployments:
        commit = gh("api", f"repos/{{owner}}/{{repo}}/commits/{d['sha']}")
        lead_times.append(hours(ts(d["created_at"]) - ts(commit["commit"]["committer"]["date"])))

    runs = [
        r
        for r in gh("run", "list", "--workflow", args.workflow, "--limit", "200",
                    "--json", "conclusion,createdAt")
        if ts(r["createdAt"]) >= since and r["conclusion"] in ("success", "failure")
    ]
    failures = sum(r["conclusion"] == "failure" for r in runs)

    incidents = [
        i
        for i in gh("issue", "list", "--label", "incident", "--state", "closed",
                    "--json", "createdAt,closedAt", "--limit", "200")
        if ts(i["createdAt"]) >= since
    ]
    restore = [hours(ts(i["closedAt"]) - ts(i["createdAt"])) for i in incidents]

    print(f"## DORA, last {args.days} days\n")
    print("| Metric | Value | From |")
    print("|---|---|---|")
    print(f"| Deployment frequency | {len(deployments)} prod deploys "
          f"({len(deployments) / args.days * 7:.1f}/week) | deployments API |")
    print(f"| Lead time for changes (median) | "
          f"{f'{median(lead_times):.1f} h' if lead_times else 'n/a'} | commit time to deploy |")
    print(f"| Change failure rate | "
          f"{f'{failures / len(runs):.0%} ({failures}/{len(runs)})' if runs else 'n/a'} "
          f"| {args.workflow} runs |")
    print(f"| Time to restore (median) | "
          f"{f'{median(restore):.1f} h' if restore else 'n/a'} | closed `incident` issues |")


if __name__ == "__main__":
    main()
