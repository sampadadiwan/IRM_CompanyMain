# Stop "stale object" failures on commitments — Report (RCA)

> **Audience:** The developer fixing this, the reviewer checking the fix, and anyone asking later why
> commitments stopped failing.
> **Companion documents:** [Proposal](proposal.md) · [Design](design.md) · [Tasks](tasks.md)

> **Evidence, not guesses.** Every claim in Root Cause carries a `file.rb:LINE` that was opened.
> Those line numbers are **as of `77df0e0293`** (the pre-fix HEAD); the fix deletes several of the
> lines they point at, so read them with `git show 77df0e0293:<path>`.

> This change was built under the `spec-driven` schema. This report follows the `bugfix` schema's
> report (`openspec/schemas/bugfix/templates/report.md`) so the change carries a proper root-cause
> analysis; the proposal, design and lld hold the longer planning detail.

---

## Contents

- [Summary](#summary)
- [The Feature — how it is meant to work](#the-feature--how-it-is-meant-to-work)
- [Symptom](#symptom)
- [Root Cause](#root-cause)
- [Blast Radius](#blast-radius)
- [Fix](#fix)
- [Verification](#verification)
- [Security](#security)
- [Risks and Rollout](#risks-and-rollout)
- [Spec Impact](#spec-impact)

---

## Summary

- Since 18 May 2026, saving anything that "touches" a capital commitment (a generated document, an
  eSign update, a ratio run) fails with `Attempted to touch a stale object: CapitalCommitment` whenever
  another process changed that commitment a moment earlier.
- Cause: #1435 added a `lock_version` column to `capital_commitments` to stop two fund-unit transfers
  running at once. That switched on Rails optimistic locking for **every** write to a commitment. The
  transfers were already serialised by a row lock, so the version check protected nothing and only
  caused failures.

---

## The Feature — how it is meant to work

### The idea

- A **capital commitment** is an investor's folio in a fund. Many things hang off it: documents,
  eSignatures, remittances, fund units, ratios.
- When one of its **documents** is saved or deleted, Rails records that the commitment changed by
  bumping its `updated_at` (a **touch**). Caches and "recently updated" lists rely on this.
- Many processes write to the same commitment at once: a user's click, Sidekiq jobs (document
  generation, ratios), provider webhooks (Zoho recall/sign notices). These writes touch different
  things and must not block or fail each other.
- **Fund-unit transfers** are the one flow that must not overlap: two transfers out of the same folio
  must run one after the other, so the second is checked against the units the first left.

### Key concepts

| Concept | What it is, in one line | Example | Stored in |
|---|---|---|---|
| Capital commitment | An investor's folio in one fund | "Axis Bank Limited — AFF I/D2/21" | `capital_commitments` |
| Touch | A save that only moves `updated_at` forward | A PPM saved on the commitment | `capital_commitments.updated_at` |
| Optimistic locking | Rails refuses a save if the row's version changed since it was loaded | `UPDATE … WHERE id = 7 AND lock_version = 3` → 0 rows → error | `lock_version` column |
| Row lock (pessimistic) | A database lock held for one transaction; others wait | `SELECT … FOR UPDATE` in the transfer | MySQL, per transaction |
| Generation run | A Sidekiq job that renders templates and saves the documents on their owner | Generate PPM / Investor Statement | `DocGenJob` subclasses |

**Optimistic locking — its rules:**

- Rails turns it on for any model whose table has a `lock_version` column. There is no per-call opt-in.
- Every `save`, `update`, `touch` and `destroy` of the record then adds `AND lock_version = n` and
  raises `ActiveRecord::StaleObjectError` if another process bumped it first.
- It applies to the Ruby object that was loaded. A job that loaded the commitment a minute ago holds
  an old version even if nothing it changes conflicts.

**Row lock — its rules:**

- `record.lock!` re-reads the row with `FOR UPDATE`. If another transaction holds the lock, it
  **waits**, then reads the row as that transaction left it.
- So the second of two transfers always starts from fresh data, including a fresh `lock_version`.

### How it fits together

```mermaid
sequenceDiagram
    actor U as User
    participant J as DocGenJob
    participant D as Document
    participant C as CapitalCommitment
    participant T as Transfer action

    U->>J: Generate PPM / Investor Statement
    J->>D: save generated document (owner = commitment)
    D->>C: touch (updated_at moves forward)
    U->>T: Transfer fund units
    T->>C: lock! (row lock, a second transfer waits)
    T->>C: move units, commit, release lock
```

| Part | Responsibility | Talks to |
|---|---|---|
| `Document` | Files on an owner; `belongs_to :owner, touch: true` | The owning commitment |
| `DocumentGeneratorBase#upload` | Replaces the same-named document and saves the new one | `Document`, the commitment |
| `ZohoEsignHelper#cancel_esign` | Recalls at Zoho, marks signers and the document cancelled | `ESignature`, `Document` |
| `FundRatiosJob` | Calculates ratios, then touches the commitment | `CapitalCommitment` |
| `CapitalCommitmentsController#transfer_fund_units` | Runs a transfer under a row lock | `FundUnitTransferService` |

### What it rests on

- A touch is bookkeeping: two touches of the same commitment never conflict.
- Only the transfer needs mutual exclusion, and the row lock provides it.

---

## Symptom

| | |
|---|---|
| **What the user sees** | Error email "`<Generator>` Document generation completed with 1 errors." — "Error generating `<template>` for `<commitment>` Attempted to touch a stale object: CapitalCommitment." Cancel eSignatures: an error page, although the cancellation went through |
| **Reproduce** | Generate the same commitment template twice within seconds; or generate while anything else updates that commitment (an upload, an eSign notice, a ratio run) |
| **Who is affected** | Every firm generating commitment-owned documents (agreements, PPM, ILPA, restated agreements, investor statements); eSign actions on commitment documents |
| **How often** | ~12 failed generations across at least 4 firms, 1 Jul – 4 Dec 2026 (logs start 1 Jul) |
| **Since when** | #1435, merged 18 May 2026 |

- **Intermittent.** What varies is timing: the failure needs a second write to the same commitment
  between the moment a process loaded it and the moment it saves. Fund-wide runs (minutes long) and
  double clicks hit it most.
- **Recorded failures:**
  - 4 Nov 2026, production: "Generate PPM" clicked twice, 14 s apart. The second run failed.
  - 4 Nov 2026, staging: Cancel eSignatures. Zoho's recall notice updated the commitment within 100 ms
    of the user's own save.
  - 4 Dec 2026, production: "ILPA NAV" investor statement for Indium VI (Mauritius) Holdings Limited,
    generated at Investing Entity level from its commitment (fund #319). Reproduced locally the same
    day.

---

## Root Cause

- **#1435 turned on optimistic locking for every commitment write.** It added
  `lock_version` to `capital_commitments` (`db/migrate/archive/20260518100001_add_lock_version_to_capital_commitments.rb`;
  `db/schema.rb:1015`). Rails then checks the version on every save, update, touch and destroy.
- **Every document save or delete touches its owner.** `Document` declares
  `belongs_to :owner, polymorphic: true, optional: true, touch: true` (`app/packs/core/documents/models/document.rb:45`),
  so each document written on a commitment becomes a versioned write on that commitment.
- **Long-lived jobs touch with an old copy.**
  - Generation runs load the commitment at the start, then destroy the previous document
    (`app/packs/funds/capital_commitments/jobs/capital_commitment_doc_job.rb:113`,
    `app/packs/core/documents/helpers/document_generator_base.rb:340`) and save the new one
    (`document_generator_base.rb:366`). Anything that changed the commitment in between makes the touch
    fail.
  - The investor-statement path saves onto the commitment the same way
    (`app/packs/core/investor_kycs/services/kyc_doc_generator.rb:52`, `:61`).
  - `FundRatiosJob` touches the commitment it loaded before a long calculation
    (`app/packs/funds/funds/jobs/fund_ratios_job.rb:41`).
  - `cancel_esign` saves the document as cancelled inside a transaction
    (`app/packs/core/investor_kycs/models/concerns/zoho_esign_helper.rb:127-132`); Zoho's recall
    webhook updates the same commitment within milliseconds.
- **The version check protected nothing.** The transfer it was added for already re-reads the row
  under a row lock before doing anything
  (`app/packs/funds/capital_commitments/controllers/capital_commitments_controller.rb:59-63`).
  - A second transfer waits on that lock, then reads the row as the first left it, including the new
    `lock_version`.
  - So the transfer's `rescue ActiveRecord::StaleObjectError` and its message "Another transfer is in
    progress for this commitment. Please try again." (`capital_commitments_controller.rb:81-83`)
    **never fired** for two transfers. That branch was dead code from the day it was added.

**Why it was hard to see:**

- **The error is swallowed into an email.** `DocGenJob#generate` rescues every exception per template
  (`app/packs/core/documents/jobs/doc_gen_job.rb:126`) and turns it into one line of an error email
  (`doc_gen_job.rb:129`, `:157`). No exception tracker sees it, and the line names the commitment, not
  the race.
- **It is intermittent.** It needs two writes within seconds, so reruns succeed and it looks like a
  one-off.
- **The symptoms were patched one at a time.** Two later changes worked around the error rather than
  removing the check:
  - #1438 (20 May) added `@capital_commitment.reload # avoid StaleObjectError…` to two test steps
    (`features/step_definitions/investor.rb:892`, `:899`).
  - #1503 (26 Jun) added `model.reload` before the save in document generation
    (`document_generator_base.rb:344`). That narrowed one window and left every other path open.
- **No test covered two processes on one commitment.** #1435's tests covered transfers only, so its
  side effect on documents, eSign and ratios went unnoticed.

---

## Blast Radius

| Also touches this code | Does this fix change it? | Needs checking |
|---|---|---|
| Commitment document generation (`CapitalCommitmentDocJob`) | Yes, stops failing | `features/core/doc_gen.feature` |
| Investor statements (`CapitalCommitmentSoaJob`, `KycDocGenJob`, `KycLevelSoaGenJob`) | Yes, stops failing | `features/fund/capital_commitment_concurrent_updates.feature` (E6) |
| Zoho cancel / status / webhook (`ZohoEsignHelper`, `ZohoWebhookJob`) | Yes, stops failing | `features/core/zoho_esign.feature`, `features/core/zoho_esign_webhook.feature` |
| `FundRatiosJob` single-commitment run | Yes, stops failing | E5; `features/fund/fund_ratio.feature` |
| Document upload / approve / delete on a commitment | Yes, stops failing | E4 |
| Fund-unit transfer | Rescue and message removed; row lock unchanged | `features/fund/fund_unit.feature` (H3, X3) |
| Commitment forms, imports, API saves | No version check any more (same as before May 2026) | E3 |
| counter_culture totals, `acts_as_list` | No (they use `update_all`) | `features/fund/capital_distribution_journey.feature` |
| Every other generator using `DocumentGeneratorBase#upload` | Loses one `reload`; no other table has `lock_version` | `features/core/doc_gen.feature` |

---

## Fix

### How it works today

```mermaid
sequenceDiagram
    actor U as User
    participant A as Run A (DocGenJob)
    participant B as Run B (DocGenJob)
    participant C as CapitalCommitment

    U->>A: Generate PPM (1st click)
    A->>C: load (version 7)
    U->>B: Generate PPM (2nd click)
    B->>C: load (version 7)
    A->>C: save PPM, touch → version 8
    rect rgb(253,236,234)
        B->>C: delete A's PPM, touch WHERE version = 7
        C-->>B: 0 rows → StaleObjectError
        B-->>U: "completed with 1 errors" email
    end
```

### How it works after the fix

```mermaid
sequenceDiagram
    actor U as User
    participant A as Run A (DocGenJob)
    participant B as Run B (DocGenJob)
    participant C as CapitalCommitment

    U->>A: Generate PPM (1st click)
    A->>C: load
    U->>B: Generate PPM (2nd click)
    B->>C: load
    A->>C: save PPM, touch (updated_at)
    rect rgb(232,245,233)
        B->>C: replace A's PPM, touch (updated_at)
        B-->>U: "document generated" (one PPM left)
    end
```

The transfer keeps its row lock; only the dead rescue goes:

```mermaid
sequenceDiagram
    actor U1 as User 1
    actor U2 as User 2
    participant T as Transfer action
    participant C as CapitalCommitment (row)

    U1->>T: transfer from folio F
    T->>C: lock! (FOR UPDATE)
    U2->>T: transfer from folio F
    T->>C: lock! waits
    T->>C: transfer 1 commits, lock released
    rect rgb(232,245,233)
        T->>C: transfer 2 reads remaining units
        T-->>U2: success, or "not enough units"
    end
```

### What changes

| # | Before | After | Where |
|---|---|---|---|
| 1 | Version check on every commitment write | Off: `self.lock_optimistically = false`; column kept | `app/packs/funds/capital_commitments/models/capital_commitment.rb` |
| 2 | `model.reload` before saving a generated document | Removed | `app/packs/core/documents/helpers/document_generator_base.rb` — `#upload` |
| 3 | `rescue StaleObjectError` + "Another transfer is in progress…" (never fired) | Removed; `reload.lock!` kept as the first step | `app/packs/funds/capital_commitments/controllers/capital_commitments_controller.rb` — `#transfer_fund_units` |
| 4 | Test steps reload to dodge the error | Reloads removed | `features/step_definitions/investor.rb` |
| 5 | Docs quote the transfer message | Say a second transfer waits for the first | `docs/user_guides/fund_unit_transfers_user_guide.md`, `docs/modules/funds/fund_unit_transfer_improvements.md` |

- Closes the "hard to see" gap: the workaround reloads are gone, so nothing in the code implies the
  version check still exists.

---

## Verification

**ID legend:** **H** = Happy path · **E** = Edge case · **X** = Error (exception) case.
Full Given/When/Then: [design.md — Worked examples](design.md#worked-examples).

### Happy Path

| # | Scenario | Given | When | Then | Feature |
|---|---|---|---|---|---|
| H1 | Same template generated twice | A run has loaded C1; another PPM run has completed | The first run finishes | No error; one unsigned PPM | `features/fund/capital_commitment_concurrent_updates.feature` |
| H2 | Cancel while Zoho's recall lands | Commitment document sent to Zoho | Cancel; commitment changed before commit | "Document's eSignature(s) was cancelled" | `features/core/zoho_esign.feature` |
| H3 | Transfer after unrelated activity | Transfer page open; document then uploaded | Transfer 50% | "Units transferred successfully" | `features/fund/fund_unit.feature` |

### Edge Cases

| # | Scenario | Given | When | Then | Feature |
|---|---|---|---|---|---|
| E1 | Fund-wide run, one commitment changed | Run loaded C1, C2; C2 changed | Run finishes | Both generated, no error | `capital_commitment_concurrent_updates.feature` |
| E2 | Approved PPM still not replaced | C1 has an approved PPM | Generate | Existing refusal unchanged | `features/core/doc_gen.feature` (existing) |
| E3 | Two saves of different fields | C1 loaded twice | Each copy saves a field | Both values kept | `capital_commitment_concurrent_updates.feature` |
| E4 | Document on an older copy | C1 loaded, then changed | Document saved on the old copy | Saved; `updated_at` moves | `capital_commitment_concurrent_updates.feature` |
| E5 | Ratios while commitment changes | Ratio run for C1 | C1 changed mid-run | Completes, no error | `capital_commitment_concurrent_updates.feature` |
| E6 | Investing Entity statement (4 Dec case) | Statement template on the fund | C1 changed before the save | Statement in C1's Investor Statements folder | `capital_commitment_concurrent_updates.feature` |

### Error Cases

| # | Scenario | Given | When | Then | Feature |
|---|---|---|---|---|---|
| X1 | Zoho refuses the recall | Zoho returns 400 | Cancel | "Error cancelling eSignature(s)", unchanged | `features/core/zoho_esign.feature` (existing X25) |
| X2 | Real generation error still reported | Corrupted footer | Generate | Error email names the footer | `features/core/doc_gen.feature` (existing) |
| X3 | Second transfer exceeds units left | All units transferred | Transfer 50% again | "From commitment does not have enough units."; nothing moved | `features/fund/fund_unit.feature` |

**Fails against current code:** H1, H2, E1, E3, E4, E5, E6 — each failed with
`Attempted to … a stale object: CapitalCommitment` on `77df0e0293`, and passes after the fix
(logs: `tmp/ccu_regression/`). H3 and X3 are regression guards and pass before and after.

**Manual check in the running app:** failed with the fix off and succeeded with it on: [manual-repro.md](manual-repro.md).

---

## Security

| # | Item | How the fix meets it | Test |
|---|---|---|---|
| 1 | Authorization | Transfer still authorises both commitments; no action added or changed | H3, X3 |
| 2 | Tenant isolation | No query or scope changes | — |
| 3 | Mass assignment | `lock_version` was never permitted; nothing permitted changes | — |
| 6 | Background jobs | Jobs unchanged; they stop failing on retry-free races | H1, E1, E5, E6 |

- Brakeman: no warnings for `capital_commitments_controller.rb`.

---

## Risks and Rollout

- **Two saves of the same field within milliseconds** → the later wins, as before May 2026. Commitment
  forms never warned about simultaneous edits; totals are counter-maintained and unaffected.
- **Double-submitted transfer** → the second transfer waits, then moves its percentage of the units
  left. This is **not new**: the removed message never fired, so the old code behaved the same. Not
  fixed here; a duplicate-transfer guard would be its own change.
- **Someone later relies on `lock_version` because the column exists** → the model line says why it is
  off; dropping the column is deferred.

| | |
|---|---|
| **Safe to deploy alone?** | Yes — code only |
| **Data backfill needed?** | No |
| **Both regions together?** | No — IN and US independently |
| **Rollback** | Revert the commit. `lock_version` values are untouched, so re-enabling needs no data fix |

### Post-deploy steps

| Step id | Environment | What to do (exact command) | Done when |
|---|---|---|---|
| `qa-checklist` | staging_in | Run [qa-checklist.md](qa-checklist.md) on staging IN (and US when it gets the release) | Sign-off recorded |
| `stale-object-count` | production | One week after release, on each box: `grep -c "stale object: CapitalCommitment" log/production.log` | 0 on every box (baseline ~12, 1 Jul – 4 Dec) |

Written to [`post_deploy_steps/remove-capital-commitment-optimistic-lock.md`](../../../post_deploy_steps/remove-capital-commitment-optimistic-lock.md).

---

## Spec Impact

**None** for the contract. Commitments go back to how they behaved before 18 May 2026. The only
visible change is the removal of a message that never fired. This change does carry a spec delta
([spec.md](specs/funds/capital-commitment-concurrent-updates/spec.md)): there was no spec for
concurrent commitment updates, so it records the restored behaviour. The change stays under
`spec-driven`.
