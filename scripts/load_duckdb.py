"""Load raw extracts into the bronze schema of a local DuckDB file, exactly as delivered.

Every column lands as VARCHAR. Bronze is a faithful copy of the source plus load
metadata (_source_file, _loaded_at); parsing German decimals and dates is silver's
job, so a bad extract can always be replayed. Snowflake does the same thing with
COPY INTO in snowflake/02_load_raw.sql.

Usage: python scripts/load_duckdb.py [--db kestrel.duckdb] [--raw data/raw]
"""

from __future__ import annotations

import argparse
import re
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


def loaded_at(path: Path) -> str:
    """Extract date in the file name stands in for load time, so runs are reproducible."""
    m = re.search(r"(\d{4}-\d{2}-\d{2})", path.name)
    return f"{m.group(1)} 06:00:00" if m else DEFAULT_LOAD_TS


def main(db: str, raw: Path) -> None:
    con = duckdb.connect(db)
    con.execute("create schema if not exists bronze")
    for table, (pattern, delim) in TABLES.items():
        files = sorted(raw.glob(pattern))
        if not files:
            raise SystemExit(f"no files for {table} ({pattern}) in {raw}")
        con.execute(f"drop table if exists bronze.{table}")
        for n, f in enumerate(files):
            select = (
                f"select *, '{f.name}' as _source_file, timestamp '{loaded_at(f)}' as _loaded_at "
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
    a = ap.parse_args()
    main(a.db, Path(a.raw))
