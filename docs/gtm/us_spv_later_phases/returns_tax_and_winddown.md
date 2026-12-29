# US SPVs, later phases: returns, tax documents, yearly compliance, wind-down

**As of:** 2026-12-29 · Branch `spv_phase0` (includes uncommitted work) · Found by reading code; nothing was run.
Parent document: [`../us_spv.md`](../us_spv.md). Paths below start at `app/packs/` unless they begin with `db/`, `docs/` or `lib/`.

**Short answer:** an SPV is a `Fund` with `vehicle_type = "spv"` (`funds/spv/models/concerns/spv_fund.rb:19-26`), so it gets the fund's money and record-keeping features. Nothing in distributions, statements or documents checks for an SPV, so nothing is hidden. What is missing is the carry calculation, in-kind payouts, tax delivery, yearly tax and state tasks, and any way to close a vehicle.

## The picture

```mermaid
flowchart LR
  X[Exit<br/>shares sold] --> W{{Waterfall and carry<br/>MISSING}}
  W -.worked out in a spreadsheet.-> D[Distribution<br/>covered]
  D --> P[ACH file and notice<br/>covered]
  D --> S[Capital account statement<br/>covered, needs US template]
  S --> K{{K-1 delivery and tax data<br/>MISSING}}
  K --> Y{{Yearly tax and state tasks<br/>mostly MISSING}}
  Y --> C{{Wind-down and closed state<br/>MISSING}}
  X -.shares handed to investors.-> I{{In-kind<br/>MISSING}}
```

## Terms

| Term | Meaning |
|---|---|
| Waterfall | The order exit money is paid out: investors' money back first, then profit is split |
| Carry | The manager's share of profit, for example 20% |
| Hurdle | A minimum return investors get before carry starts |
| In-kind distribution | Handing investors the shares themselves instead of cash |
| Form 1065 | The yearly US tax return of the SPV (taxed as a partnership) |
| Schedule K-1 | Each investor's share of that return, needed for their own taxes |
| Capital account | Running record of one investor's money in, share of results, and money out |
| Book and tax basis | The accounting view and the tax view of the same figures. They can differ |
| Withholding | Tax kept back from a payment and sent to the government |
| TDS | India's "tax deducted at source", a form of withholding |
| Wind-down | Paying out everything and formally ending the SPV |

**Size:** S = small, M = medium, L = large. Relative, not time estimates.

## 1. Distributions

| Capability | Status | Where it is today | What is needed | Size |
|---|---|---|---|---|
| Cash distribution split between investors, with approval | Covered | Split by commitment % or investable capital %, or uploaded per investor: `funds/capital_distributions/models/capital_distribution.rb:134-153`, `:220` | Nothing | - |
| Deductions (tax, expense, reinvestment) | Covered | Fee lines add up ledger entries per investor: `funds/capital_distribution_payments/models/concern/capital_distribution_fees.rb:49-126` | The amounts must already be in the ledger | - |
| Bank payment file and notices | Covered | US ACH (NACHA) file for USD vehicles: `funds/payout_files/services/nacha_file_writer.rb`, `views/payout_file_formats/edit.html.erb:2` | Nothing | - |
| Waterfall (return of money, then profit split, optional hurdle) | Missing | No calculator. A `carry_cents` column exists (`db/schema.rb:1239`) and is only output as JSON and filtered on; no code was found that fills it | Deal-by-deal calculator that stores each step per investor | L |
| Carry taken out of a payout | Partly | A carry amount can be entered as ledger entries and kept back as an "Expense" line (`capital_distribution_fees.rb:111-116`) | Calculate it, show it as carry, not expense, and record what is owed to the manager (the payout file only pays investors) | M |
| Carry rate and estimated carry in returns | Partly | Rate is copied to the unit class (`funds/spv/services/spv_factory.rb:82-86`). Net IRR uses an "Estimated Carry" entry that a formula must produce (`docs/user_guides/carry_computations_user_guide.md`) | SPV factory copies no formulas, so each SPV needs one set up. Ship a standard one | M |
| Management and setup fees | Partly | Rates are copied to the unit class (same lines). Charging them needs a call fee or formula; the factory creates neither (it copies only document templates, `spv_factory.rb:92-99`) | Fee presets (upfront, multi-year, waived) that create the call fee by themselves; expense reserve | M |
| In-kind distribution | Missing | A distribution holds money only. A share *sale* can be linked to it (`capital_distributions/views/capital_distributions/_form.html.erb:296`) | Record shares per investor, value at transfer date, reduce the SPV's holding, carry in shares or cash | L |
| Withholding on foreign investors | Missing | W-8 is collected (`db/schema.rb:4527`), but no rate is derived from it. Withholding happens only if someone enters "Tax" entries | Rate from tax form and treaty country, withheld amount, feed for Forms 8804/8805 and 1042-S. Preparer decides the rules | M |

## 2. Investor tax documents, capital accounts and statements

