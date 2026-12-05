# KPI paths: repeated-query (N+1) removal

## Why
Running the KPI features with Prosopite showed the same reads repeating once per KPI, per period or per row. Over the
45 KPI feature files, repeated queries went from 12,660 to 1,454. Behaviour is meant to be unchanged; all 421
scenarios pass without any change to them.

## Example: approving 600 uploaded KPIs
1. `KpiApproveService` builds one `KpiApprover::Batch`: the 600 KPIs, and the approved rows they may overwrite, with
   entity, report and mapping. Before, each was read inside the loop.
2. Each approval still validates and saves as before. A twin that has a RAG rule is reloaded, because an earlier
   approval may have changed its status.
3. `KpiCumulateJob` reads the autofill KPIs of all affected reports once. `KpiCumulationPreload` reads the Quarter /
   YTD / Year reports and the monthly and cumulative rows once for all names. A period whose figure is unchanged is
   not read again; a row about to be written is read fresh.
4. `KpiPercentageChangeJob` preloads each KPI's entity.

## Other paths
| Path | What is read once |
|---|---|
| Compute formulas | the KPI's saved rows and the formula's inputs, for all reports |
| Workbook import | the company's reports and their KPIs, per import |
| KPI file import | portfolio company and mapping, per file |
| Mapping file import | stakeholder, existing name pairs and found parents, per file; only saved rows are added |
| Fiscal-year offset | per request or job, cleared when `EntitySetting` is saved |

## Follow-up
| Path | Change |
|---|---|
| Closing a report | its documents, signatures and stamp papers are preloaded before the report is saved |
| Folder creation | each new level reuses the loaded entity |
| Cumulation, no RAG rules | the saved row is written to without being read again |

## RAG
The dependent recompute is skipped when neither the company's mappings nor the fund's have a complete RAG rule
(`InvestorKpiMapping.rag_rules_for?`). When any rule exists, it runs exactly as before.

## Things to keep in mind
- `KpiCumulationPreload` hands out a name's rows once; a second autofill of that name reads the database.
- Preloaded data does not see edits another process makes during the same run.

## Not changed
Notifications and mailers, folder setup, workflow evaluation, security alerts, per-record validations and writes, and
the RAG lookups of funds that use RAG rules.
