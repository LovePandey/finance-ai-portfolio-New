"""Check that the bronze freshness thresholds fire at the right ages.

Loads bronze into a scratch DuckDB file three times, with the latest load 1 hour,
3 days and 6 days old, runs `dbt source freshness` against it and compares the
worst status with what the thresholds in models/bronze/_sources.yml should give.
"""

from __future__ import annotations

import json
import os
import subprocess
import sys
import tempfile
from datetime import UTC, datetime, timedelta
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
DBT_DIR = ROOT / "kestrel_finance"
CASES = [  # (age of latest load, expected worst status)
    (timedelta(hours=1), "pass"),
    (timedelta(days=3), "warn"),
    (timedelta(days=6), "error"),
]
RANK = {"pass": 0, "warn": 1, "error": 2, "runtime error": 3}


def worst_status(age: timedelta, tmp: Path) -> str:
    db, out = tmp / "freshness.duckdb", tmp / "sources.json"
    as_of = datetime.now(UTC).replace(tzinfo=None, microsecond=0) - age
    subprocess.run(
        [sys.executable, str(ROOT / "scripts" / "load_duckdb.py"), "--db", str(db), "--as-of", as_of.isoformat()],
        check=True,
        stdout=subprocess.DEVNULL,
    )
    env = {**os.environ, "KESTREL_DUCKDB": str(db), "DBT_PROFILES_DIR": str(DBT_DIR)}
    # exit code is 1 on error, which is one of the expected outcomes, so read sources.json instead
    subprocess.run(["dbt", "source", "freshness", "--output", str(out)], check=False, cwd=DBT_DIR, env=env, stdout=subprocess.DEVNULL)
    results = json.loads(out.read_text())["results"]
    if len(results) != 5:
        raise SystemExit(f"expected 5 bronze sources, got {len(results)}")
    return max((r["status"] for r in results), key=RANK.__getitem__)


def main() -> None:
    failed = False
    with tempfile.TemporaryDirectory() as d:
        for age, expected in CASES:
            got = worst_status(age, Path(d))
            ok = got == expected
            failed |= not ok
            print(f"{'ok  ' if ok else 'FAIL'} latest load {age} old: {got} (expected {expected})")
    sys.exit(1 if failed else 0)


if __name__ == "__main__":
    main()
