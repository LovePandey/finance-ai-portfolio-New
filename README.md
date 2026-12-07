# kestrel-finance-dbt

[![ci](https://github.com/LovePandey/finance-ai-portfolio-New/actions/workflows/ci.yml/badge.svg)](https://github.com/LovePandey/finance-ai-portfolio-New/actions/workflows/ci.yml)
![dbt](https://img.shields.io/badge/dbt-1.12-orange)
![warehouse](https://img.shields.io/badge/runs%20on-DuckDB%20%7C%20Snowflake-29B5E8)

Group finance data platform for a fictional 9-entity company: seven local charts of accounts, three ledger export formats and four currencies in; one tested group P&L out.

This is the unglamorous layer every finance AI project depends on. If the group chart of accounts mapping is wrong, the forecast is wrong, the variance commentary is wrong, and the LLM writes confident prose about the wrong numbers. So this repo treats the ledger the way a controller does: every journal must balance, every local account must map on the posting date, intercompany must reconcile, and gold must tie back to silver to the cent.

```bash
pip install -r requirements.txt
make all        # generate extracts → load bronze into DuckDB → dbt build
```

Takes about 10 seconds. No accounts or keys needed; the same models deploy to Snowflake by switching the dbt target.

## What comes in

| Entity | Country | Currency | Local chart | Arrives as |
|---|---|---|---|---|
| DE01 Holding, DE02, AT01 | DE, AT | EUR | SKR04 | DATEV: semicolons, `1.234,56`, `31.12.2025`, Soll/Haben flag |
| FR01 | FR | EUR | PCG | debit and credit columns |
| ES01 | ES | EUR | PGC | debit and credit columns |
| RO01 | RO | RON | OMFP 1802 | debit and credit columns |
| UK01 | GB | GBP | UK nominal codes | one signed amount, different column names |
| NL01 | NL | EUR | RGS reference codes (alphanumeric) | one signed amount |
| CH01 | CH | CHF | Swiss KMU | one signed amount |

Plus a budget export from the planning tool (EUR, group accounts) and monthly FX rates from treasury. About 30,000 journal lines over 36 months, every document a balanced double entry. All synthetic.

## What it deals with

These are the things that go wrong in a real group close. Each one is built into the data and handled by a model or a test:

| Problem | Where it's handled |
|---|---|
| Three ledger formats with different sign conventions | `stg_*__journal` → one signed, debit-positive shape |
| German number and date formats | `parse_german_decimal`, `parse_german_date` (dispatched per warehouse) |
| DATEV re-delivers December after a correction: 100 duplicate lines | `int_journal_lines` keeps the latest load per line; incremental on `_loaded_at` |
| Seven charts, one group CoA; DE01, DE02 and AT01 share SKR04 | mapping keyed by chart, not entity |
| Group policy change: UK cloud spend reclassified from software to cloud tooling from 2025 | effective-dated mapping (`valid_from`/`valid_to`), resolved on posting date |
| New Romanian account opened in November that nobody mapped | parked in suspense 9999 so totals still tie; `audit_unmapped_accounts` warns |
| GBP, CHF, RON | average rate for P&L, closing rate for balance sheet (IAS 21) |
| Holding charges management fees; Romania didn't book December's | IC eliminated in `fct_pnl_consolidated`; `ic_reconciliation` flags the break |
| Downstream apps break when someone renames a column | `fct_budget_vs_actual` has an enforced contract |

A clean build ends with exactly two warnings, and both are real close findings:

```
WARN  audit_unmapped_accounts   RO01 628300 Servicii de securitate cibernetică   €12,400 in suspense
WARN  ic_reconciliation         RO01 2025-12 expense_missing                     €6,426.63
```

That's the intended behaviour. Warnings are for things finance must act on before sign-off; errors are for things that make the numbers untrustworthy.

## Lineage

```mermaid
flowchart LR
  subgraph bronze["bronze (VARCHAR, as delivered)"]
    D[datev_journal]
    C[dc_journal]
    S[signed_journal]
    B[budget]
    F[fx_rates]
  end
  subgraph ref["reference (seeds)"]
    E[entities]
    G[group_accounts]
    M[coa_mapping<br/>effective-dated]
  end
  subgraph silver
    SD[stg_datev__journal] & SC[stg_dc__journal] & SS[stg_signed__journal] --> L[int_journal_lines<br/>incremental, dedup]
    L --> JM[int_journal_mapped] --> JE[int_journal_eur]
    SB[stg_planning__budget]
    SF[stg_treasury__fx_rates]
  end
  subgraph gold
    GL[fct_gl_monthly]
    PC[fct_pnl_consolidated]
    BVA[fct_budget_vs_actual<br/>contract]
    IC[ic_reconciliation]
    UA[audit_unmapped_accounts]
  end
  D --> SD
  C --> SC
  S --> SS
  B --> SB
  F --> SF --> JE
  E & M --> JM
  G --> JE
  JE --> GL --> PC & BVA
  SB --> BVA
  JE --> IC & UA
  BVA --> TK([fpa-ai-toolkit])
  PC & BVA --> PBI([Power BI])
```

Full column-level docs: `make docs`, or download the `dbt-docs` artifact from any CI run.

## Tests

49 nodes per build: 2 unit tests, 27 data tests, 9 tables, 5 views, 1 incremental model, 3 seeds, 2 exposures.

**Unit tests** pin down the logic that's easiest to get subtly wrong: `1.234,56` with `H` must become `-1234.56`, and UK 7506 must map to software on 31 December 2024 and to cloud on 1 January 2025.

**Singular tests** are the controller's checklist, written as SQL:

| Test | Fails when |
|---|---|
| `assert_journals_balance` | any document doesn't net to zero in local currency |
| `assert_one_sided_dc_lines` | a debit/credit line has both sides filled |
| `assert_mapping_has_no_overlaps` | a local account maps to two group accounts on the same day |
| `assert_fx_rates_complete` | a currency has postings in a month with no rate |
| `assert_gold_reconciles_to_silver` | the P&L mart differs from the translated journal by a single cent, per entity and month |
| `assert_bva_actuals_match_consolidated` | management BvA and the consolidated P&L disagree |

No `dbt_utils` dependency; the two generic tests it would have provided are ten lines in `macros/tests/generic.sql`.

## Running on Snowflake

Everything in `snowflake/` runs on a [free trial account](https://signup.snowflake.com).

1. `snowflake/01_account_setup.sql`: four roles with one job each, three XSMALL warehouses with 60-second auto-suspend, a 20-credit monthly resource monitor, and a key-pair service user for dbt.
2. Upload `data/raw/` to the stage with the Snowflake CLI, then `snowflake/02_load_raw.sql`. COPY INTO lands everything as VARCHAR with file name and upload time, matching the DuckDB loader exactly.
3. `pip install -r requirements-snowflake.txt`, set `SNOWFLAKE_ACCOUNT` and `SNOWFLAKE_PRIVATE_KEY_PATH`, then `make snowflake`.
4. `snowflake/03_row_access_policy.sql`: a DACH controller sees DE01, DE02 and AT01 only. dbt re-attaches the policy after every rebuild through a post-hook, so a full refresh can't silently drop it.
5. `snowflake/04_cost_monitoring.sql`: credits per warehouse per day and the slowest dbt models, using the query tag dbt sets.

Readers get SELECT on gold through dbt's `grants` config and nothing else. Silver stays private to the transformer role.

CI runs every model and test on DuckDB, and parses the project against the Snowflake target to check configs, grants and hooks. It doesn't connect to Snowflake.

## Design decisions

| Decision | Why | Cost |
|---|---|---|
| Bronze is all VARCHAR | A bad extract can be replayed; parsing errors surface in silver tests, not as failed loads at 6am | Types are enforced one layer later |
| Map by chart, not by entity | Three entities share SKR04; one mapping change fixes all three | Needs an entity → chart master |
| Effective-dated mapping instead of overwriting | Reclassifications don't rewrite history; last year's P&L stays as reported | Every join is a range join |
| Unmapped goes to suspense, not dropped or failed | Totals tie to the ledger; finance sees the gap and the amount | A warning can be ignored; it needs an owner in the close calendar |
| Warn on IC breaks, error on unbalanced journals | A missing IC booking is a close task; an unbalanced journal means the data is broken | Two severities to explain to the team |
| Contract on the BvA mart only | That's the interface other systems depend on | Internal models can still change shape freely |
| One codebase for DuckDB and Snowflake | Fast local and CI runs, no cloud cost for development | Two macros need per-warehouse versions; Snowflake-only features sit behind `target.type` |

## What's simplified

The local charts follow each standard's numbering logic but use a dozen accounts each, not hundreds. There's no balance sheet consolidation beyond the cash, receivables and payables that the journals touch, no minority interests and no CTA. The budget is a single version. All companies, people and figures are invented.

## Related

[kestrel-lakehouse](https://github.com/LovePandey/coursera-test) implements the same rules on Databricks (Lakeflow, Unity Catalog, metric views, Genie) in PySpark. Its test suite checks budget and actual for every entity, year and P&L line against this repo's mart, and they agree to the cent.

[fpa-ai-toolkit](https://github.com/LovePandey/finance-ai-portfolio) reads `fct_budget_vs_actual` directly: variance analysis, GL anomaly detection and grounded LLM commentary on top of this layer. Run against this mart, its anomaly detector ranks the four planted ledger problems as the top four signals.

---

Built by [Love Pandey](https://github.com/LovePandey). MIT licence.