| Capability | Status | Where it is today | What is needed | Size |
|---|---|---|---|---|
| Ledger per investor (book capital account) | Covered | `funds/capital_commitments/models/account_entry.rb`; financial statements default to a January year (`db/schema.rb:3063`) | Nothing for book figures | - |
| Capital account statement | Partly | Generated per commitment from a Word template (`funds/capital_commitments/services/soa_generator.rb:20-35`) | A US template. The SPV factory copies statement templates only if the SPV template has a source fund (`spv_factory.rb:92-97`) | S |
| Tax-basis capital account (what a K-1 reports) | Missing | Only book figures | Leave to the preparer; store what they send | - |
| Investor tax ID and W-9 / W-8 | Covered | `core/investor_eligibility/models/concerns/us_tax_identity.rb`, `db/schema.rb:4527` | Nothing | - |
| Data export for the tax preparer | Missing | General spreadsheet exports only | One file per SPV and year: contributions, distributions, income, expenses, TIN, form type, share of ownership, share issue date (for the small-business stock tax break, QSBS) | M |
| Form 1065 preparation and filing | Missing (by design) | Not built; `docs/gtm/us_spv.md` section 8 leaves it to the preparer | Store the filed copy and its date | S |
| K-1 delivery | Missing | Files can be uploaded into folders, including in bulk from a zip (`core/documents/services/import_documents.rb:68-90`), but nothing matches a file to an investor or records who downloaded it for tax purposes. Plan only: `docs/gtm/us_gtm/tax_center.md` | Bulk upload, match on account number, preview, publish, download log, corrected version | M |

## 3. Annual compliance

| Capability | Status | Where it is today | What is needed | Size |
|---|---|---|---|---|
| Form D yearly amendment and state renewals | Covered | `funds/spv_filings/services/spv_filing_sync.rb:83-91`; nightly job `spv_filings/jobs/spv_filing_nightly_job.rb` | Nothing | - |
| Expiring accreditation and W-8, investor limits | Covered | `core/investor_eligibility/jobs/spv_compliance_nightly_job.rb` | Tag someone "Compliance", or nobody is told (`:33-35`) | - |
| Tax deadlines (1065, K-1, state returns, 8804, 1042) | Missing | Filing types are Form D and state notices only (`funds/spv_filings/models/spv_filing.rb:7`) | Yearly tasks created with the SPV | S |
| Delaware annual tax, registered agent renewal | Missing | Manual tasks only | Same yearly tasks, per formation state | S |
| Compliance rule packs | Partly | The engine is general and a firm can write its own pack, but the supplied packs are SEBI and IFSCA (India) (`db/seeds/compliance/`). A pack with no currency or year type is treated as INR and April-March (`funds/compliance/models/compliance_pack_version.rb:67-73`) | A US SPV pack that states USD and a calendar year; check the validator and screens accept that year type | M |
| Annual investor update | Covered | Portal, documents, company KPI collection | A US template | S |

## 4. Winding down and closing

| Capability | Status | Where it is today | What is needed | Size |
|---|---|---|---|---|
| Final distribution | Partly | An ordinary distribution | Nothing marks it final; reserve not tracked | S |
| Wind-down checklist | Missing | General tasks only | Checklist: payout done, reserve settled, final statements, final K-1, certificate of cancellation, bank account closed | M |
| Closed state (read-only) | Missing | `funds` has no status or closed date (`db/schema.rb:3711-3786`) | Status on the fund; block new calls and commitments; stop reminders; hide from active lists; investors keep documents | M |
| Stopping Form D follow-ups | Covered | Marking the offering closed stops new amendments and renewals (`spv_filing_sync.rb:43`, `:135`) | Include this step in the checklist | - |
| Stopping other reminders | Missing | The eligibility and limit job runs for every US SPV, open or not (`spv_compliance_nightly_job.rb:16`) | Skip closed SPVs | S |
| Removing the vehicle | Not an option | Deleting a fund is limited to support staff (`funds/funds/policies/fund_policy.rb:182-184`) and would remove records that must be kept | Use a closed state instead | - |

## 5. India habits that would show up in the US

| What | Where | Effect | Size |
|---|---|---|---|
| "TDS" in an assistant preview note | `funds/capital_distributions/services/distribution_review/preview.rb:104` | A US user reads "such as TDS" | S |
| Day-first dates in two places | `funds/capital_commitments/services/soa_generator.rb:34`, `services/template_transformation_driver.rb:52` | "29 December 2026" on a US statement name or document. The main helper does follow the US site setting (`core/documents/helpers/document_generator_base.rb:11-13`) | S |
| INR and April defaults in compliance | `compliance_pack_version.rb:67-73` | A US pack that omits them shows rupees | S |
| SEBI report menu | `funds/funds/views/funds/show.html.erb:102` | Not a problem: shown only to SEBI firms | - |
| Automatic TDS | None found | Nothing is withheld by itself, so no wrong Indian tax is applied | - |

## Suggested order

| Order | Item | Why first |
|---|---|---|
| 1 | K-1 delivery and tax data export | Due every spring, from the first year |
| 2 | Yearly tax and state tasks | Small, and uses existing tasks |
| 3 | Waterfall, carry and fee presets | Needed at exit; until then payouts can be uploaded from a spreadsheet |
| 4 | Closed state and wind-down checklist | Needed after the first exit |
| 5 | Withholding, in-kind | Build when a client has a foreign investor with US income, or a share payout |

## Limits of this review

- "Missing" means searches found nothing; no screen or job was run.
- Tax form numbers and rules need a US tax preparer to confirm.
