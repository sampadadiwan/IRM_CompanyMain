# Stop "stale object" failures on commitments — Design

> **Audience:** Engineering team.
> **Companion documents:** [Proposal](proposal.md) · [Spec](specs/funds/capital-commitment-concurrent-updates/spec.md) · [LLD](lld.md)

> **Planning phase — no code changes.** This document explains HOW the proposal will be built.
> Do not edit application code while writing it; implementation happens later, in the tasks phase.

---

## Contents

- [1. The idea](#1-the-idea)
  - [What this adds](#what-this-adds)
  - [The idea in one picture](#the-idea-in-one-picture)
  - [Walkthrough: one example, start to finish](#walkthrough-one-example-start-to-finish)
  - [Key ideas](#key-ideas)
- [2. The same picture with real names](#2-the-same-picture-with-real-names)
  - [Picture](#picture)
  - [What each box does](#what-each-box-does)
  - [One run, end to end](#one-run-end-to-end)
  - [Lifecycles](#lifecycles)
  - [What users see](#what-users-see)
  - [Design decisions](#design-decisions)
- [3. One card per box](#3-one-card-per-box)
  - [① Document activity](#-document-activity)
  - [② Commitment touch](#-commitment-touch)
  - [③ Commitment record](#-commitment-record)
  - [④ Unit transfer and ⑤ Folio hold](#-unit-transfer-and--folio-hold)
  - [⑥ What the user gets](#-what-the-user-gets)
- [4. Reference](#4-reference)
  - [Class diagram](#class-diagram)
  - [Data model and schema changes](#data-model-and-schema-changes)
  - [Component contracts](#component-contracts)
  - [Notifications](#notifications)
  - [Cross-cutting concerns](#cross-cutting-concerns)
  - [Worked examples](#worked-examples)
  - [Testing](#testing)
  - [Risks and open questions](#risks-and-open-questions)

---

## 1. The idea

### What this adds

Nothing new — it switches off Rails optimistic locking on `CapitalCommitment`, which #1435 (May 2026)
turned on by adding `capital_commitments.lock_version`. Every commitment write, including the
`touch` that `Document belongs_to :owner, touch: true` performs at commit, then goes back to a plain
`UPDATE ... WHERE id = ?`, as it was before May and as it is for every other model in the app. Fund-unit
transfers keep their existing pessimistic row lock (`reload.lock!`), which is what actually serialises them.

### The idea in one picture

```mermaid
flowchart LR
    A["① Document activity<br/>generate, upload, cancel eSign,<br/>Zoho notice"]
    B["② Commitment touch<br/>'one of my documents changed'"]
    C["③ Commitment record<br/>saved without a version check"]
    O["Other activity<br/>on the same commitment"]
    D["④ Unit transfer<br/>moves units between folios"]
    E["⑤ Folio hold<br/>one transfer at a time"]
    F["⑥ What the user gets<br/>success, not 'stale object'"]
    A -- "marks changed" --> B
    B -- "bumps updated_at" --> C
    O -- "changes it first" --> C
    D -- "asks for hold" --> E
    E -- "writes units" --> C
    C -- "always saved" --> F
```

The middle box ③ is the change. ① and ② are where every observed failure started; ④⑤ are the only
place the version check was meant to help, and ⑤ already does that job.

### Walkthrough: one example, start to finish

**Setup.** Fund "Advantedge AFF I", commitment folio AFF I/D2/21 (investor Axis Bank Limited), template
"PPM". The commitment's version starts at **v7**. Legend: **v7** = the commitment's version number that a
process last read; ✓ = done, ● = we are here (waiting on this, not done yet), ○ = not started.

```mermaid
timeline
    title Double click on Generate PPM (4 Nov 2026, UTC)
    11.28.31 : Run A starts, reads v7
    11.28.45 : Run B starts, reads v7
    11.29.04 : Run A saves PPM, commitment becomes v8
    11.29.22 : Run B replaces A's PPM
```

**Today (version check on)**

| # | When | What happens | Behind the scenes | Result |
|---|---|---|---|---|
| 1 | 11:28:31 | Meera clicks Generate PPM | Document activity (①) starts run A; it reads the commitment record (③) at v7 | Run&nbsp;A:&nbsp;●&nbsp;render<br>Run&nbsp;B:&nbsp;○&nbsp;not&nbsp;started |
| 2 | 11:28:45 | Meera clicks again | Document activity (①) starts run B; reads the commitment record (③) at v7 | Run&nbsp;A:&nbsp;●&nbsp;render<br>Run&nbsp;B:&nbsp;●&nbsp;render |
| 3 | 11:29:04 | Run A saves its PPM | Commitment touch (②) on the record (③): `WHERE lock_version = 7` matches, record becomes v8 | Run&nbsp;A:&nbsp;✓&nbsp;saved<br>Run&nbsp;B:&nbsp;●&nbsp;render |
| 4 | 11:29:22 | Run B deletes A's PPM to replace it | The deleted document's owner is B's own commitment object (still v7); commitment touch (②) sends `WHERE lock_version = 7` → 0 rows → **StaleObjectError**, delete rolled back | Run&nbsp;A:&nbsp;✓&nbsp;saved<br>**Run&nbsp;B:&nbsp;✗&nbsp;failed** |
| 5 | 11:29:22 | Meera gets the error email | What the user gets (⑥): "completed with 1 errors" | A's PPM is the one left |

**After (version check off)**

| # | When | What happens | Behind the scenes | Result |
|---|---|---|---|---|
| 1-3 | — | Same as rows 1-3 above | Commitment record (③) is just stamped with a new `updated_at` | Run&nbsp;A:&nbsp;✓&nbsp;saved<br>Run&nbsp;B:&nbsp;●&nbsp;render |
| 4 | 11:29:22 | Run B deletes A's PPM and saves its own | Commitment touch (②) writes `updated_at` with no version condition; always 1 row | Run&nbsp;A:&nbsp;✓&nbsp;saved&nbsp;(replaced)<br>**Run&nbsp;B:&nbsp;✓&nbsp;saved** |
| 5 | 11:29:22 | Meera gets a second success notification | What the user gets (⑥) | One PPM (B's) |

**Mistake / stall path — a genuine transfer clash.** Meera and Arjun both transfer 600 units out of a folio
that has 1,000. Unit transfer (④) for Meera takes the folio hold (⑤); Arjun's transfer waits on the
hold (⑤) — a stall, not an error. When Meera's commits (400 left), Arjun's reads 400 and is refused with
the existing insufficient-units message. The version check plays no part in this, before or after.

```
Commitment AFF I/D2/21  >  Documents
+-------------------------------------------------------------+
| Name                                       | Status          |
|--------------------------------------------+-----------------|
| PPM - Axis Bank Limited - AFF I/D2/21      | Generated       |   <- one copy, run B's
+-------------------------------------------------------------+
Notifications:  (v) 1 document generated successfully.   x2
```

**What to notice**

- The failing write was never a business update — it was the `updated_at` bump from ②.
- The process that fails is the one holding an *older in-memory copy*, which in a doc-gen run can be
  minutes old; any activity on the commitment in that window was enough.
- The one place concurrency matters (④) is protected by a row lock (⑤), not by the version.

### Key ideas

| # | Idea | In one line | Card |
|---|---|---|---|
| 1 | Touches were the casualties | `belongs_to :owner, touch: true` runs at COMMIT with the version read earlier; another writer in between fails it | [②](#-commitment-touch) |
| 2 | Turn it off at the source | `CapitalCommitment.lock_optimistically = false`; column stays | [③](#-commitment-record) |
| 3 | Transfers never needed it | `reload.lock!` = `SELECT ... FOR UPDATE`, held to commit | [④⑤](#-unit-transfer-and--folio-hold) |
| 4 | Totals never used it | counter_culture writes with `update_all` and deliberately skips `lock_version` | [③](#-commitment-record) |
| 5 | Remove the workarounds | the doc-gen `model.reload`, the transfer rescue, two test-step reloads | [①](#-document-activity), [④⑤](#-unit-transfer-and--folio-hold) |

**FAQ**

| Question | Answer |
|---|---|
| Why not just retry on StaleObjectError? | The failing write is a timestamp bump; retrying it adds machinery to protect nothing. It also has to be added in every job/controller that can touch a commitment (see [Impact](proposal.md#impact)). |
| Does this lose data? | Only in one case: two processes writing the *same column* of the same commitment within milliseconds — the later wins, as before May 2026. Totals are not affected (Key idea 4). |
| Is any other model affected? | No. `lock_version` exists only on `capital_commitments` (`db/schema.rb`). |

---

## 2. The same picture with real names

### Picture

```mermaid
flowchart LR
    classDef new fill:#d4edda,stroke:#2e7d32,color:#000
    classDef mod fill:#fff3cd,stroke:#b8860b,color:#000
    classDef reuse fill:#eceff1,stroke:#90a4ae,color:#000
    A["① DocGenJob / CapitalCommitmentDocJob,<br/>DocumentGeneratorBase#upload,<br/>ZohoEsignHelper#cancel_esign, ZohoWebhookJob<br/><i>save / destroy documents</i>"]:::mod
    B["② Document belongs_to :owner, touch: true<br/>+ FundRatiosJob#_calculate_and_touch<br/><i>bump the commitment's updated_at</i>"]:::reuse
    C["③ CapitalCommitment<br/>lock_optimistically = false<br/><i>plain UPDATE, no version predicate</i>"]:::mod
    O["Other process<br/>(another job, webhook, request)"]:::reuse
    D["④ CapitalCommitmentsController#transfer_fund_units<br/>+ FundUnitTransferService<br/><i>moves units</i>"]:::mod
    E["⑤ from_commitment.reload.lock!<br/><i>SELECT ... FOR UPDATE until commit</i>"]:::reuse
    F["⑥ UserAlert, DocGenJob#completed email,<br/>redirect alerts, ErrorReport<br/><i>what the user is told</i>"]:::reuse
    A -- "save / destroy<br/>Document" --> B
    B -- "touch_later →<br/>touch at commit" --> C
    O -- "UPDATE first" --> C
    D -- "inside<br/>transaction" --> E
    E -- "service writes" --> C
    C -- "1 row updated" --> F
    click A "#-document-activity" "Open card ①"
    click B "#-commitment-touch" "Open card ②"
    click C "#-commitment-record" "Open card ③"
    click D "#-unit-transfer-and--folio-hold" "Open card ④"
    click E "#-unit-transfer-and--folio-hold" "Open card ⑤"
    click F "#-what-the-user-gets" "Open card ⑥"
```

Colour = footprint: **amber** modified, **grey** reused unchanged. Nothing is new. Exact files are in
[lld.md File Map](lld.md#file-map).

### What each box does

| # | Box | Real parts | What it does | When it runs | What it decides | Details |
|---|---|---|---|---|---|---|
| ① | Document activity | `DocGenJob#generate`, `CapitalCommitmentDocJob#cleanup_previous_docs`, `DocumentGeneratorBase#upload`, `ZohoEsignHelper#cancel_esign`, `ZohoWebhookJob` | Creates, replaces, cancels documents owned by a commitment | Sidekiq `doc_gen` / `default`; web request | Which documents to replace | [card ①](#-document-activity) |
| ② | Commitment touch | Rails `TouchLater` via `Document belongs_to :owner, touch: true`; `FundRatiosJob#_calculate_and_touch` | Bumps `capital_commitments.updated_at` (cache keys) | At the COMMIT of the document write; at the end of a ratio run | Nothing | [card ②](#-commitment-touch) |
| ③ | Commitment record | `CapitalCommitment` | Persists the update | Every save/touch | **Today:** reject if `lock_version` moved. **After:** never rejects | [card ③](#-commitment-record) |
| ④ | Unit transfer | `CapitalCommitmentsController#transfer_fund_units`, `FundUnitTransferService` | Moves units from one folio to another | Web request | Whether units suffice | [card ④⑤](#-unit-transfer-and--folio-hold) |
| ⑤ | Folio hold | `from_commitment.reload.lock!` | Row lock on the source commitment until the transfer's transaction ends | Start of every transfer | Who goes first | [card ④⑤](#-unit-transfer-and--folio-hold) |
| ⑥ | What the user gets | `UserAlert`, `DocGenJob#completed` + `email_errors`, `DocumentsController#cancel_esign` redirect, ExceptionNotifier mail | Reports outcome | After each action | — | [card ⑥](#-what-the-user-gets) |

### One run, end to end

The staging cancel (doc 14025, commitment 2816), after the change:

```mermaid
sequenceDiagram
    participant U as Meera (browser)
    participant DC as DocumentsController
    participant ZH as ZohoEsignHelper
    participant Z as Zoho Sign
    participant WJ as ZohoWebhookJob
    participant CC as capital_commitments row
    U->>DC: PATCH /documents/14025/cancel_esign
    DC->>ZH: update_esign_status, then cancel_esign
    ZH->>Z: POST /requests/{id}/recall
    Z-->>ZH: 200 recalled
    Z->>WJ: webhook "recalled" (via /signature_progress)
    ZH->>ZH: BEGIN, signers to cancelled, doc.owner loaded
    WJ->>CC: touch (UPDATE updated_at) and COMMIT
    ZH->>CC: COMMIT-time touch (UPDATE updated_at WHERE id)
    CC-->>ZH: 1 row (no version predicate)
    ZH-->>DC: true
    DC-->>U: "Document's eSignature(s) was cancelled"
```

### Lifecycles

N/A — no stored or derived status changes. `documents.esign_status` and `e_signatures.status` keep
their existing transitions; this change only stops their saves from being rolled back.

### What users see

| Where in CapHive | Today | After this change | Who sees it |
|---|---|---|---|
| Generation notifications / error email | "Error generating … Attempted to touch a stale object: CapitalCommitment." | Success notification | The user who started generation |
| Document › Signatures › Cancel eSignatures | Error (409) + exception email to support | "Document's eSignature(s) was cancelled" | Fund user; support inbox |
| Commitment › Transfer Fund Units | Occasional "Another transfer is in progress…" | Not shown; transfer waits and runs | Fund user |

Messages and mockups are in the [proposal](proposal.md#ui-behavior).

### Design decisions

1. **Disable optimistic locking on the model, keep the column** — `self.lock_optimistically = false` on
   `CapitalCommitment`. Alternative: a migration dropping `lock_version`. Rejected for now: a schema
   change in both regions plus `schema_test.rb` sync for no behavioural gain, and a harder rollback.
   Dropping it is a later clean-up.
2. **Fix at the model, not per call site** — Alternative: reload before destroy in
   `DocumentGeneratorBase#upload`, reload per model in `DocGenJob`, retry in `cancel_esign` and
   `ZohoWebhookJob`. Rejected: 5+ sites today, more tomorrow (any `touch: true` owner), and each one only
   narrows a window.
3. **Bypass only the touch (override `touch` / swap `touch: true` for an `update_all` callback)** —
   Rejected: keeps a mechanism nobody relies on, and `update_all` would also skip the `Fund` and
   `Entity` touches that follow a commitment touch (`belongs_to :fund, touch: true`).
4. **Remove the transfer's `rescue ActiveRecord::StaleObjectError`** — dead once locking is off; today it
   only fires for unrelated touches and shows a wrong message. The `reload.lock!` stays.
5. **Remove the `model.reload` in `DocumentGeneratorBase#upload` and the two step-definition reloads** —
   all three were added after #1435 (20 May / 26 Jun) solely to dodge the version check. Removing them
   restores pre-May behaviour and leaves nothing implying the check still exists.
6. **Do not block the second Generate click here** — separate behaviour change with its own UX
   question (show "already running"? queue?); out of scope per the proposal.

**FAQ**

| Question | Answer |
|---|---|
| Why is `lock!` still safe without a version column? | `lock!` is pessimistic (`SELECT ... FOR UPDATE`); it never used `lock_version`. |
| Does counter_culture behave differently once locking is off? | It checks `klass.locking_enabled?` only to *avoid* bumping `lock_version`; with locking off it just skips that no-op. Same SQL otherwise. |
| What about Audited? | `lock_version` stops changing, so audits stop listing it in `audited_changes`. Nothing reads it. |

---

## 3. One card per box

> Same order and numbers as the picture.

### ① Document activity

Every place that creates, replaces or cancels a document owned by a commitment. It is the *victim*,
not the cause: it holds a `CapitalCommitment` object for a while, then writes a document, which touches
that object at commit.

| Owns | Reads / receives | Produces |
|---|---|---|
| Generated / cancelled documents | A `CapitalCommitment` loaded at run start (`DocGenJob#models`) or per request | Document rows; a touch on the owner |

How long the in-memory commitment can be "old" before the touch:

| Path | Commitment loaded | Touch happens | Window |
|---|---|---|---|
| `CapitalCommitmentDocJob` single commitment | Job start | `upload` destroy + `save!` | Render time, ~20-40 s |
| `CapitalCommitmentDocJob` fund-wide | All commitments at loop start (`models.each`) | Per commitment, in turn | Up to the whole run (minutes) |
| `cleanup_previous_docs` | Job start | Destroy of previous docs | Short, but same object |
| `KycDocGenJob` with `capital_commitment_id` (Investing Entity statement) | `CapitalCommitment.find` in `KycDocGenerator`, after rendering | `upload` destroy + `save!` | Seconds (from `upload`'s `reload` to `save!`, which stores the file); seen in production 4 Dec 2026 |
| `ZohoEsignHelper#cancel_esign` | Inside the transaction | Transaction commit | ~100 ms, overlaps Zoho's recall webhook |
| `ZohoWebhookJob` | Inside its transaction | Commit | ~50 ms, overlaps the user's own action |

Change in this box: remove `model.reload` (and its comment) in `DocumentGeneratorBase#upload`. Nothing
else here changes; documents loaded through `model.documents` keep reusing `model` as their owner
(automatic inverse), which is harmless once ③ no longer checks versions.

**Worked examples:** H1, E1, E2, E6, X2

**FAQ**

| Question | Answer |
|---|---|
| Why did the second PPM run fail on the *destroy*, not the save? | The destroy ran first, on a document whose owner was the job's v7 object; the reload came after it. |
| Does a fund-wide run now risk anything new? | No. It writes the same rows; it just no longer fails when an investor uploads mid-run. |

### ② Commitment touch

Rails' deferred touch: on save/destroy of a `Document`, `belongs_to :owner, touch: true` calls
`owner.touch_later`; at `before_committed!` Rails runs `touch`, which on a locking model sends
`UPDATE ... SET updated_at, lock_version = n+1 WHERE id = ? AND lock_version = n`. With ③ off, the same
call sends `UPDATE ... SET updated_at WHERE id = ?`. The commitment's own `belongs_to :fund, touch: true`
cascade is unchanged.

| Owns | Reads / receives | Produces |
|---|---|---|
| Nothing (framework behaviour) | The owner object cached on the document | `updated_at` bump on commitment, fund, entity |

`FundRatiosJob#_calculate_and_touch` calls `capital_commitment&.touch` after a long ratio calculation on
an object loaded at job start — the same pattern, so far without an observed failure. No change to the job.

**Worked examples:** H2, E4, E5

**FAQ**

| Question | Answer |
|---|---|
| Rails dedupes records at commit — why didn't that help? | It keeps one instance per id; that instance's version was still the old one. |
| Why keep `touch: true` at all? | Cache keys and "recently updated" lists rely on `updated_at`; only the version check was the problem. |

### ③ Commitment record

The one functional change: `CapitalCommitment` declares `self.lock_optimistically = false`. Rails then
treats the model as non-locking (`locking_enabled?` is false) even though `lock_version` exists, so
`save`, `update`, `touch` and `destroy` never add a version predicate and never raise
`ActiveRecord::StaleObjectError`. `lock_version` stays at its current value per row.

| Owns | Reads / receives | Produces |
|---|---|---|
| `capital_commitments` row | Updates from ②, ④, forms, imports, jobs | Saved row |

What relied on the version, checked across `app/`, `lib/`, `config/`, `features/`, views and JSON:

| Writer | Path | Used the version? |
|---|---|---|
| Unit transfer | `reload.lock!` + service | No — row lock (card ④⑤) |
| Investment totals | `counter_culture` on `CapitalRemittance`, `CapitalRemittancePayment`, `CapitalDistributionPayment`, `CommitmentAdjustment`, `FundUnit` | No — `update_all`, gem sets `lock_version = lock_version` deliberately |
| Edit form / API / imports | `CapitalCommitmentAction` (`save`) | No form or JSON carries `lock_version`, so no stale-form detection ever existed |
| Approvals JSON | `Fund` approval loop, `properties["approvals"]` `save` | Only theoretically (two approval recomputes on one commitment within ms) |
| Manual amount fix | `CapitalCommitment#manually_set_committed_amount` | Console use only |

**Worked examples:** E3, E4

**FAQ**

| Question | Answer |
|---|---|
| Why not `self.locking_column = nil`? | `lock_optimistically` is the documented switch; changing the column name is a hack. |
| Will anything read a stale `lock_version`? | Nothing reads it (grep above). |

### ④ Unit transfer and ⑤ Folio hold

The transfer action wraps `FundUnitTransferService` in `from_commitment.transaction` and starts with
`from_commitment.reload.lock!`. MySQL holds that row lock until the transaction ends, so a second
transfer from the same folio blocks at its own `lock!` and then reads the committed units.

| Owns | Reads / receives | Produces |
|---|---|---|
| Transfer serialisation per source folio | Transfer form params | `FundUnitTransfer`, units, account entries, adjustments |

```mermaid
sequenceDiagram
    participant T1 as Transfer 1
    participant T2 as Transfer 2
    participant R as commitment row
    T1->>R: SELECT ... FOR UPDATE
    T2->>R: SELECT ... FOR UPDATE (blocks)
    T1->>R: move 600 units, COMMIT
    R-->>T2: lock granted, 400 units left
    T2->>T2: validate 600 > 400
    T2-->>T2: refused (insufficient units)
```

Change: remove the `begin … rescue ActiveRecord::StaleObjectError … end` around the transaction and the
comment that credits `lock_version`; keep the transaction and `reload.lock!`. Today that rescue fires
only when *unrelated* activity touched the folio after the page loaded the commitment — and then shows
"Another transfer is in progress", which is false.

**Worked examples:** H3, E5, X3

**FAQ**

| Question | Answer |
|---|---|
| The destination folio isn't locked — is that new? | No, unchanged. Its units are written by the service; concurrent transfers *into* one folio don't conflict on a balance check. |
| Could the blocked transfer time out? | Only after `innodb_lock_wait_timeout` (50 s default); a transfer takes well under that. Unchanged by this design. |

### ⑥ What the user gets

No code change. Outcomes change because ③ stops raising: `DocGenJob#generate` no longer rescues a
StaleObjectError into `@error_msg` (so `completed` sends success instead of the error email);
`DocumentsController#cancel_esign` reaches its success redirect; no exception email for
`documents#cancel_esign`.

| Owns | Reads / receives | Produces |
|---|---|---|
| Messages | Outcome of ①-⑤ | Alerts, emails (see [Notifications](#notifications)) |

**Worked examples:** H1, H2, X1, X2

**FAQ**

| Question | Answer |
|---|---|
| Are real generation errors still emailed? | Yes — a broken template or footer still lands in `@error_msg` (X2). |

---

## 4. Reference

### Class diagram

```mermaid
classDiagram
    namespace Funds {
        class CapitalCommitment {
            <<Model>>
            +lock_optimistically = false
        }
        class CapitalCommitmentsController {
            <<Controller>>
            +transfer_fund_units()
        }
    }
    namespace CoreDocuments {
        class DocumentGeneratorBase {
            <<Concern>>
            +upload(doc_template, model, ...)
        }
        class Document {
            <<Model>>
            +owner (touch: true)
        }
    }
    Document --> CapitalCommitment : touches owner
    CapitalCommitmentsController --> CapitalCommitment : reload.lock!
    DocumentGeneratorBase --> Document : destroy / save!
```

### Data model and schema changes

N/A — no tables or columns change. `capital_commitments.lock_version` (integer, default 0, not null) is
kept but no longer read or written by Rails. A later change may drop it.

### Component contracts

| From → To | Contract | Direction rule |
|---|---|---|
| ① → ② | `Document#save` / `#destroy` with `owner` = a `CapitalCommitment` | Document never writes the commitment directly |
| ② → ③ | `touch_later` then `touch` at commit: `UPDATE capital_commitments SET updated_at WHERE id` | No version predicate after this change |
| Other → ③ | Any save/touch/`update_all` | Last writer wins per column |
| ④ → ⑤ | `from_commitment.reload.lock!` inside `from_commitment.transaction` | Must stay before any read of units |
| ⑤ → ③ | Service writes while the row lock is held | Lock released at commit/rollback |
| ③ → ⑥ | Normal return (no `StaleObjectError`) | — |

### Notifications

| Notification | Trigger | Recipients | Channel | Customisable | Default | Sent once? |
|---|---|---|---|---|---|---|
| "Error generating <template> for <commitment> Attempted to touch a stale object" | Doc-gen run hit StaleObjectError | User who started generation | In-app `UserAlert` | No | On | **Suppressed** for this cause — no longer happens |
| "<Generator> Document generation completed with N errors" | `DocGenJob#completed` with errors | User who started generation | Email | No | On | **No longer sent** when the only error was this; still sent for real errors |
| "<Generator> N documents generated successfully" | `DocGenJob#completed` without errors | User who started generation | In-app | No | On | Now sent where the error email used to be; once per run (a double click = two runs = two notices) |
| ExceptionNotifier "ActiveRecord::StaleObjectError occurred in documents#cancel_esign" | Unhandled exception in request | Support inbox (internal) | Email | No | On | **No longer sent** for this cause |
| "Another transfer is in progress for this commitment. Please try again." | Transfer rescue | Fund user | Flash | No | — | **Removed** |
| Investor-facing (eSign requests, signed copies, document notifications) | — | Investors, advisors | Email / WhatsApp | — | — | Unchanged — nothing investor-facing is added, changed or suppressed |

### Cross-cutting concerns

#### Transactions and queries

- No transaction boundaries change. `cancel_esign` keeps its `ActiveRecord::Base.transaction`; transfers
  keep `from_commitment.transaction` + `lock!`.
- One fewer query per generated document (the removed `model.reload`).
- Commitment touches lose the `lock_version` predicate and assignment — same row, same index (PK).

#### Exception handling and monitoring

| Failure mode | Before | After |
|---|---|---|
| Concurrent touch on a commitment | `StaleObjectError` → doc-gen error email / 409 + exception email | Not an error |
| Real generation error (template, footer) | Error email | Unchanged |
| Zoho recall refused | `log_failed_action`, "Error cancelling eSignature(s)" | Unchanged |

After release, grep both production boxes' `production.log` for `stale object: CapitalCommitment` — the
expected count is zero.

#### Performance and security

- Performance: marginally fewer writes to `lock_version`, one fewer reload per generated document. No
  change in volume or background/inline split.
- Security: no access, policy or tenant-scoping change; transfers still authorise both commitments.

### Worked examples

**ID legend:** **H** = Happy path · **E** = Edge case · **X** = Error (exception) case.

**Shared setup:**

| Record | Name | Key data |
|---|---|---|
| Entity | Advantedge (Investment Fund) | company_admin user Meera, esign provider Zoho |
| Fund | AFF I | Commitment Template "PPM" (docx) |
| Commitment C1 | AFF I/D2/21, Axis Bank Limited | Verified KYC |
| Commitment C2 | AFF I/D1/26, Anuj and Pooja Kumar | Verified KYC, an earlier unapproved "PPM - … - AFF I/D1/26" |
| Zoho document | "PPM - Axis Bank Limited - AFF I/D2/21", owner C1 | Signers rohan@example.com, priya@example.com, sent (inprogress) |
| Folio for transfers | C1 with 1,000 fund units | Destination C2 |

"Changed by another process" in the rows below = the commitment is saved/touched through a *separate*
`CapitalCommitment` object after the object under test was loaded (see [Testing](#testing)).

#### Happy Path

| # | Scenario | Given | When | Then | Spec scenario | Feature |
|---|---|---|---|---|---|---|
| H1 | Same template generated twice at once | A generation run for C1 has loaded C1; another PPM generation for C1 has since completed | The first run finishes | Success notification for both; no error email; C1 has exactly one unsigned "PPM - Axis Bank Limited - AFF I/D2/21" | Same template generated twice at once | `features/fund/capital_commitment_concurrent_updates.feature` |
| H2 | Cancel while Zoho's recall notice lands | The Zoho document is sent; C1 is changed by another process after the cancellation loads it | Meera clicks Cancel eSignatures | "Document's eSignature(s) was cancelled"; document and both signers "cancelled"; no error report | Recall notice processed first | `features/core/zoho_esign.feature` |
| H3 | Transfer after unrelated activity on the folio | The transfer screen for C1 is open; a document is then uploaded to C1 | Meera transfers 100 units C1 → C2 | "Units transferred successfully"; "Another transfer is in progress" not shown | Transfer while the commitment was changed by unrelated activity | `features/fund/fund_unit.feature` |

#### Edge Cases

| # | Scenario | Given | When | Then | Spec scenario | Feature |
|---|---|---|---|---|---|---|
| E1 | Fund-wide run, one commitment changed mid-run | A fund-wide PPM run has loaded C1 and C2; C2 is changed by another process | The run reaches C2 (replacing its earlier PPM) | Both generated; "2 documents generated successfully"; no error email | Commitment updated while a generation run is in progress | `features/fund/capital_commitment_concurrent_updates.feature` |
| E2 | Signed/approved PPM still not replaced | C1 has an approved PPM | Generation runs | Existing refusal "Approved document already exists…" unchanged | — (regression; existing scenario "Only Unapproved Commitment Agreement is replaced") | `features/core/doc_gen.feature` (existing) |
| E3 | Two processes save different fields | C1 loaded twice as objects A and B | A saves one field (e.g. a custom-field value), B then saves a different field | Both saves succeed; both values persisted | Unrelated fields saved concurrently | `features/fund/capital_commitment_concurrent_updates.feature` |
| E4 | Document saved against an older commitment object | C1 loaded; C1 changed by another process | A document is created with that older C1 object as owner | Document saved; C1 `updated_at` moved forward | Document uploaded to a commitment that changed after it was loaded | `features/fund/capital_commitment_concurrent_updates.feature` |
| E5 | Fund ratios for one commitment changed during the run | Ratio inputs for C1 exist | Ratios run for C1 and C1 is changed by another process during the calculation | Completion notification; no error | Fund ratios calculated for a commitment that changed during the calculation | `features/fund/capital_commitment_concurrent_updates.feature` |
| E6 | Investing Entity statement saved to a changed commitment | C1's KYC has an "Investor Statement" template; C1 is changed by another process just before the statement is saved to it | Meera generates the statement from C1 with For = "Investing Entity" | "1 document generated successfully."; no error email; C1 has the statement in its Investor Statements folder | Investing Entity statement saved to a commitment that changed during generation | `features/fund/capital_commitment_concurrent_updates.feature` |

#### Error Cases

| # | Scenario | Given | When | Then (what the user sees, who is alerted) | Spec scenario | Feature |
|---|---|---|---|---|---|---|
| X1 | Zoho refuses the recall | Zoho will refuse "recall" | Meera cancels | "Error cancelling eSignature(s)"; nothing changed (unchanged behaviour) | — (regression; existing X25 "Recall refused") | `features/core/zoho_esign.feature` (existing) |
| X2 | Real generation error still reported | C1 has a corrupted PPM footer | Generation runs | Error email "completed with 1 errors" naming the footer (unchanged) | — (regression; existing "Footer error in Generating Commitment Agreement") | `features/core/doc_gen.feature` (existing) |
| X3 | Second transfer exceeds what the first left | C1 has 1,000 units; a transfer of 600 has completed | Meera transfers 600 more from C1 | Existing insufficient-units message; no units moved | Second transfer exceeds the units left by the first | `features/fund/fund_unit.feature` |

### Testing

Cucumber only. New `features/fund/capital_commitment_concurrent_updates.feature` (H1, E1, E3, E4, E5, E6)
with steps in a new `features/step_definitions/capital_commitment_concurrency_steps.rb`; H2 joins
`zoho_esign.feature` (reusing `zoho_fake` and a commitment-owned variant of the document step), H3/X3 join
`fund_unit.feature`. "Changed by another process" is simulated deterministically, never with threads or
sleeps: hold the object under test, then `CapitalCommitment.find(id).touch` — for H2/E5 from inside the
action via a one-shot `and_wrap_original`: H2 on the first `Document#update(esign_status: "cancelled")` (call
the original first, so the document's owner is already loaded, then touch — the 51.910 → 51.967 window
in the staging log; the signers' own saves leave the document unchanged and do not load the owner); E5 on
`FundRatiosJob#calc_fund_ratios` (with `XirrApi#xirr` stubbed, as the xirr_py service is not part of the suite); E6 on the template's `e_signatures_for`, which
`upload` calls after its `reload` and before `save!` (the 4 Dec production window). H1, H2,
E1, E3, E4, E5 and E6 must fail on the current code before the fix (proves the reproduction); H3 and X3 are
regression guards for the transfer and pass before and after. Every
scenario carries a `# <ID> — <spec scenario>` comment; code comments name the IDs they implement.

### Risks and open questions

- Lost update on the same column (two saves of one commitment within ms) → accepted; pre-May behaviour,
  no form ever detected it; totals are counter-maintained and unaffected.
- A future feature assumes `lock_version` works because the column exists → the model line documents
  that locking is deliberately off; dropping the column is a follow-up.
- Something outside the repo reads `lock_version` (BI export / reporting DB) → none found in app, lib,
  config or docs; the column keeps its last values, so a reader sees no error.
- Double-click generation still does double work → accepted; follow-up change.

| # | Open question | Current thinking | Status |
|---|---|---|---|
| 1 | Drop `capital_commitments.lock_version`? | Yes, in a later clean-up once this has been live for a release | Deferred |
| 2 | Block a second Generate while one is running for the same commitment + template? | Separate change | Deferred |

**FAQ**

| Question | Answer |
|---|---|
| Where do I start reviewing? | Card ③ (the one-line model change), then card ④⑤ (removed rescue), then the worked examples. |
| How do I verify in production? | Count `stale object: CapitalCommitment` in both boxes' `production.log` before/after release (baseline: ~11 since 1 Jul 2026). |
