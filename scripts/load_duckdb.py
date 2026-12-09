"""Load data/raw into bronze.* in a local DuckDB file, all VARCHAR, plus _source_file
and _loaded_at. Same contract as snowflake/02_load_raw.sql.

--as-of moves the load stamps of each table so its latest file lands at that time.
Files within a table keep their order and gaps, so the DATEV re-delivery still wins.
Used to test source freshness against a load that looks recent or late.
"""

from __future__ import annotations

import argparse
import re
from datetime import UTC, datetime
from pathlib import Path

import duckdb

TABLES = {
    # bronze table: (glob, delimiter)
    "datev_journal": ("datev_journal_*.csv", ";"),
    "dc_journal": ("dc_journal*.csv", ","),
    "signed_journal": ("signed_journal*.csv", ","),
    "budget": ("budget*.csv", ","),
    "fx_rates": ("fx_rates*.csv", ","),
}
DEFAULT_LOAD_TS = "2026-01-05 06:00:00"
TS_FMT = "%Y-%m-%d %H:%M:%S"


def loaded_at(path: Path) -> str:
    """Extract date in the file name stands in for load time, so runs are reproducible."""
    m = re.search(r"(\d{4}-\d{2}-\d{2})", path.name)
    return f"{m.group(1)} 06:00:00" if m else DEFAULT_LOAD_TS


def stamps(files: list[Path], as_of: datetime | None) -> dict[Path, str]:
    """Load stamp per file, shifted so the latest one equals as_of when given."""
    base = {f: datetime.strptime(loaded_at(f), TS_FMT) for f in files}
    shift = as_of - max(base.values()) if as_of else None
    return {f: (t + shift if shift else t).strftime(TS_FMT) for f, t in base.items()}


def parse_as_of(value: str) -> datetime:
    """'now' in UTC, which is what dbt compares load stamps against, or an ISO timestamp."""
    if value == "now":
        return datetime.now(UTC).replace(tzinfo=None, microsecond=0)
    return datetime.fromisoformat(value)


def main(db: str, raw: Path, as_of: datetime | None = None) -> None:
    con = duckdb.connect(db)
    con.execute("create schema if not exists bronze")
    for table, (pattern, delim) in TABLES.items():
        files = sorted(raw.glob(pattern))
        if not files:
            raise SystemExit(f"no files for {table} ({pattern}) in {raw}")
        ts = stamps(files, as_of)
        con.execute(f"drop table if exists bronze.{table}")
        for n, f in enumerate(files):
            select = (
                f"select *, '{f.name}' as _source_file, timestamp '{ts[f]}' as _loaded_at "
                f"from read_csv('{f.as_posix()}', delim='{delim}', header=true, all_varchar=true)"
            )
            verb = f"create table bronze.{table} as" if n == 0 else f"insert into bronze.{table}"
            con.execute(f"{verb} {select}")
        rows = con.execute(f"select count(*) from bronze.{table}").fetchone()[0]
        print(f"bronze.{table:<16} {rows:>7,} rows from {len(files)} file(s)")
    con.close()


if __name__ == "__main__":
    root = Path(__file__).resolve().parent.parent
    ap = argparse.ArgumentParser()
    ap.add_argument("--db", default=str(root / "kestrel.duckdb"))
    ap.add_argument("--raw", default=str(root / "data" / "raw"))
    ap.add_argument(
        "--as-of",
        type=parse_as_of,
        help="'now' or an ISO timestamp for the latest load; default keeps the file-name dates",
    )
    a = ap.parse_args()
    main(a.db, Path(a.raw), a.as_of)
