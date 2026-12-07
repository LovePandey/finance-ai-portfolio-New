# make all      generate extracts, load bronze into DuckDB, dbt build
# make snowflake  dbt build against Snowflake (after snowflake/01 and 02 have run)
export DBT_PROFILES_DIR := $(CURDIR)/kestrel_finance

.PHONY: all data load build docs snowflake clean

all: data load build

data:
	python scripts/generate_data.py

load:
	python scripts/load_duckdb.py

build:
	cd kestrel_finance && dbt build

docs:
	cd kestrel_finance && dbt docs generate && dbt docs serve

snowflake:
	cd kestrel_finance && dbt build --target snowflake

clean:
	rm -rf kestrel.duckdb data/raw kestrel_finance/target kestrel_finance/logs
