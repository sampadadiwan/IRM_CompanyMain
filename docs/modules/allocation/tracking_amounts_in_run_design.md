# Tracking amounts in an allocation run: design

**Date:** 26/12/2026 · **Status:** approved 26/12/2026, built with the flag off, not deployed · **Follows:** PR #2095 (feeder entries)

**Contents:** [1. The idea](#1-the-idea) · [2. Key concepts](#2-key-concepts) · [3. What goes wrong today](#3-what-goes-wrong-today) · [4. The design](#4-the-design) · [5. Decisions](#5-decisions) · [6. Worked examples](#6-worked-examples) · [7. Rollout](#7-rollout) · [8. Reference](#8-reference) · [9. Questions for you](#9-questions-for-you)

---

## 1. The idea

An allocation run writes each entry in the fund's own currency. The same amount in the second ("tracking") currency
is filled in later, by a nightly job. Some formulas add up those tracking amounts **during** the run, before the job has run.

**Three changes fix this, in this order:**

1. The run works out each entry's tracking amount as it writes the entry.
2. The tracking totals stop adding their own history again on every run.
3. The wrong figures already stored are repaired.

```mermaid
flowchart LR
  A["① Run writes<br/>the entry"] --> B["② Tracking amount<br/>filled in at once"]
  B --> C["③ Totals add<br/>this period only"]
  C --> D["④ Correct<br/>tracking totals"]
  E["⑤ Repair of<br/>stored figures"] --> C
  style B fill:#d1e7dd,stroke:#198754
  style C fill:#d1e7dd,stroke:#198754
  style E fill:#d1e7dd,stroke:#198754
```

Green boxes are new.

**One example, used throughout:** fund 319 (INR, tracked in USD), folio 13905, total *Exit Cost tracking* at 30/09/2026.

| | USD |
|---|---|
| Stored today | 140,715,024.57 |
| What its entries add up to at the right rates | 9,599,507.62 |
| Overstated by | 14.7 times |

---

## 2. Key concepts

| Concept | Meaning | Example | Stored in |
|---|---|---|---|
| Main amount | The entry's amount in the fund's currency | ₹10,670,958.20 | `account_entries.amount_cents` |
| Tracking amount | The same amount in the fund's tracking currency, at the rate on or before the entry's date | US$111,024.17 | `account_entries.tracking_amount_cents` |
| Currency job | `TrackingCurrencyJob`, nightly at 00:30. Fills tracking amounts that are 0 and leaves the rest alone | – | – |
| Split entry | A fund-level entry divided across folios by an `AllocateAccountEntry…` formula | Exit Cost, one row per folio | `account_entries` |
| Copied amount | A split entry that still carries the **whole fund's** tracking amount | US$1,249,843.99 on the row above | `tracking_amount_cents` |
| Tracking total | A formula that adds up tracking amounts and stores the answer as its own **main amount** | *Exit Cost tracking* | `amount_cents` |
| Carry-forward | The total's own value from the previous run, added to the new sum | US$125,308,012.42 at 21/09/2026 | previous entry |

---

## 3. What goes wrong today

| # | Cause | Where | Effect on the example |
|---|---|---|---|
| P1 | **Copied amounts.** A split entry keeps the whole fund's tracking amount. The job skips it because it is not 0 | `AllocateEntry` | 14/07/2026: stored US$2,334,960.07, right US$207,415.49. 30/09/2026: stored US$3,679,959.95 on entries whose main amount is **0** |
| P2 | **Empty amounts.** Every other entry of the current run has tracking amount 0 while the run is on, so totals miss the period | `CreateAccountEntry`, filled only by the job | *Portfolio FMV tracking* is stored as 0; its 84 entries add up to US$26,320,687.12 |
| P3 | **History added again.** Totals add all entries since inception **and** their own previous value | 6 formulas each on 316 and 319, 5 on 318 | The total grows with the number of runs |

**P3 is the largest.** Between 21/09/2026 and 30/09/2026 the entries' correct total did not move. The stored total rose by US$15.4M,
because the whole history was added once more:

| Exit Cost tracking, folio 13905 | USD |
|---|---|
| Previous stored value (21/09/2026) | 125,308,012.42 |
| Plus all entries since inception, copied amounts included | 15,407,012.15 |
| Stored at 30/09/2026 | **140,715,024.57** |

P3 is already described in [incremental_allocation_history.md](incremental_allocation_history.md), section 6. A tool that rewrites these formulas exists, but it also moves the whole fund onto incremental since-inception totals (D4).

**Entries with a wrong tracking amount, in the latest run of each fund**

| Fund | 316 | 319 | 320 | 321 |
|---|---|---|---|---|
| Wrong entries | 126 | 90 | 6,327 | 3,327 |
| Copied by | Split | Split | Master to feeder | Master to feeder; 24 by split |

PR #2095 stops the master-to-feeder copies for new runs. The split copies remain.

### Fund 318: this reaches a main-currency figure and the NAV

On 316 and 319 the damage stays inside figures labelled "tracking". On 318 (USD, tracked in INR) it does not:

```mermaid
flowchart LR
  A["Tracking totals<br/>(INR)"] --> B["Net Current Assets<br/>tracking, in USD"]
  B --> C["Forex gain loss<br/>(USD)"]
  C --> D["Since Inception<br/>Forex Gain Loss"]
  D --> E["Net Operating<br/>Income Expense"]
  D --> F["Net Current<br/>Assets Master"]
  E --> G["Ending NAV"]
  style C fill:#f8d7da,stroke:#dc3545
  style G fill:#f8d7da,stroke:#dc3545
```

Totals of the 36 folios, in USD, from the production copy (latest run in it: 15/12/2026):

| Run ending | Forex gain loss | Since Inception Forex Gain Loss | Net Current Assets Master |
|---|---|---|---|
| 30/09/2026 | – | 782,112.64 | 326,184.96 |
| 31/10/2026 | -52,267,791.43 | -51,485,678.79 | 52,593,976.39 |
| 06/11/2026 | -96,210,557.54 | -147,696,236.33 | 277,824,333.00 |
| 12/11/2026 | -91,569,438.54 | -239,265,674.88 | 242,476,159.61 |

- *Forex gain loss* first ran for 31/10/2026.
- **Not measured:** the right forex figure, and the net effect on *Ending NAV*. Forex enters NAV through operating income and may also enter
  through the master fund's value, so part of it could cancel out. Step 2 of the rollout measures it.
- **A second fault, likely:** *Forex gain loss* is the difference between two **balances**, yet *Since Inception Forex Gain Loss* adds it up run
  after run as if it were a movement. Correct tracking totals would not fix that. It needs a decision from fund accounting (Q2).

**Why not just reset split entries to 0, as #2095 did for feeders?**

- It removes the copied amounts (P1), and for the 30/09/2026 run that is an improvement: those entries should be 0.
- In a period with real split amounts, such as July 2026, the totals would miss them during the run (P2).
- It does nothing about P3.

---

## 4. The design

### 4.1 The same picture with real names

```mermaid
flowchart TD
  F["Formula runs<br/>CreateAccountEntry"] --> R["Rows ready to save"]
  U["Roll-ups<br/>CumulateAccountEntries"] --> R
  R --> T["TrackingAmounts<br/>(new)"]
  X["FxRateResolver"] --> T
  T --> S["Scratch SQLite<br/>insert_all"]
  S --> Q["Later formulas read<br/>tracking amounts"]
  S --> M["MySQL<br/>account_entries"]
  M --> J["TrackingCurrencyJob<br/>fills only 0s"]
  style T fill:#d1e7dd,stroke:#198754
```

| Part | New or changed | What it does |
|---|---|---|
| `TrackingAmounts` | New, one per run | Sets the tracking amount on every row just before it is saved. Looks up each date's rate once |
| `BulkInsertData`, `CumulateAccountEntries`, `RollupAsFundAccountEntry` | Changed | Pass rows through `TrackingAmounts` at the four places that save entries into the scratch database |
| Tracking total formulas | Changed, data only | Add this period's entries to the carry-forward, no longer all history |
| `IncrementalMigration` | Changed | Gains the tracking-only option (D4) |
| Repair rake task | New | Corrects copied amounts already stored |
| `TrackingCurrencyJob` | Unchanged | Still fills anything left at 0 |

**When any of this applies.** One check, `TrackingAmounts.applicable?`, decides it for the run, the repair and the totals fix:

- **Tracking Currency** is turned on for the entity (`enable_tracking_currency`), **and**
- the fund has a tracking currency different from its own currency.

If either is missing, the run behaves exactly as before and both rake tasks refuse to change anything.

### 4.2 The rule for one row

| Row | Tracking amount |
|---|---|
| Tracking currency does not apply to the fund (above) | Left as it is today |
| Name contains "Percentage" | Equal to the main amount |
| Any other row | Main amount × rate, rounded to 2 decimals of a cent |
| No accepted rate on or before the date | 0, plus one warning on the run. The job fills it once a rate exists |

- This is the currency job's own rule, using the same `Fund#tracking_exchange_rate`, so both give the same answer.
- It **overwrites** whatever the row carried, so a copied amount cannot survive by any path.
- Uploaded entries never pass through here. Their tracking amounts are not touched.

### 4.3 What each step fixes

Order matters: with step 2 alone, the totals would skip each period's own entries for good, because nothing adds them later.

| Folio 13905, 30/09/2026 | Exit Cost tracking | Portfolio FMV tracking |
|---|---|---|
| Today | US$140.7M | 0 |
| Step 1 only: tracking amounts in the run | Still far too high (P3) | **US$26.3M** |
| Steps 1 to 3 | **US$9.6M** | **US$26.3M** |

---

## 5. Decisions

| # | Problem | Decision | Why | Not chosen |
|---|---|---|---|---|
| D1 | Where to work out the amount | Just before rows are inserted | Every generated row passes one of four saves, so no copying path can be missed | In each formula type: six places to keep right |
| D2 | Which rate | The job's own lookup, on the live fund | Same accepted sources, same answer as today | The scratch copy of rates: a second lookup path |
| D3 | A missing rate | Save 0, warn, carry on | A tracking currency gap should not stop a run in the main currency | Fail the run |
| D4 | The formulas (P3) | Add a tracking-only option to `IncrementalMigration`: same rewrite, same corrected starting value, tracking totals only | The logic exists. None of these funds is on incremental totals today, and that is a separate decision | `enable_incremental` as it stands: also edits other since-inception formulas and trims the data copied into the run |
| D5 | Stored wrong rows | A rake task that touches **generated** split and feeder rows only | Uploaded amounts stay | `TrackingCurrencyJob force: true`: overwrites uploaded amounts |
| D6 | Switching on | `ALLOCATION_TRACKING_IN_RUN`, default off | Reported figures change, so it needs a way back | Straight to on |

---

## 6. Worked examples

Rates: INR to USD 0.01040433 on 14/07/2026 and 0.01041849 on 30/09/2026.

| ID | Case | Given | Result |
|---|---|---|---|
| H1 | Ordinary entry | ₹1,000,000.00 on 30/09/2026 | US$10,418.49, already there when the next formula runs |
| H2 | Split entry | Folio share ₹10,670,958.20 on 14/07/2026; fund entry tracked at US$1,249,843.99 | US$111,024.17, not US$1,249,843.99 |
| H3 | Feeder entry | Copied from the master fund | Feeder's own amount × the feeder's rate |
| H4 | Tracking total | Previous total correct; this period's entries come to US$207,415.49 | Previous total + US$207,415.49 |
| H5 | Re-run of a period | Same data | Same totals, not higher |
| E1 | Amount is 0 | ₹0.00; fund entry tracked at US$1,986,609.72 | 0 |
| E2 | Percentage entry | Name contains "Percentage", value 12.5 | 12.5 |
| E3 | Quarterly, YTD and Since Inception rows | Created beside the period's row | Each converted from its own amount |
| E4 | Several dates in one run | 03, 10, 21 and 30/09/2026 | Each row uses its own date's rate |
| E5 | Tracking currency not turned on | Off for the entity, or the fund's is blank or its own currency | Nothing changes |
| E6 | Rate added after the run | A rate for the run's date arrives later that evening | Keeps the earlier rate until the period is re-run. Today the job would have used the new one |
| E7 | Uploaded entry with its own tracking amount | In the run's period | Not touched |
| X1 | No accepted rate | No rate on or before the date | 0, run succeeds with a warning, job fills it later |
| X2 | Flag off | Any | Exactly as today |
| R1 | Repair | Stored split still carrying the whole fund's tracking amount | Corrected; a second run finds nothing |
| R2 | Repair, uploaded entry | Tracked at an uploaded amount | Not touched |
| R3 | Repair or totals fix, tracking currency not turned on | Any | Refused, nothing changes |
| R4 | Totals fix while `ALLOCATION_TRACKING_IN_RUN` is off | `EXECUTE=1` | Refused: corrected totals would miss every new period |

**E6 is a change in behaviour.** The pre-run check for missing or old rates is the guard.

---

## 7. Rollout

```mermaid
flowchart TD
  A["1. Build, flag off"] --> B["2. Prove on a copy<br/>of production"]
  B --> C["3. Deploy,<br/>flag on"]
  C --> D["4. Repair stored<br/>tracking amounts"]
  D --> E["5. Rewrite totals and<br/>correct carry-forward"]
  E --> F["6. Re-run latest<br/>period, compare"]
```

| Step | How | Safeguard |
|---|---|---|
| 2 | Re-run 316 to 321 on a throwaway copy, flag off and on, as for #2095 | Main amounts may change **only** on tracking totals and the formulas that read them. For 318, list every figure from *Forex gain loss* to *Ending NAV*, before and after |
| 4 | `allocation:repair_tracking_amounts[fund_id]`, one date at a time | Dry run first, then `EXECUTE=1`; prints before and after |
| 5 | `allocation:fix_tracking_totals[fund_id]` (D4). It edits the formulas and corrects **every** stored total together. Correcting only the latest is not enough: re-running a period carries forward from the period before it | Dry run first, then `EXECUTE=1`; prints the formula before and after, each folio's old and new total |
| Way back | Before step 5: flag off, and re-run the period. After step 5: also restore the formulas from the audit trail (comment "tracking totals fix") **before** turning the flag off | With the flag off, corrected formulas miss each new period |

Do not run steps 4 and 5 while an allocation is running for the fund. Step 5 has to come after step 4: the carry-forward is recalculated from the stored entries, so they must be right first.

**Measured on a production copy, 26/12/2026** (flag off against repair + totals fix + flag on)

| Fund | Result |
|---|---|
| 13 small funds with no tracking currency | No difference in any row |
| 364, 365, 369: tracking currency off for the entity | No difference in any row |
| 180 | Only tracking amounts differ; all 920 generated rows agree with the currency job |
| 319 | 54 main amounts differ, all on the tracking totals; all 12,025 generated rows agree with the currency job. *Exit Cost tracking* for folio 13905: US$9,599,507.63. The repair corrected 2,088 entries over its whole history |

The 13 and 364/369 were run just before fund-level totals were added to the conversion; 340, 365, 180 and 319 were run after.
**Not yet measured:** 316, 317, 320, 321. Do these, and read 318's result, before step 3.

**What people will see change**

| Fund | Figures that move |
|---|---|
| 319 | The tracking totals, and *Net Current Assets before profit distribution to GP tracking* |
| 316 | The same, and *Amount available for distribution tracking* |
| 318 | The "feeder investment tracking" totals, *Net Current Assets … tracking* and its USD conversion, ***Forex gain loss***, and through it *Net Operating Income Expense*, *Net Current Assets* and possibly *Ending NAV* ([section 3](#3-what-goes-wrong-today)) |
| 317, 320, 321 | Tracking amounts on entries only |

*Realized Gross amount*, which leads into carry, reads *Distribution as on date tracking*. That comes from payments, not entries, so it does not move.

---

## 8. Reference

### Tests

| What | Where |
|---|---|
| Every example in section 6, runs started from the Allocate screen | `features/funds/ledger/tracking_amounts_in_run.feature` |
| Engine and job agree on every row | Production copy, funds 316 to 321 |

### Security

| Item | Position |
|---|---|
| Access | No new screen, route or permission |
| Formula evaluation | Unchanged. The amount is worked out outside the formula sandbox |
| Data between firms | Rates come only from the fund's own firm, through `FxRateResolver` |
| Production writes | Rake tasks only, dry run by default, one fund at a time |

### Notifications

| Audience | Change |
|---|---|
| Investors | None |
| Internal | One warning on the run when a rate is missing (X1). The job's existing nightly email is unchanged |

### Architecture patterns

| Pattern | Use here |
|---|---|
| One place for the rule | `TrackingAmounts` holds it; the four saves call it |
| Reuse | `FxRateResolver` and `IncrementalMigration` |
| Env flag for a second path | `ALLOCATION_TRACKING_IN_RUN` |
| Repeatable operations | The repair recalculates, so running it twice gives the same result |

### Performance

| Item | Cost |
|---|---|
| Rate lookups | One per reporting date per run |
| Per row | One multiplication, no query |
| Nightly job | Less to do, as new rows are no longer 0 |

### Not covered

- A folio seeing the previous folio's value when a formula is skipped. Separate problem, separate fix.
- Moving these funds onto incremental since-inception totals.
- Formulas that **read** the totals (such as *Net Current Assets … tracking*) in earlier periods. Those change only when a period is re-run.
- Schema: no new tables or columns.

---

## 9. Questions for you

| # | Question | Recommended |
|---|---|---|
| Q1 | Repair history, or only correct from the next run? | Repair. Without it, the carry-forward stays wrong |
| Q2 | On 318, should *Since Inception Forex Gain Loss* add up *Forex gain loss* from every run? | Fund accounting to confirm. It looks like a balance being added repeatedly |
| Q3 | Have any 318 figures from runs ending 31/10/2026 or later gone to investors? | Check first, before any of this is built |
