# Exchange-rate commitment adjustments: wait before applying — design

**Status:** PARKED (2026-12-16) — not to be built. The user's preferred direction instead: a **Verify rates** button — for both manual rates and uploads, nothing runs (fair-value recompute, commitment adjustments, tracking currency) until a person verifies the rates. Open question when it resumes: are unverified rates invisible to every calculation (recommended), or do only the follow-up jobs wait? The facts below (what runs today, what deleting a rate does and doesn't undo) still hold.

## Key concepts

| Term | Meaning |
|---|---|
| **Manual rate** | An exchange rate a person adds (screen or upload), `source: "manual"`. Market and derived rates never adjust commitments (E30) |
| **Commitment adjustment (FX)** | A `CommitmentAdjustment` of type *Exchange Rate*, written by `ExchangeRateCommitmentAdjustmentJob` for each folio whose currency differs from its fund's, so the committed amount in fund currency follows the new rate |
| **The flag** | `customization_flags.enable_exchange_rate_commitment_adjustment` — firms opt in. On dev: **1 firm** (entity 18), **618** FX adjustments |
| **Wait** | Time between adding a manual rate and the adjustment job running |

## Problem

| | Today |
|---|---|
| When adjustments run | Immediately — `ExchangeRate#ensure_latest` (`exchange_rate.rb:34`) and `ImportExchangeRate#post_process` (`import_exchange_rate.rb:74`) call `perform_later` with no wait |
| Can a rate be corrected? | Only by deleting it and adding it again (`ExchangeRatePolicy#update?` is `false`) |
| Does deleting the rate undo its adjustments? | **No.** The job links each adjustment to the rate through `owner` (polymorphic, no foreign key), and `ExchangeRate`'s only delete hook recomputes fair values. The adjustments stay and must be found and deleted one by one |

### Worked example (today)
Firm 18 adds a manual USD→INR rate for 31 Mar, typing **8.30** instead of **83.00**.
1. Seconds later, every USD folio in an INR fund gets an *Exchange Rate Changed: USD→INR 8.30* adjustment — a $1,00,000 commitment's INR committed amount drops by about ₹74.7 lakh.
2. The user sees the typo and deletes the rate. Fair values correct themselves in ~1 minute (B4 delete hook).
3. The adjustments remain. Committed amounts, call bases and anything computed from them stay wrong until someone deletes each adjustment.

## Decision

| # | Change | Why |
|---|---|---|
| D1 | `ExchangeRateCommitmentAdjustmentJob` is enqueued **30 minutes** after a manual rate is added (screen and upload) instead of at once | A window to catch a typo before anything is written that deleting the rate won't undo |
| D2 | The job does nothing if the rate no longer exists (`find_by`, not `find`), and logs it | Deleting the rate inside the window cancels the adjustment; no failed-job retries |
| D3 | The rate's page says when commitments adjust, while it's pending: *"Commitments in other currencies adjust from this rate at 14:30. Delete the rate before then to cancel."* After the time: *"Commitments adjusted from this rate at 14:30 (12 folios)."* Shown only when the flag is on and the rate is manual | The user must know there is a window and how to use it (UI explains itself) |
| D4 | The wait is one constant, `ExchangeRateCommitmentAdjustmentJob::WAIT = 30.minutes`, not a firm setting | One firm uses the flag; a per-firm setting needs a new column on an existing model. Easy to add later if a firm asks for "immediately" |
| D5 | Fair-value recompute on add stays immediate; delete stays 1 minute (B4) | Fair values are derived and overwritten by every recompute, so a wrong rate there corrects itself |

### Not chosen
| Option | Why not |
|---|---|
| Undo adjustments when the rate is deleted | Deletes ledger-affecting records automatically and needs a foreign key or owner cleanup on an existing model; a wait avoids writing them in the first place |
| An "Apply adjustments" button | Adds a step every time for the common correct case; easy to forget |
| A per-firm wait setting now | Schema change on `EntitySetting` for one firm; deferred until asked |

## How it works

```mermaid
sequenceDiagram
    participant U as User
    participant R as ExchangeRate
    participant S as Sidekiq (serial)
    participant J as CommitmentAdjustmentJob
    U->>R: Add manual USD→INR 8.30 (31 Mar)
    R->>S: perform_later(id) with wait 30 min
    R-->>U: Rate page: "Commitments adjust at 14:30. Delete before then to cancel."
    alt User deletes the rate before 14:30
        U->>R: Delete
        S->>J: 14:30 run(id)
        J-->>J: rate gone → log, do nothing
    else Rate still there at 14:30
        S->>J: 14:30 run(id)
        J->>J: adjust folios (as today)
        J-->>U: Rate page: "Commitments adjusted at 14:30 (12 folios)"
    end
```

