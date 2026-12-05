"""A tiny pipeline entrypoint that proves the same image runs the same everywhere."""
import os
import platform

import requests


def main() -> None:
    print(
        f"pipeline ok | env={os.environ.get('ENV', 'local')} "
        f"| python={platform.python_version()} | requests={requests.__version__} "
        f"| uid={os.getuid()}"
    )


if __name__ == "__main__":
    main()
