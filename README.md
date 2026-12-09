# kestrel-finance-dbt

[![ci](https://github.com/LovePandey/finance-ai-portfolio-New/actions/workflows/ci.yml/badge.svg)](https://github.com/LovePandey/finance-ai-portfolio-New/actions/workflows/ci.yml)

dbt project that turns the ledgers of a fictional 9-entity group into one group P&L. Seven local charts of accounts, three export formats and four currencies go in; entity P&L, a consolidated P&L, budget vs actual and two close checks come out. Runs on DuckDB locally and in CI, and on Snowflake with the scripts in `snowflake/`.

```bash
pip install -r requirements.txt
make all     # generate extracts, load bronze, dbt build (about 10 seconds)
```

## Sources

| Entities | Currency | Local chart | Export format |
|---|---|---|---|
| DE01 (holding), DE02, AT01 | EUR | SKR04 | DATEV: semicolons, `1.234,56`, `31.12.2025`, Soll/Haben flag |
| FR01 | EUR | PCG | debit and credit columns |
| ES01 | EUR | PGC | debit and credit columns |
| RO01 | RON | OMFP 1802 | debit and credit columns |
| UK01 | GBP | UK nominal codes | signed amount |
| NL01 | EUR | RGS (alphanumeric codes) | signed amount |
| CH01 | CHF | Swiss KMU | signed amount |

Plus a budget export in EUR by group account, and monthly FX rates. Around 30,000 journal lines over 2023 to 2025; every document is a balanced double entry.

## What the models handle

- Three sign conventions normalised to one signed, debit-positive amount (`stg_*__journal`), with German numbers and dates parsed by macros that have a DuckDB and a Snowflake version.
- A December re-delivery from DATEV: 100 duplicate lines. `int_journal_lines` is incremental on `_loaded_at` and keeps the latest load per line.
- Mapping by chart rather than entity, since DE01, DE02 and AT01 share SKR04. The mapping is effective-dated: UK cloud spend moves from software to cloud tooling on 1 January 2025 without changing 2024.
- A Romanian account opened in November that nobody mapped. It goes to suspense account 9999 so totals still tie, and `audit_unmapped_accounts` lists it.
- FX at the monthly average rate for P&L and the closing rate for balance sheet lines (IAS 21).
- Holding management fees eliminated in `fct_pnl_consolidated`, and matched per subsidiary in `ic_reconciliation`.
- An enforced contract on `fct_budget_vs_actual`, which fpa-ai-toolkit and Power BI read.

A clean build passes 45 checks and ends with two warnings. Both are close findings, not data errors:

```
WARN  audit_unmapped_accounts   RO01 628300 Servicii de securitate cibernetică   €12,400 in suspense
WARN  ic_reconciliation         RO01 2025-12 expense_missing                     €6,426.63
```

## Lineage

```mermaid
flowchart LR
  subgraph bronze
    D[datev_journal] & C[dc_journal] & S[signed_journal] & B[budget] & F[fx_rates]
  end
  subgraph silver
    L[int_journal_lines] --> M[int_journal_mapped] --> E[int_journal_eur]
  end
  subgraph gold
    GL[fct_gl_monthly] --> PC[fct_pnl_consolidated]
    GL --> BVA[fct_budget_vs_actual]
    IC[ic_reconciliation]
    UA[audit_unmapped_accounts]
  end
  D & C & S --> L
  F --> E
  B --> BVA
  E --> GL & IC & UA
  BVA --> TK([fpa-ai-toolkit])
  PC & BVA --> PBI([Power BI])
```

`make docs` serves the full dbt docs; CI also uploads them as an artifact.

## Source freshness

Every bronze source is checked on `_loaded_at`: a warning when the latest load is more than 2 days old, an error after 5. Run it with `make freshness`.

The loader stamps each file with the extract date in its name so builds are reproducible, which means a plain `make all` loads data from January 2026 and freshness reports an error. To see it pass, load with current stamps:

```bash
python scripts/load_duckdb.py --as-of now
make freshness
```

`--as-of` moves each table's stamps so its latest file lands at that time, keeping the order of files within a table. CI runs `scripts/check_freshness.py`, which loads a scratch DuckDB file with the latest load 1 hour, 3 days and 6 days old and checks that freshness returns pass, warn and error.

## Tests

Two unit tests: `1.234,56` with `H` becomes `-1234.56`, and UK account 7506 maps to software on 31 December 2024 and to cloud on 1 January 2025. The singular tests are the checks a controller runs before sign-off:

| Test | Fails when |
|---|---|
| `assert_journals_balance` | a document doesn't net to zero in local currency |
| `assert_one_sided_dc_lines` | a debit/credit line has both sides filled |
| `assert_mapping_has_no_overlaps` | a local account maps to two group accounts on the same day |
| `assert_fx_rates_complete` | a currency has postings in a month with no rate |
| `assert_gold_reconciles_to_silver` | the P&L mart and the translated journal differ by a cent for any entity and month |
| `assert_bva_actuals_match_consolidated` | budget vs actual and the consolidated P&L disagree |

No `dbt_utils`; the two generic tests it would supply are in `macros/tests/generic.sql`.

## Snowflake

The scripts run on a free trial account:

1. `snowflake/01_account_setup.sql` creates four roles, three XSMALL warehouses with 60-second auto-suspend, a 20-credit monthly resource monitor and a key-pair service user for dbt.
2. Upload `data/raw/` with the Snowflake CLI and run `02_load_raw.sql`. It lands everything as VARCHAR with file name and upload time, the same as the DuckDB loader.
3. `pip install -r requirements-snowflake.txt`, set `SNOWFLAKE_ACCOUNT` and `SNOWFLAKE_PRIVATE_KEY_PATH`, then `make snowflake`.
4. `03_row_access_policy.sql` limits a DACH controller to DE01, DE02 and AT01. A dbt post-hook re-attaches the policy after each rebuild.
5. `04_cost_monitoring.sql` shows credits per warehouse per day and the slowest models by query tag.

Readers get SELECT on gold through dbt's `grants` config; silver stays with the transformer role. CI builds on DuckDB and parses the project against the Snowflake target, but doesn't connect to Snowflake.

## Notes

Bronze is all VARCHAR so a bad extract can be reloaded and parsing errors show up in silver tests rather than as failed loads. Unmapped accounts warn instead of failing because they're a close task with an owner, while an unbalanced journal fails the build because every figure after it would be wrong. Only the budget-vs-actual mart has a contract, because it's the only model other systems read.

The charts are cut down to about a dozen accounts each. There's no balance sheet consolidation beyond cash, receivables and payables, no minority interests and no CTA, and one budget version. All companies and figures are invented.

Related: [kestrel-lakehouse](https://github.com/LovePandey/coursera-test) builds the same rules on Databricks and is tested against this repo's output.