### Worked example (after)
Same typo at 14:00. The rate page shows *"Commitments … adjust from this rate at 14:30. Delete the rate before then to cancel."* The user deletes it at 14:05 and adds **83.00** (adjusts at 14:35). At 14:30 the first job finds no rate and stops; at 14:35 the correct rate adjusts the folios. No wrong adjustment was ever written.

## Workflow journey

| Step | User does | Screen | System |
|---|---|---|---|
| 1 | Adds a manual rate (form) | Rate page, pending note with time | Rate saved; fair values recompute at once; adjustment queued for +30 min |
| 1b | Uploads rates | Upload result page: *"Commitments adjust from these rates at 14:30"* | Same per imported manual rate |
| 2 | Spots a mistake within 30 min, deletes the rate | Rates list | Fair values recompute (1 min); queued adjustment will find no rate |
| 3 | Adds the corrected rate | Rate page, new pending time | New +30 min job |
| 4 | Waits | Rate page: *"Commitments adjusted at …"* | Adjustments written exactly as today |

## Notifications

None added or changed (mailers untouched). The job writes adjustments exactly as today, so whatever an adjustment already triggers is unchanged — only later.

## Edge cases

| ID | Case | Behaviour |
|---|---|---|
| H1 | Manual rate added, left alone | Adjustments written at +30 min, same amounts as today |
| H2 | Rate deleted inside the window | No adjustments; job logs "rate deleted before adjusting" |
| E1 | Corrected rate added after deleting | Only the corrected rate adjusts, at its own +30 min |
| E2 | Two rates for the same pair within 30 min (different dates) | Each adjusts at its own time, in the order added — the serial queue keeps today's order |
| E3 | Market/derived rate | No adjustment, as today (E30) |
| E4 | Flag off | No job, no note — as today |
| E5 | Upload deleted inside the window (its rates destroyed) | No adjustments |
| E6 | A call or distribution made inside the window | Uses the commitment as it stands (not yet adjusted) — the same as a rate added 30 min later. The pending note warns |
| X1 | Sidekiq down at +30 min | Runs when Sidekiq is back, as any scheduled job |

## Security

| Area | Effect |
|---|---|
| Access | Unchanged — adding and deleting rates use `ExchangeRatePolicy` as today |
| Data written | Less wrong data: nothing is written for a rate deleted in the window |
| New inputs | None |

## Architecture notes

| Pattern | Applied |
|---|---|
| Expensive/irreversible work in jobs | Already a job; only its start time changes |
| Idempotent job | `find_by` + return; no retries for a deleted rate |
| No model schema change | Constant for the wait; the pending note is computed from `created_at + WAIT` and whether adjustments exist for the rate |
| Existing model change | `ExchangeRate#ensure_latest` and `ImportExchangeRate#post_process` gain `set(wait:)` — **flagged: an existing model's callback changes timing** |

## Key changes

| File | Change |
|---|---|
| `app/packs/core/entities/models/exchange_rate.rb` | `ExchangeRateCommitmentAdjustmentJob.set(wait: WAIT).perform_later(id)` |
| `app/packs/core/entities/services/import_exchange_rate.rb` | Same for uploads |
| `app/packs/core/entities/jobs/exchange_rate_commitment_adjustment_job.rb` | `WAIT` constant; `find_by` + log when gone |
| `app/packs/core/entities/views/exchange_rates/show.html.erb` | Pending / done note (flag on, manual rates only) |
| Upload result view for exchange rates | One line with the adjust time |
| `features/funds/market_data/fx_rate_sources.feature`, `features/funds/commitments/commitment_adjustment.feature` | H1, H2, E1, E3, E4 scenarios; existing "adjusts" steps run the queued job explicitly |

## FAQ

| Question | Answer |
|---|---|
| Why 30 minutes? | Long enough to notice a typo on the next screen or two; short enough that adjustments land the same day. Change one constant if you prefer another time |
| Do fair values wait too? | No — they correct themselves when a rate is deleted |
| What if someone needs adjustments at once? | Today: wait 30 minutes. If a firm asks, add a firm setting (needs a column) |
| Does anything change for firms without the flag? | No |
