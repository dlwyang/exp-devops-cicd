"""DAG integrity and policy tests. They parse the DAG files; no scheduler or database needed."""
from pathlib import Path

import pytest
from airflow.models import DagBag

DAG_FOLDER = Path(__file__).parents[1] / "dags"


@pytest.fixture(scope="session")
def dagbag() -> DagBag:
    return DagBag(dag_folder=str(DAG_FOLDER))


def test_no_import_errors(dagbag):
    assert dagbag.import_errors == {}


def test_at_least_one_dag(dagbag):
    assert dagbag.dags


def test_every_dag_has_a_real_owner_and_retries(dagbag):
    for dag_id, dag in dagbag.dags.items():
        assert dag.default_args.get("owner") not in (None, "airflow"), f"{dag_id}: set an owner"
        assert dag.default_args.get("retries", 0) >= 1, f"{dag_id}: set retries"


def test_every_dag_is_tagged_and_has_no_catchup(dagbag):
    for dag_id, dag in dagbag.dags.items():
        assert dag.tags, f"{dag_id}: add tags"
        assert not dag.catchup, f"{dag_id}: catchup must be off"
