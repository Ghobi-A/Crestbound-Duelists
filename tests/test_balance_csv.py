import csv
from math import comb

import pytest

from balance_report import ALL_CLASSES, run_report


def test_seeded_pairwise_export(tmp_path):
    first, second = tmp_path / "first.csv", tmp_path / "second.csv"
    for path in (first, second):
        run_report(3, csv_path=path, seed=42)
    assert first.read_bytes() == second.read_bytes()
    with first.open() as stream:
        rows = list(csv.DictReader(stream))
    assert len(rows) == comb(len(ALL_CLASSES), 2)
    assert all(0 <= int(row["wins_a"]) <= 3 for row in rows)
    with pytest.raises(FileExistsError):
        run_report(3, csv_path=first, seed=43)
    assert first.read_bytes() == second.read_bytes()
