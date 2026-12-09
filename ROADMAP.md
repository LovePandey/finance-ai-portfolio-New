# Roadmap

Worked top to bottom, one item per pull request. Tick the box in the same PR that does the work.

- [x] **Source freshness.** Add `freshness` to the bronze sources on `_loaded_at` (warn after 2 days, error after 5) and a `make freshness` target. Done when `dbt source freshness` runs in CI and the README mentions it.
- [ ] **Mapping history as a snapshot.** Add a dbt snapshot (check strategy) over `coa_mapping` so every mapping change is kept with dbt_valid_from/to. Done when a test changes the seed, re-runs the snapshot and finds two versions.
- [ ] **Balance sheet mart.** `fct_balance_sheet` per entity and month at the closing rate, with retained earnings from cumulative P&L, and a singular test that assets equal liabilities plus equity per entity and month.
- [ ] **Forecast version.** Add a second plan version (`forecast`) to the budget extract and a `version` column to `fct_budget_vs_actual`, keeping the contract. Done when budget and forecast can be compared side by side and existing tests pass.
