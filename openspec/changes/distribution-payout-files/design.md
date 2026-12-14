# Distribution Payout Files — Design

> **Audience:** Engineering team.
> **Companion documents:** [Proposal](proposal.md) · [Spec](specs/funds/distribution-payout-files/spec.md) ·
> [Business rules (H/E/X)](business-rules.md) · [LLD](lld.md) · [Screen mocks](mocks/index.html)

> **Planning phase — no code changes.** This document explains HOW the proposal will be built.

> **Zoom one picture.** Part 1 draws the picture in plain words; Part 2 redraws it with real names; Part 3 has one
> card per box (①–⑧); Part 4 is reference material.

---

## Contents

- [1. The idea](#1-the-idea)
  - [What this adds](#what-this-adds)
  - [The idea in one picture](#the-idea-in-one-picture)
  - [Key concepts](#key-concepts)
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
  - [① Payout file format](#①-payout-file-format)
  - [② Second-person confirmation](#②-second-person-confirmation)
  - [③ Payments and LP bank details](#③-payments-and-lp-bank-details)
  - [④ Ready or left out](#④-ready-or-left-out)
  - [⑤ File writer](#⑤-file-writer)
  - [⑥ Payout batch](#⑥-payout-batch)
  - [⑦ Screens and approver alerts](#⑦-screens-and-approver-alerts)
  - [⑧ Mark completed](#⑧-mark-completed)
- [4. Reference](#4-reference)
  - [Class diagram](#class-diagram)
  - [Data model and schema changes](#data-model-and-schema-changes)
  - [Component contracts](#component-contracts)
  - [Notifications](#notifications)
  - [Cross-cutting concerns](#cross-cutting-concerns)
  - [Worked examples](#worked-examples)
  - [Testing](#testing)
  - [Risks and open questions](#risks-and-open-questions)
  - [Post-deploy steps](#post-deploy-steps)

---

## 1. The idea

### What this adds

- A fund-level **payout file format** (NACHA or a mapped bank template). Changes to it are confirmed by a second person, following the
  same awaiting → confirmed pattern as `BankDetailChange`.
- A **Download Payout File** action on an approved distribution. It checks each payment, writes the bank's file
  and records it as a **payout batch** that holds those payments until they are paid or the batch is cancelled.
- No money moves through CapHive. Completion goes through the existing `CapitalDistributionPaymentUpdate`, the
  same path as Mark Payments Completed.

### The idea in one picture

```mermaid
flowchart LR
    F["① Payout file format<br/>NACHA or bank template"]
    C["② Second person<br/>confirms the format"]
    L["③ Payments + LP bank details<br/>what to pay, where"]
    E["④ Ready or left out<br/>one reason per payment"]
    W["⑤ File writer<br/>NACHA or template file"]
    B["⑥ Payout batch<br/>file + payments held"]
    S["⑦ Screens + alerts<br/>preview, tab, emails"]
    M["⑧ Mark completed<br/>after the bank pays"]
    F -- "saved change" --> C
    C -- "active format" --> E
    L -- "payments, KYCs" --> E
    B -- "held payments" --> E
    E -- "ready rows" --> W
    W -- "file bytes" --> B
    B -- "batches" --> S
    S -- "ticked payments" --> M
    M -- "completed" --> L
```

### Key concepts

**How the concepts fit together**

```mermaid
flowchart TB
    subgraph SETUP["Set up once per fund"]
        PF["Payout file format"] --> K{"Kind"}
        K --> N["NACHA settings<br/>originator, routing source,<br/>account type map"]
        K --> T["Bank template<br/>sample file + column fillings"]
        PF --> ST["Format status<br/>awaiting / active"]
    end
    subgraph EVERY["Every distribution"]
        P["Payment"] --> R{"Ready?"}
        R -- "yes" --> RD["Ready row"]
        R -- "no" --> LO["Left out + reason"]
        RD --> PB["Payout batch<br/>open / closed / cancelled"]
    end
    ST -- "active only" --> R
    PB -- "open batch holds<br/>its payments" --> R
```

- The top box is the fund's one-off setup. It can't be used until a second person has confirmed it.
- The bottom box runs on every download: each payment is either ready or left out with one reason.
- A payout batch feeds back into the check: payments it holds are left out of the next file.

**Glossary**

| Concept | What it is, in one line | Example | Stored in |
|---|---|---|---|
| Payout file format | The fund's one setting for which bank file to write | Alpha Growth Fund I: NACHA | `payout_file_formats` |
| Kind | NACHA or Bank template | `nacha` | `payout_file_formats.kind` |
| NACHA file | US ACH text file, 94-character lines, record types 1/5/6/8/9 | `…-batch-1.ach` | Batch's stored file |
| ACH batch | A group inside a NACHA file sharing one SEC code; **not** a payout batch | PPD batch of 2 entries | Inside the file only |
| SEC code | NACHA's payment class: PPD = to people, CCD = to companies | Oak Trust LLC → CCD | Derived from `kyc_type` |
| Originator details | Fund's identity at its bank: routing, bank name, Company ID, company name, entry description | `021000021`, `1234567890` | `payout_file_formats` columns |
| Routing source | Which KYC value holds each LP's ABA routing number | Custom field `aba_routing_number` | `payout_file_formats.routing_source` |
| Account type map | Firm account type → Checking / Savings / Not ACH | "NRO Account" → Not ACH | `payout_file_formats.account_type_map` |
| Balancing debit | Optional debit to the fund's own account, equal to the credits | 27 entry for $650,000.00 | `offset_debit`, `offset_account_number` |
| Bank template | The bank's sample bulk-payment xlsx/csv | `bulk_ach_upload.xlsx` | `payout_file_formats.template_data` |
| Header row | Row of the template holding the column names | 1 | `header_row` |
| Column filling | What one template column gets: a CapHive value, a fixed value or blank | "Amount" ← Net payable | `column_mappings` |
| Fixed value | Same text on every row | "Payment Method" = `ACH` | Inside `column_mappings` |
| Format status | awaiting (changed, not confirmed) or active (confirmed) | awaiting | `payout_file_formats.status` |
| Maker | Who last saved the format | Meera Shah | `changed_by_id` |
| Confirmer | Second person who made it active | Anil Rao | `confirmed_by_id` |
| Only approver | The maker confirmed because nobody else could | false | `only_approver` |
| Ready | Payment that goes into the next file | Meera Shah, $400,000.00 | Not stored (worked out) |
| Left out | Payment kept out of the file, with the first matching reason | Blue Pine — bank change awaiting | Not stored |
| Effective date | Date the bank should pay | Dec 11, 2026 | `payout_batches.effective_date` |
| Payout batch | One download: its number, file, held payments, total | Batch #1, 3 payments | `payout_batches` |
| Batch item | One payment as it was written into a batch | Meera, 021000021, ••4421, $400,000.00 | `payout_batch_items` |
| Open / Closed / Cancelled | Batch states: holding payments / all paid / given up | Batch #1 Cancelled | `status` (open, cancelled); Closed derived |

#### Format confirmation — maker–checker on the payout format

- **What:** every saved change makes the format **awaiting**; another approver confirms it to make it **active**.
- **Why:** a column filled with a fixed account number would pay every LP into one account. One person must not be able to
  set that up and use it alone (Security item 18).

| Kind / trigger | What it does | Example |
|---|---|---|
| First save | Creates the format, awaiting | Meera picks NACHA, saves |
| Any later save | Back to awaiting, confirmation cleared | Meera changes the entry description |
| Confirm (another approver) | Active, confirmer recorded | Anil confirms |
| Confirm (only approver) | Active, `only_approver` = true | Meera at a one-approver firm |

**What it does NOT cover:** downloading a file, cancelling a batch and marking payments completed are one-person
actions, as Mark Payments Completed is today. The bank's own release approval is the second person for the money
itself.

```mermaid
sequenceDiagram
    actor M as Meera (maker)
    participant App as CapHive
    actor A as Anil (approver)
    M->>App: Save NACHA settings
    App->>App: status = awaiting, changed_by = Meera
    App-->>A: Email + bell "needs a second approver"
    M->>App: Download Payout File
    App-->>M: Refused - awaiting confirmation
    A->>App: Confirm Format (popup lists changes)
    App->>App: status = active, confirmed_by = Anil
    M->>App: Download Payout File
    App-->>M: Preview
```

**Rules**
- A confirmer needs the Approver role and fund update rights, and must not be the maker, unless they are the only approver.
- A save of identical values does not create a change. This is checked by comparing attributes before saving, so no
  confirmation is needed.
- There is no "reject" state. The approver tells the maker, who edits and saves again. Every save and confirm is audited (`audited`).

#### Payout batch — what a download holds

- **What:** the record of one download, numbered per distribution from 1.
- **Why:** a payment in an **open** batch is left out of the next file, so two uploads can't pay an LP twice.

| Kind / trigger | What it does | Example |
|---|---|---|
| Download | Creates Batch #n, open, holding its ready payments | Batch #1: 3 payments |
| All its payments completed | Shows **Closed** (derived, nothing stored) | Batch #2 after Mark Completed |
| Cancel with a reason | **Cancelled**: stops holding its not-completed payments | "Oak Trust returned R03" |

**What it does NOT cover:** whether the bank really paid. That is only known when someone marks the payments completed.

```mermaid
sequenceDiagram
    actor M as Meera
    participant App as CapHive
    participant Bank
    M->>App: Download (3 ready)
    App-->>M: Batch #1 file
    M->>Bank: Upload file
    Bank-->>M: Oak Trust returned R03
    M->>App: Batch #1 › Mark Completed (untick Oak Trust)
    M->>App: Batch #1 › Cancel "Oak Trust returned R03"
    M->>App: Download again later
    App-->>M: Batch #2 file (Oak Trust only)
```

**Rules**
- Cancel needs 10–500 characters of reason. A Closed or Cancelled batch can't be cancelled.
- A Cancelled batch keeps its file and its items. Only the hold on its payments ends.
- Download again returns the stored file. It never regenerates it.

### Walkthrough: one example, start to finish

**Setup:** Alpha Growth Fund I (USD). Firm Approvers: Meera Shah (fund admin + Approver) and Anil Rao. Distribution
"Q3 2026 Income", approved, 6 payments, net payable $1,250,000.00 in total. Full figures are in
[business-rules.md › Shared setup](business-rules.md#shared-setup).

**Legend:** format status and each batch's state are listed one per line. **Bold** = changed by this row.

| # | When | What happens | Behind the scenes | Result |
|---|---|---|---|---|
| 1 | Dec 10, 09:00 | Meera saves NACHA settings | the format (①) stores them; the confirmation (②) sets awaiting; the alerts (⑦) email Anil | **Format: awaiting**<br>Batches: none |
| 2 | 09:05 | Meera tries Download Payout File | the policy behind the screens (⑦) refuses: format not active | Same as row 1 |
| 3 | 09:30 | Anil confirms | the confirmation (②) sets active, confirmer Anil | **Format: active**<br>Batches: none |
| 4 | 10:00 | Meera opens the preview | the check (④) reads payments + KYCs (③): 3 ready, 3 left out | Format: active<br>Batches: none |
| 5 | 10:01 | Meera downloads, effective Dec 11 | the batch (⑥) locks the distribution, re-checks (④), the writer (⑤) writes NACHA, stores file + items | Format: active<br>**Batch #1: open (3)** |
| 6 | 10:02 | Meera double-clicks Download | the batch (⑥) re-checks under the lock: nothing ready | Same as row 5 |
| 7 | Dec 14 | Bank returns Oak Trust (R03) | outside CapHive | Same as row 5 |
| 8 | Dec 14 | Meera: Batch #1 › Mark Completed, unticks Oak Trust | the completion job (⑧) runs `CapitalDistributionPaymentUpdate` for Meera Shah and R. Iyer | Format: active<br>**Batch #1: open (2 of 3 completed)** |
| 9 | Dec 14 | Meera cancels Batch #1 "Oak Trust returned R03" | the batch (⑥) sets cancelled; Oak Trust is no longer held | Format: active<br>**Batch #1: cancelled** |
| 10 | Dec 15 | Oak Trust's corrected KYC is confirmed; Meera downloads | the check (④) finds Oak Trust ready; Blue Pine still has an awaiting bank change and stays left out | Format: active<br>Batch #1: cancelled<br>**Batch #2: open (1), $350,000.00** |

**Snapshot at row 4 (the preview):** see the [proposal mockup](proposal.md#what-you-see) and
[mocks/download-popup.html](mocks/download-popup.html).

**What to notice**
- The check (④) runs twice: once for the preview and again under the lock at download, so the file always matches
  the state at the moment of the click (row 6).
- Cancel ends the hold but keeps history. Batch #1's file is still downloadable after row 9.
- Completion never happens on download. Row 8 is a separate, deliberate step.
- The second-person rule protects the *format*. KYC bank details already have their own (row 10 relies on it).

### Key ideas

| # | Idea | In one line | Card |
|---|---|---|---|
| 1 | One format per fund, confirmed by a second person | Active only after another approver confirms | [①](#①-payout-file-format), [②](#②-second-person-confirmation) |
| 2 | One check, two uses | Same `PayoutEligibility` for preview and download | [④](#④-ready-or-left-out) |
| 3 | Writers are plain | NACHA writer and template writer take rows, return bytes | [⑤](#⑤-file-writer) |
| 4 | Batches hold payments | Open batch = left out next time | [⑥](#⑥-payout-batch) |
| 5 | Completion reuses today's path | Same update as ticking Completed | [⑧](#⑧-mark-completed) |

**FAQ**

| Question | Answer |
|---|---|
| Does anything block users today? | No. Without a format nothing changes, and the Payments tab and Excel export are untouched. |
| Why not just add columns to the existing Excel export? | Banks don't accept it, and it records nothing, so double payment stays possible. |
| Why can one person download? | The file moves no money. The bank's release is the money's second person, and the download alerts the approvers. |
| What if a KYC changes between preview and download? | The download re-checks under a lock and writes what it finds then (E-rows in § 4). |

---

## 2. The same picture with real names

### Picture

```mermaid
flowchart LR
    classDef new fill:#d4edda,stroke:#2e7d32,color:#000
    classDef mod fill:#fff3cd,stroke:#b8860b,color:#000
    classDef reuse fill:#eceff1,stroke:#90a4ae,color:#000
    F["① PayoutFileFormat<br/>PayoutFileFormatsController<br/>TemplateColumnReader<br/><i>stores the fund's format</i>"]:::new
    C["② PayoutFileFormatPolicy#confirm?<br/>PayoutFileFormat#confirm!<br/><i>makes a change active</i>"]:::new
    L["③ CapitalDistributionPayment<br/>InvestorKyc, FormCustomField<br/>BankDetailChange.awaiting<br/><i>payments and bank details</i>"]:::reuse
    E["④ PayoutEligibility<br/><i>ready or left out, with reason</i>"]:::new
    W["⑤ NachaFileWriter<br/>BankTemplateWriter<br/><i>rows in, bytes out</i>"]:::new
    B["⑥ PayoutBatch, PayoutBatchItem<br/>PayoutBatchCreate<br/><i>locks, writes, stores, holds</i>"]:::new
    S["⑦ PayoutBatchesController, views<br/>capital_distributions/show + _details<br/>PayoutFileNotifier, PayoutNotifyJob<br/><i>preview, tab, approver alerts</i>"]:::mod
    M["⑧ PayoutBatchCompleteJob<br/>CapitalDistributionPaymentUpdate<br/><i>completes ticked payments</i>"]:::mod
    F -- "after_commit<br/>status=awaiting" --> C
    C -- "PayoutFileFormat<br/>active?" --> E
    L -- "payments +<br/>kyc rows" --> E
    B -- "held_payment_ids" --> E
    E -- "Result#ready" --> W
    W -- "String bytes" --> B
    B -- "PayoutBatch rows" --> S
    S -- "payment_ids" --> M
    M -- "completed=true" --> L
    click F "#①-payout-file-format" "Open card ①"
    click C "#②-second-person-confirmation" "Open card ②"
    click L "#③-payments-and-lp-bank-details" "Open card ③"
    click E "#④-ready-or-left-out" "Open card ④"
    click W "#⑤-file-writer" "Open card ⑤"
    click B "#⑥-payout-batch" "Open card ⑥"
    click S "#⑦-screens-and-approver-alerts" "Open card ⑦"
    click M "#⑧-mark-completed" "Open card ⑧"
```

Colour = footprint: **green** new, **amber** modified (existing views and menus get one entry each; ⑧ reuses
the update operation unchanged and adds a job), **grey** reused unchanged. Files are listed in [lld.md File Map](lld.md#file-map).

### What each box does

| # | Box | Real parts | What it does | When it runs | What it decides | Details |
|---|---|---|---|---|---|---|
| ① | Payout file format | `PayoutFileFormat`, `PayoutFileFormatsController#edit/update/template_columns`, `TemplateColumnReader` | Stores kind, NACHA settings, template + fillings | Request | Valid settings? | [card ①](#①-payout-file-format) |
| ② | Confirmation | `PayoutFileFormatPolicy#confirm?`, `PayoutFileFormat#confirm!`, `#confirm` action | Awaiting → active | Request | Who may confirm | [card ②](#②-second-person-confirmation) |
| ③ | Payments + bank details | `CapitalDistributionPayment`, `CapitalCommitment#investor_kyc`, `InvestorKyc`, `FormCustomField.payout_keys_for`, `BankDetailChange.awaiting` | Source data (unchanged) | — | — | [card ③](#③-payments-and-lp-bank-details) |
| ④ | Ready or left out | `PayoutEligibility.call(distribution, format)` | One row per payment: ready or reason | Preview + inside the download lock | First matching reason | [card ④](#④-ready-or-left-out) |
| ⑤ | File writer | `NachaFileWriter`, `BankTemplateWriter`, `PayoutFileWriter.for(format)` | Rows → file bytes + file name | Inside the download | Layout only | [card ⑤](#⑤-file-writer) |
| ⑥ | Payout batch | `PayoutBatch`, `PayoutBatchItem`, `PayoutBatchCreate` (Trailblazer op) | Lock, re-check, write, store, record items, security event | Request (download) | Batch number, nothing-ready refusal | [card ⑥](#⑥-payout-batch) |
| ⑦ | Screens + alerts | `PayoutBatchesController`, `capital_distributions/show` (Actions), `_details` (tab), `funds/_card_actions_menu`, `PayoutFileNotifier`, `PayoutFileMailer`, `PayoutNotifyJob` | Preview popup, tab, batch view, approver emails | Request / Sidekiq | Who is alerted | [card ⑦](#⑦-screens-and-approver-alerts) |
| ⑧ | Mark completed | `PayoutBatchCompleteJob` → `CapitalDistributionPaymentUpdate`, `journey_progress!` | Completes ticked payments with the effective date | Sidekiq | Skips already-completed | [card ⑧](#⑧-mark-completed) |

### One run, end to end

```mermaid
sequenceDiagram
    actor U as Meera
    participant PBC as PayoutBatchesController
    participant Pol as PayoutBatchPolicy
    participant Op as PayoutBatchCreate
    participant Elg as PayoutEligibility
    participant Wr as NachaFileWriter
    participant DB as payout_batches + items
    participant Job as PayoutNotifyJob
    U->>PBC: GET new (preview popup)
    PBC->>Pol: authorize new?
    PBC->>Elg: call(distribution, format)
    Elg-->>PBC: ready 3 / left out 3
    PBC-->>U: popup (turbo frame)
    U->>PBC: POST create (effective_date)
    PBC->>Pol: authorize create?
    PBC->>Op: call(distribution, user, effective_date)
    Op->>Op: distribution.with_lock
    Op->>Elg: call again (under lock)
    Op->>Wr: write(rows, settings)
    Wr-->>Op: bytes + file name
    Op->>DB: batch #1 + 3 items + stored file
    Op->>Op: SecurityEvents.record data.exported
    Op-->>Job: perform_later(batch_id) after commit
    PBC-->>U: send_data file
    Job-->>Job: claim approvers_notified_at, notify Anil
```

### Lifecycles

**Payout file format** (stored `status`):

```mermaid
stateDiagram-v2
    [*] --> awaiting: first save
    awaiting --> active: confirm!<br/>(other approver)
    awaiting --> active: confirm!<br/>(only approver)
    active --> awaiting: any save<br/>with changes
    awaiting --> awaiting: save again
```

**Payout batch** (`open` and `cancelled` stored; `closed` derived = open with every item's payment completed or deleted):

```mermaid
stateDiagram-v2
    [*] --> open: download
    open --> closed: all payments<br/>completed (derived)
    closed --> open: a payment<br/>un-completed
    open --> cancelled: cancel!<br/>with reason
```

- `closed → open` happens when someone unticks Completed on a payment by hand. The batch then holds that payment
  again, which is correct: it was in a file and may already have been paid.

### What users see

**At a glance**

| Where in CapHive | Today | After this change | Who sees it |
|---|---|---|---|
| Fund › Actions | No payout entry | **Payout File Format** | Fund updaters |
| Fund › Payout File Format | — | New settings page (FormCard) | Fund updaters; Confirm for approvers |
| Distribution › Actions | Approve, Mark Payments Completed… | **Download Payout File** | Distribution updaters |
| Distribution popup | — | Preview: ready / left out, effective date | Distribution updaters |
| Distribution tabs | Payments, Notification, Workflow | **Payout Files** | Distribution updaters |
| Email + bell | — | Format needs confirmation; File downloaded | Fund approvers |

**Main everyday journey (download):**

```
Distribution: Q3 2026 Income                                     [Edit] [Delete] [Actions ▾] ①
                                                                     │ Approve
                                                                     │ Mark Payments Completed
                                                                     │ ⬇ Download Payout File  ②
 Payments | Notification | Workflow | Payout Files ④
 ┌─ Download Payout File ─────────────────────────────── ③ ┐
 │ Format: NACHA · confirmed by Anil Rao                    │
 │ Effective date [12/11/2026]                              │
 │ Will be in this file — 3 · $1,000,000.00                 │
 │ Left out — 3 · $250,000.00 (reason per row)              │
 │                       [Cancel] [Download File (3)]       │
 └──────────────────────────────────────────────────────────┘
```

| Step | The user… | They see |
|---|---|---|
| ① | opens Actions | the new item, enabled or greyed with its reason as a tooltip |
| ② | clicks Download Payout File | the popup loads in a turbo frame |
| ③ | checks the lists and date, clicks Download File | the browser downloads the file; the popup closes |
| ④ | (automatically) | the Payout Files tab frame reloads and shows Batch #1 Open |

Full HTML mocks: [mocks/index.html](mocks/index.html).

**Screen standards**

| Screen | Kind | Copies | Breadcrumbs | Tabs (lazy pills) | Turbo (frames / streams per action) | Stats cards (= grid totals) | Filter + search | Actions (header + Actions dropdown) | Help | Full width |
|---|---|---|---|---|---|---|---|---|---|---|
| Fund › Payout File Format | form | `FormCard` as in `fund_unit_settings` form; kind radios like `capital_calls/_form` | Funds › Alpha Growth Fund I › Payout File Format | none | kind switch = Stimulus show/hide; template upload = turbo_stream replacing the mapping table; save/confirm = full redirect | none | none | Save · Confirm Format (header buttons) | title ⓘ tooltip, field `form-text`, status badge, example row | container-fluid |
| Confirm Format popup | modal | `investor_kycs/_request_updates_modal` action-summary cards | — | — | form submit → redirect | — | — | Cancel · Confirm | 3–4 cards | — |
| Download Payout File popup | modal | `_request_updates_modal` header/footer; tables as `capital_distribution_payments/_index` | — | — | `turbo_frame_tag "modal"` GET new; POST create `data-turbo=false` → file; Stimulus reloads tab frame | Two totals = sums of the two lists | none | Cancel · Download File (n) | tooltip on Effective date; empty state "Nothing ready to pay" | modal-xl |
| Distribution › Payout Files tab | index (in tab) | `capital_distributions/_details` pill + lazy frame; table as `capital_calls/_index` (`table table-bordered dataTable action_table hover`) | — | new pill "Payout Files" | lazy `turbo_frame_tag "payout_batches_frame"` | none (few rows) | none | View button per row | empty state: "No payout files yet — Actions › Download Payout File" | inherits |
| Payout batch (show) | show in tab frame | `capital_calls/_show` card sections | inherits | — | cancel / complete answer `turbo_stream` replacing `dom_id(batch)`; HTML redirect fallback | Total = sum of items | none | Download again · Mark Completed · Cancel Batch | status badge tooltip | inherits |
| Mark Completed / Cancel Batch popups | modal | action-summary cards; ticks as `capital_distribution_payments` bulk | — | — | submit → turbo_stream | — | — | Cancel · Confirm | cards | — |

- Badges use `badge bg-X-subtle text-X` with a `ti` icon: Active = success, Awaiting = info, No format = secondary,
  Open = info, Closed = success, Cancelled = secondary.
- One icon per concept: format `ti-file-settings`, payout file/batch `ti-file-dollar`, download `ti-download`,
  cancel `ti-ban`, complete `ti-checks`.

### Design decisions

**At a glance**

| # | Decision | Why, in one line |
|---|---|---|
| D1 | One `payout_file_formats` row per fund, new table | Additive; no change to `funds` |
| D2 | Bank template fillings as a JSON list with an allowlisted source catalogue | Config as data, no code per bank, no `send` on user strings |
| D3 | Second-person confirmation as status columns on the format, mirroring `BankDetailChange` | Same rule people already know |
| D4 | Routing source = `ifsc_code` or a bank-code payout field key | Reuses the payout-field mark, so bank-change control applies |
| D5 | One `PayoutEligibility` service for preview and download | One rule list, one order of reasons |
| D6 | Own `NachaFileWriter`, no gem | 5 record types, golden-file tested; avoids a dependency |
| D7 | `BankTemplateWriter` on rubyXL (xlsx) and stdlib CSV | rubyXL already in the Gemfile and keeps header-block styling |
| D8 | Batch creation under `capital_distribution.with_lock`, re-checking inside | Stops two clicks or two users double-paying |
| D9 | Batch items snapshot name/routing/last 4/amount; payment FK not enforced | Deleted payments stay visible; no change to `CapitalDistributionPayment` |
| D10 | Closed is derived, not stored | No callbacks on the payment model |
| D11 | Mark Completed in a Sidekiq job calling `CapitalDistributionPaymentUpdate` | Same path as today; distributions can have thousands of payments |
| D12 | Files stored with `FileUploader`, served only through authorized actions | No public URLs for files with full account numbers |

#### D1. One format per fund, in a new table

- **Problem:** the format belongs to the fund (each fund has its own bank account), but `funds` is an existing model
  we don't want to change. Alpha Growth Fund I banks at First Bank of Austin; Fund II may bank elsewhere.
- **Decision:** a `payout_file_formats` table with a unique `fund_id`, looked up with
  `PayoutFileFormat.for_fund(fund)`. `Fund` gets no association.
- **Why:**
  - Additive: no migration on `funds`, nothing to flag on an existing model.
  - Settings are typed columns, so they're validated like any form.
- **Not chosen:** `funds.json_fields`. That holds the fund's custom fields, is shown on fund screens, and has no
  validation or audit.
- **Where:** `PayoutFileFormat`, `payout_file_formats`.

#### D2. Template fillings as data with an allowlisted catalogue

- **Problem:** every bank's template differs ("Payee Name" vs "Beneficiary"), and we must not ship code per bank or
  evaluate user-typed paths.
- **Decision:** `column_mappings` is a JSON array of `{column, source, value, format}`. `source` must be a key of
  `PayoutSources::CATALOGUE` (`investor_name`, `investing_entity`, `account_number`, `routing`, `account_type`,
  `bank_name`, `net_payable`, `effective_date`, `folio_id`, `distribution_title`, `fund_name`, `fixed`, `blank`).
  Each key maps to a lambda over a prepared row, never to `send`.
- **Why:**
  - Any bank works by uploading its sample (Q1 answered by the user).
  - The catalogue is the allowlist (Security items 4 and 13).
- **Not chosen:** per-bank presets, since the user chose mapping. Free-text dotted paths would be the `send` risk.
- **Where:** `PayoutSources`, `PayoutFileFormat#column_mappings`, `BankTemplateWriter`.

#### D3. Confirmation as status on the format

> **Removed 2026-12-09 (user decision).** A saved format is active at once: there is no Confirm Format button,
> popup, "awaiting" state or "needs a second approver" alert any more. See business-rules.md § 2 for the
> worked examples this retired. Kept: who changed the format
> and when, and its audit history. `status`, `confirmed_by_id`, `confirmed_at`, `only_approver` stay as unused
> columns (no migration).


- **Problem:** a single admin could fill "Account No" with a fixed value and download.
- **Decision:** `status` (`awaiting`/`active`), `changed_by_id`, `changed_at`, `confirmed_by_id`, `confirmed_at`,
  `only_approver`. A save with changes sets awaiting. `PayoutFileFormatPolicy#confirm?` holds the rule: Approver role +
  fund update + (not maker, or no other approver).
- **Why:**
  - It's the same shape and wording as `BankDetailChange` (awaiting / confirmed / only approver).
  - It's simple: one row and `audited` gives the history.
- **Not chosen:** a separate change-request table with versions. That's more than one row of state needs, and
  `audited` already keeps every before → after.
- **Where:** `PayoutFileFormat`, `PayoutFileFormatPolicy`.

#### D4. Routing source reuses payout fields

- **Problem:** US KYCs keep SWIFT in `ifsc_code`. ACH needs ABA, and the user chose a payout custom field.
- **Decision:** `routing_source` is `"ifsc_code"` or `"field:<name>"`, where `<name>` must be a key returned by
  `FormCustomField.payout_keys_for(<firm's KYC form type ids>)` with `kind: "code"`. Values are read from
  `InvestorKyc#json_fields[name]`.
- **Why:**
  - A marked field already follows the bank-change rules, so `BankDetailChange.awaiting` covers routing edits too.
  - `InvestorKyc` stays unchanged (user decision).
- **Not chosen:** a new `aba_routing_number` column (the user declined it).
- **Where:** `PayoutFileFormat#routing_source`, `PayoutEligibility#routing_for`.

#### D5. One eligibility service

- **Problem:** the preview and the file must agree, and the reasons have a fixed order (spec).
- **Decision:** `PayoutEligibility.call(distribution, format)` returns a `Result` with `ready` and `left_out` rows (with
  reason) and both totals. The preview and `PayoutBatchCreate` both call it.
- **Why:** there's one place for the 9 reasons, and the tests prove the order once.
- **Not chosen:** separate checks in the view and the writer, which would drift.
- **Where:** `PayoutEligibility`.

#### D6. Own NACHA writer

- **Problem:** NACHA is fixed-width, with hashes and control totals. We need one, and only for credits (plus an optional offset debit).
- **Decision:** `NachaFileWriter` (one class, about 150 lines), tested against golden files in `test/fixtures/payout_files/`.
- **Why:**
  - Five record types, and the spec is stable.
  - A gem's API covers far more than we use, and it would be a new dependency to keep up to date.
- **Not chosen:** the `ach` gem. It's reasonable, but a new dependency for about 150 lines of formatting.
- **Where:** `NachaFileWriter`.

#### D7. Template writer on rubyXL and CSV

- **Problem:** the file must look like the bank's template (preamble rows, header styles) or the portal may reject it.
- **Decision:** `BankTemplateWriter` opens the stored template with rubyXL, deletes rows below the header row and
  writes data rows. CSV templates go through Ruby's `CSV` (copy the lines up to the header, then the rows).
- **Why:** rubyXL is already a dependency, and it reads and writes in place, keeping the header block's styles.
- **Not chosen:** caxlsx, which only writes, so header styles would be lost. Roo only reads.
- **Where:** `BankTemplateWriter`, `TemplateColumnReader`.

#### D8. Lock and re-check on download

- **Problem:** two clicks or two users at the same moment could put the same LP in two files.
- **Decision:** `PayoutBatchCreate` runs inside `capital_distribution.with_lock`. It re-runs `PayoutEligibility`,
  takes `MAX(number)+1`, and inserts the batch and items in the same transaction. A unique index on
  `[capital_distribution_id, number]` backs this up.
- **Why:** the lock is one row lock on a small table, the same as other distribution actions.
- **Not chosen:** a unique index on open items per payment. "Open" lives on the batch, and MySQL has no partial
  unique index.
- **Where:** `PayoutBatchCreate`.

#### D9. Snapshot items; no FK to payments

- **Problem:** payments can be deleted (regenerate payments) after being in a file. The batch must still show what was paid.
- **Decision:** `payout_batch_items` stores `investor_name`, `routing_number`, `account_last4`, `amount_cents`, `sec_code`
  and a plain `capital_distribution_payment_id` (indexed, no FK). A missing payment reads as "Payment deleted".
- **Why:** no `dependent:` change on `CapitalDistributionPayment` (an existing model), and history stays truthful.
- **Not chosen:** `has_many …, dependent: :nullify` on the payment, which is an existing-model change and adds a query per delete.
- **Where:** `PayoutBatchItem`.

#### D10. Closed is derived

- **Problem:** "closed" depends on payments that are completed elsewhere (by hand, or by bulk Mark Payments Completed).
- **Decision:** `PayoutBatch.with_progress` = one grouped query, counting items and counting items whose payment is
  completed or missing. Closed = open and both counts equal.
- **Why:** no callback on `CapitalDistributionPayment`, and the status can never go stale.
- **Not chosen:** a stored closed status updated by a payment callback, which changes an existing model and can get out of step.
- **Where:** `PayoutBatch`.

#### D11. Completion in a job, through the existing update

- **Problem:** a batch can hold thousands of payments, and completion must behave exactly like today's (roll-ups,
  journey, investor emails).
- **Decision:** `PayoutBatchCompleteJob.perform_later(batch_id, payment_ids, user_id)` loads the batch's
  not-completed payments limited to `payment_ids` with `find_each`. It sets `completed = true` and
  `payment_date = batch.effective_date`, then calls `CapitalDistributionPaymentUpdate`, and finally
  `journey_progress!(actor:)`.
- **Why:**
  - It's the same calls as `CapitalDistributionsController#payments_completed`.
  - The job is idempotent: completed payments are skipped on retry.
- **Not chosen:** completing inside the request, which is slow for large batches (memory: expensive work in jobs).
- **Where:** `PayoutBatchCompleteJob`.

#### D12. Stored files, authorized serving

- **Problem:** the payout file holds full account numbers.
- **Decision:** `PayoutBatch` includes `FileUploader::Attachment(:file)` and `PayoutFileFormat` includes
  `FileUploader::Attachment(:template)`. Both are served by `send_data` from authorized actions (`download`,
  `template`) and are never linked by storage URL. Each serve is recorded as `data.exported`.
- **Why:** the existing uploader and storage, plus a security event for every export.
- **Not chosen:** storing the file as a `Document` in the distribution folder. Document access rules could expose it to investors.
- **Where:** `PayoutBatch`, `PayoutBatchesController#download`.

**FAQ**

| Question | Answer |
|---|---|
| Why no `has_one` on `Fund`? | D1: no existing-model change. `PayoutFileFormat.for_fund` is one query. |
| Why not regenerate the file on Download again? | The format or KYCs may have changed. The bank got the old file, so we must show exactly that. |
| Why is the template writer not a gem? | It's about 60 lines over rubyXL, which we already use. |
| What if the bank wants CRLF line endings in NACHA? | The writer uses `\n`. Most banks accept it, and a CRLF option is listed under open questions. |

---

## 3. One card per box

### ① Payout file format

The fund's single format row, its settings page, and the reader that lists a template's columns.

| Owns | Reads / receives | Produces |
|---|---|---|
| `payout_file_formats` row, template file | Form params, uploaded template, firm's KYC account types (`entity_setting.kyc_bank_account_types` or the KYC form's default list), payout keys | Validated format, status awaiting |

**Routes**

| Verb and path | Action | Does | Responds with |
|---|---|---|---|
| GET `/funds/:fund_id/payout_file_format/edit` | `edit` | Builds or loads the format | FormCard page |
| PATCH `/funds/:fund_id/payout_file_format` | `update` | Saves; sets awaiting if changed | Redirect + flash |
| POST `/funds/:fund_id/payout_file_format/template_columns` | `template_columns` | Reads an uploaded template's header row | turbo_stream replacing `#payout_mapping_table` |
| GET `/funds/:fund_id/payout_file_format/template` | `template` | Downloads the stored template | File |
| PATCH `/funds/:fund_id/payout_file_format/confirm` | `confirm` | See ② | Redirect |

**Validation flow**

```mermaid
flowchart TD
    S["update params"] --> K{"kind"}
    K -- "nacha" --> U{"fund currency<br/>USD?"}
    U -- "no" --> R1["refuse: USD only"]
    U -- "yes" --> N["routing checksum, lengths,<br/>routing_source in payout keys,<br/>map values in checking/savings/none"]
    K -- "bank_template" --> T["file type/size, header row<br/>has 2+ names,<br/>each source in CATALOGUE,<br/>net_payable + account_number mapped"]
    N --> C{"changed?"}
    T --> C
    C -- "no" --> OK["no status change"]
    C -- "yes" --> AW["status awaiting,<br/>changed_by, clear confirmer,<br/>approvers_notified_at nil"]
```

**Build notes**
- `TemplateColumnReader.call(io, ext, header_row)` → `{columns:, preamble_rows:}`. It reads only the first 20 rows (no
  full-sheet load). xlsx uses rubyXL, csv uses `CSV.foreach` stopping at row 20.
- The account-type list is the KYC form's: `entity_setting.kyc_bank_account_types` split on commas, else the
  default list in `investor_kycs/_form`. That list moves to a constant `InvestorKyc::DEFAULT_BANK_ACCOUNT_TYPES`
  read by both. This is a one-line move in an existing view/model, flagged under Risks.
- Example row: the first payment of the fund's latest approved distribution, run through `PayoutSources` (one query
  with includes).

**Worked examples:** H1–H6, E1–E16, X1–X16 ([business-rules § 1](business-rules.md#1-format-setup--phase-1)); query budget E81.

**FAQ**

| Question | Answer |
|---|---|
| Why can't NACHA be used for an INR fund with USD LPs? | Amounts are fund-currency net payable. A currency-converting file is out of scope. |
| What if the firm later adds an account type? | It's missing from the map, so it counts as Not ACH until someone maps it. That edit is a change and needs confirming. |
| Can a template have two Amount columns? | Yes. Each column has its own filling. |

### ② Second-person confirmation

The rule and action that turn an awaiting format active. New to this? Read
[Format confirmation](#format-confirmation--makerchecker-on-the-payout-format) first.

| Owns | Reads / receives | Produces |
|---|---|---|
| `status`, `confirmed_by_id`, `confirmed_at`, `only_approver` | Current user's roles, fund update rights, other approvers | Active format, audit row |

**Role → access**

| User | Edit/save | Confirm |
|---|---|---|
| Fund updater, not Approver | ✓ | ✗ |
| Approver + fund updater, not maker | ✓ | ✓ |
| Maker, other approver exists | ✓ | ✗ (greyed, tooltip) |
| Maker, only approver | ✓ | ✓ (recorded only_approver) |
| Approver without fund update | ✗ | ✗ |
| Other firm / investor | ✗ | ✗ (policy_scope by `entity_id`) |

```mermaid
flowchart TD
    A["confirm?"] --> B{"FundPolicy#update?"}
    B -- "no" --> N["refuse"]
    B -- "yes" --> C{"has_cached_role?<br/>(:approver)"}
    C -- "no" --> N
    C -- "yes" --> D{"status awaiting?"}
    D -- "no" --> N
    D -- "yes" --> E{"user = changed_by?"}
    E -- "no" --> Y["allow"]
    E -- "yes" --> F{"other approver<br/>who may update fund?"}
    F -- "yes" --> N
    F -- "no" --> Y2["allow, only_approver"]
```

- "Other approver": users of the fund's entity with the Approver role, active, not the maker, whose
  `FundPolicy#update?` holds. Memoised per request, stopping at the first match (same approach as
  `InvestorKycPolicy#other_kyc_approver?`).
- The popup's cards come from `PayoutFileFormat#pending_changes`: the latest audit's `audited_changes` rendered as
  old → new, plus every fixed value in `column_mappings`.

**Worked examples:** H7–H10, E17–E23, X17–X20 ([business-rules § 2](business-rules.md#2-format-confirmation--phase-1)).

**FAQ**

| Question | Answer |
|---|---|
| Why not reuse `maker_checker_allows?` (the entity setting)? | That setting is about distribution figures. Payout redirection is always two-person, like bank changes. |
| Can confirmation be withdrawn? | Any save returns it to awaiting. There is no separate "unconfirm". |

### ③ Payments and LP bank details

Existing data, read and never written (except by ⑧ through the existing update).

| Owns | Reads / receives | Produces |
|---|---|---|
| Nothing new | `capital_distribution_payments` (id, net_payable_cents, completed, folio_id, capital_commitment_id), `investor_kycs` (full_name, kyc_type, bank_name, bank_account_number, bank_account_type, ifsc_code, json_fields), `bank_detail_changes.awaiting` | Rows for ④ |

- One query each: payments `includes(capital_commitment: :investor_kyc)`, and awaiting KYC ids from
  `BankDetailChange.awaiting.where(investor_kyc_id: ids).distinct.pluck(:investor_kyc_id)` (with `unscope(:order)`; memory:
  SQLite hides MySQL DISTINCT/ORDER).

**Worked examples:** covered through ④ (E24–E42).

**FAQ**

| Question | Answer |
|---|---|
| Is `investing_entity` the KYC full name? | Yes. `full_name` is "Investing Entity" in the payments export. Investor name is `investor_name` on the payment. |

### ④ Ready or left out

The core rule: one row per payment, ready or left out with the first matching reason (9 reasons; the last three are NACHA only).

| Owns | Reads / receives | Produces |
|---|---|---|
| The 9 reasons and their order | ③ rows, format (kind, routing_source, account_type_map), open-batch held ids from ⑥ | `Result(ready:, left_out:, ready_total_cents:, left_out_total_cents:)` |

```mermaid
flowchart TD
    P["payment"] --> A{"completed?"}
    A -- "yes" --> R1["Already completed"]
    A -- "no" --> B{"held by<br/>open batch?"}
    B -- "yes" --> R2["Already in open Batch #n"]
    B -- "no" --> C{"net payable<br/>> 0 (truncated)?"}
    C -- "no" --> R3["Nothing to pay"]
    C -- "yes" --> D{"KYC present?"}
    D -- "no" --> R4["No KYC on this folio"]
    D -- "yes" --> E{"awaiting<br/>bank change?"}
    E -- "yes" --> R5["Bank change awaiting<br/>a second approver"]
    E -- "no" --> F{"account number ok?<br/>(NACHA: 4-17 alnum)"}
    F -- "no" --> R6["Account number<br/>missing / invalid"]
    F -- "yes" --> G{"NACHA?"}
    G -- "no" --> OK["ready"]
    G -- "yes" --> H{"routing 9 digits<br/>+ checksum?"}
    H -- "no" --> R7["Routing number<br/>missing / invalid"]
    H -- "yes" --> I{"account type<br/>maps to C or S?"}
    I -- "no" --> R8["Account type<br/>not set up for ACH"]
    I -- "yes" --> J{"amount ≤<br/>$99,999,999.99?"}
    J -- "no" --> R9["Amount too large<br/>for one ACH entry"]
    J -- "yes" --> OK
```

- Amount = `net_payable_cents.truncate` (whole cents), the same as the grid shows (memory: stats cards = grid totals).
- The ABA checksum is `3·(d1+d4+d7) + 7·(d2+d5+d8) + (d3+d6+d9) ≡ 0 (mod 10)`. For example, `021000021` gives
  3·0 + 7·4 + 2 = 30 ✓, and `021000022` gives 31 ✗.
- Routing and account values are stripped of spaces and dashes before checking and writing.
- The service is pure apart from its 3 reads, and rows are plain structs. The writer never queries.

**Worked examples:** H11–H12, E24–E42, X21–X23 ([business-rules § 3](business-rules.md#3-ready-or-left-out--phase-1)); query budget E78.

**FAQ**

| Question | Answer |
|---|---|
| Why is "completed" checked before "held"? | Spec order. A completed payment's real state is "paid", whatever batch it was in. |
| Why no routing check for bank templates? | The template decides what the bank needs. An Indian template uses IFSC, which is already validated on the KYC. |

### ⑤ File writer

Rows in, bytes out. There's no database access, so writers are easy to golden-test.

| Owns | Reads / receives | Produces |
|---|---|---|
| NACHA layout; template row filling | Ready rows, format settings, effective date, `Time.current` | `{bytes:, file_name:, content_type:}` |

**NACHA layout (per line, 94 chars)**

| Record | Key fields (positions) | Values from |
|---|---|---|
| 1 File header | priority `01`; immediate destination ` ` + bank routing; immediate origin = Company ID padded to 10; date YYMMDD; time HHMM; file ID modifier `A`; record size `094`; blocking `10`; format `1`; destination name; origin name | format settings |
| 5 Batch header | service class `220` (credits) or `200` (with offset debit); company name; Company ID; SEC `PPD`/`CCD`; entry description; effective date YYMMDD; originator status `1`; ODFI = first 8 of bank routing; batch number | settings + effective date |
| 6 Entry | code `22`/`32` (`27` offset debit); RDFI first 8 + check digit; account (17, left-justified); amount (10, cents); individual ID = folio (15); name (22); trace = ODFI8 + 7-digit sequence | ready rows |
| 8 Batch control | entry count; entry hash = sum of RDFI-8s, last 10 digits; debit/credit totals | computed |
| 9 File control | batch count; block count; entry count; hash; totals | computed |
| Padding | `9` × 94 lines up to a multiple of 10 | — |

- Text fields are uppercased, with non-ASCII transliterated (`I18n.transliterate`) and then cut to width.
- File name: `"#{fund.name.parameterize}-#{distribution.title.parameterize}-batch-#{n}.ach"`. It's built from
  parameterized names, never from params (Security item 14).

**BankTemplateWriter**
- xlsx: open the stored template, delete rows below `header_row`, then for each ready row write each mapped column's
  value (`PayoutSources.value(source, row, format)`). Amounts are written as numbers with format `0.00`. Fixed values
  are written as given.
- csv: copy lines `1..header_row` verbatim, then `CSV.generate_line` per row.

**Worked examples:** H13–H16, E43–E61, X24 ([business-rules § 4](business-rules.md#4-nacha-file--phase-1),
[§ 5](business-rules.md#5-bank-template-file--phase-2)).

**FAQ**

| Question | Answer |
|---|---|
| Why the Company ID as immediate origin? | Most banks use it. Banks that want something else (e.g. `1`+EIN) get it entered as the Company ID. Open question 1 covers a separate field. |
| How are formula-injection characters in names handled in xlsx/csv? | Values starting with `= + - @` are prefixed with `'` (Security item 5). |

### ⑥ Payout batch

The download operation and the record that holds payments.

| Owns | Reads / receives | Produces |
|---|---|---|
| `payout_batches`, `payout_batch_items`, stored file | ④ Result, ⑤ bytes, user, effective date | Batch #n, security event, notify job |

```mermaid
sequenceDiagram
    participant Op as PayoutBatchCreate
    participant CD as capital_distribution
    participant Elg as PayoutEligibility
    participant Wr as Writer
    Op->>Op: validate effective_date >= today
    Op->>CD: with_lock
    Op->>Op: format still active? (else fail)
    Op->>Elg: call
    alt nothing ready
        Op-->>Op: fail "Batch #n was just created by X" or "Nothing ready to pay"
    else ready rows
        Op->>Wr: write
        Op->>Op: insert batch (number = max+1), items (insert_all), attach file
    end
    Op->>Op: after commit: SecurityEvents.record, PayoutNotifyJob
```

- Operation steps (Trailblazer): `validate_date → lock_and_check → write_file → save_batch → record_event →
  enqueue_notify`. Any failure rolls back and creates no batch.
- "Batch #n was just created by X": if the second run finds nothing ready but a batch was created after the
  preview opened (`params[:preview_at]`), it names the newest batch and its creator.
- `cancel!(by:, reason:)` is allowed only when open and not closed. It sets status, `cancelled_by_id`,
  `cancelled_at` and `cancel_reason`, and is audited.
- Held ids: `PayoutBatchItem.joins(:payout_batch).where(payout_batches: { capital_distribution_id:, status: "open" })
  .pluck(:capital_distribution_payment_id, "payout_batches.number")`.

**Worked examples:** H17–H21, E62–E70, X25–X29 ([business-rules § 6](business-rules.md#6-payout-batches--phases-1-and-3)).

**FAQ**

| Question | Answer |
|---|---|
| Why does download run in the request? | Writing even 5,000 rows is milliseconds, and the user needs the file in the response. The slow part (notify) is a job. |
| What if storing the file fails? | The transaction rolls back, so there's no batch and no event, and the user sees an error flash and can retry. |

### ⑦ Screens and approver alerts

Popup, tab, batch view, menu entries and the two approver notifications.

| Owns | Reads / receives | Produces |
|---|---|---|
| Views, `PayoutBatchesController`, `PayoutBatchPolicy`, notifier, mailer, job | ④ Result, batches with progress | HTML, files, emails, bells |

**Routes**

| Verb and path | Action | Does | Responds with |
|---|---|---|---|
| GET `/capital_distributions/:capital_distribution_id/payout_batches` | `index` | Tab list | Frame `payout_batches_frame` |
| GET `/capital_distributions/:capital_distribution_id/payout_batches/new` | `new` | Preview | Frame `modal` |
| POST `/capital_distributions/:capital_distribution_id/payout_batches` | `create` | ⑥ | `send_data` file (form `data-turbo=false`) |
| GET `/payout_batches/:id` | `show` | Batch + items | Frame |
| GET `/payout_batches/:id/download` | `download` | Stored file + event | File |
| PATCH `/payout_batches/:id/cancel` | `cancel` | Cancel | turbo_stream replace `dom_id(batch)` / redirect |
| PATCH `/payout_batches/:id/complete` | `complete` | Enqueue ⑧ | turbo_stream flash "Marking 2 payments completed…" / redirect |

**Policy (`PayoutBatchPolicy`, delegating to `CapitalDistributionPolicy`)**

| Method | Rule |
|---|---|
| `index?`, `show?`, `download?` | `CapitalDistributionPolicy#update?` on the batch's distribution |
| `new?`, `create?` | the above + distribution `approved` + format `active?` |
| `cancel?` | `show?` + status open + not closed |
| `complete?` | `show?` + `CapitalDistributionPolicy#payments_completed?` + open |
| Scope | `PayoutBatch.where(entity_id: user.entity_id)` joined to distributions the user may see via `CapitalDistributionPolicy::Scope` |

- Menu item states come from `PayoutBatchPolicy#new?` plus a `refusal_reason` helper (`not_approved`,
  `no_format`, `awaiting`) for the tooltip. The rule itself stays in the policy.
- `payout-download` Stimulus controller (new, small): on form submit it closes the modal and, 1.5 s later, reloads
  `payout_batches_frame` and activates the tab.
- Alerts: `PayoutFileNotifier` (Noticed) with `email_method` `:format_needs_confirmation` / `:batch_downloaded` →
  `PayoutFileMailer`. `PayoutNotifyJob(kind, id)` claims `approvers_notified_at` with a conditional update (the
  `BankDetailChangeNotifyJob` pattern) before sending.

**Worked examples:** H22–H24, E71–E82, X30–X34 ([business-rules § 7](business-rules.md#7-screens-and-alerts--phases-1-and-3)).

**FAQ**

| Question | Answer |
|---|---|
| Why not stream the file via Turbo? | Turbo can't save a download. A `data-turbo=false` form is the standard way. |
| Why reload the tab with a timer? | The download response is the file, so there's no Turbo response to drive it. 1.5 s covers the insert. If it's early, the user sees the tab without the batch and a refresh shows it (accepted). |

### ⑧ Mark completed

| Owns | Reads / receives | Produces |
|---|---|---|
| `PayoutBatchCompleteJob` | batch id, ticked payment ids, user id | Payments completed with the effective date; journey progress |

- The job re-loads the batch through the user's entity and re-checks `PayoutBatchPolicy#complete?` for that user
  (Security item 6).
- Payments: `batch.payments.where(id: ticked, completed: false).includes(:investor, :fund, :form_type, :documents)
  .find_each`. For each: `completed = true`, `payment_date = effective_date`, then `CapitalDistributionPaymentUpdate.call`.
- On finish it sends the user a bell "2 of 2 payments marked completed for Batch #1" (existing `UserAlert` pattern,
  as `job_started_flash` uses).

**Worked examples:** H25–H26, E83–E87, X35–X36 ([business-rules § 8](business-rules.md#8-mark-completed--phase-3)).

**FAQ**

| Question | Answer |
|---|---|
| Does completing overwrite a payment date someone typed? | Yes, with the batch's effective date. That's the date the bank paid, and the popup says so in a card. |
| What about payments outside the batch? | They're untouched. Bulk Mark Payments Completed still exists for those. |

---

## 4. Reference

### Class diagram

```mermaid
classDiagram
    namespace PayoutFiles {
        class PayoutFileFormat {
            <<Model>>
            +for_fund(fund)$
            +nacha?()
            +active?()
            +confirm!(by, only_approver)
            +pending_changes()
            +account_type_code(type)
        }
        class PayoutSources {
            <<Service>>
            +CATALOGUE$
            +value(source, row, mapping)$
        }
        class TemplateColumnReader {
            <<Service>>
            +call(io, ext, header_row)$
        }
        class PayoutEligibility {
            <<Service>>
            +call(distribution, format)$
        }
        class NachaFileWriter {
            <<Service>>
            +write(rows, format, effective_date, batch_no)
        }
        class BankTemplateWriter {
            <<Service>>
            +write(rows, format, effective_date, batch_no)
        }
        class PayoutFileWriter {
            <<Service>>
            +for(format)$
        }
        class PayoutBatch {
            <<Model>>
            +with_progress()$
            +closed?()
            +cancel!(by, reason)
        }
        class PayoutBatchItem {
            <<Model>>
        }
        class PayoutBatchCreate {
            <<Operation>>
        }
        class PayoutFileFormatsController {
            <<Controller>>
            +edit() update() confirm()
            +template_columns() template()
        }
        class PayoutBatchesController {
            <<Controller>>
            +index() new() create() show()
            +download() cancel() complete()
        }
        class PayoutFileFormatPolicy {
            <<Policy>>
            +update?() confirm?()
        }
        class PayoutBatchPolicy {
            <<Policy>>
            +new?() create?() cancel?() complete?()
        }
        class PayoutBatchCompleteJob {
            <<Job>>
        }
        class PayoutNotifyJob {
            <<Job>>
        }
        class PayoutFileNotifier {
            <<Notifier>>
        }
        class PayoutFileMailer {
            <<Mailer>>
        }
    }
    PayoutBatch "1" --> "*" PayoutBatchItem
    PayoutBatchCreate ..> PayoutEligibility
    PayoutBatchCreate ..> PayoutFileWriter
    PayoutFileWriter ..> NachaFileWriter
    PayoutFileWriter ..> BankTemplateWriter
    BankTemplateWriter ..> PayoutSources
    PayoutBatchesController ..> PayoutBatchCreate
    PayoutBatchCompleteJob ..> CapitalDistributionPaymentUpdate
    PayoutNotifyJob ..> PayoutFileNotifier
    PayoutFileNotifier ..> PayoutFileMailer
    class CapitalDistributionPaymentUpdate {
        <<Operation>>
    }
```

### Data model and schema changes

```mermaid
erDiagram
    funds ||--o| payout_file_formats : "has one"
    capital_distributions ||--o{ payout_batches : "has"
    payout_batches ||--o{ payout_batch_items : "holds"
    capital_distribution_payments ||--o{ payout_batch_items : "written as"
    payout_file_formats {
        bigint id PK
        bigint entity_id FK
        bigint fund_id FK "UK"
        string kind "nacha | bank_template"
        string status "awaiting | active"
        string bank_routing_number "9"
        string bank_name "23"
        string company_id "10"
        string company_name "16"
        string entry_description "10"
        string routing_source "100"
        json account_type_map
        boolean offset_debit
        string offset_account_number "encrypted"
        text template_data "Shrine"
        integer header_row
        json column_mappings
        bigint changed_by_id FK
        datetime changed_at
        bigint confirmed_by_id FK
        datetime confirmed_at
        boolean only_approver
        datetime approvers_notified_at
    }
    payout_batches {
        bigint id PK
        bigint entity_id FK
        bigint fund_id FK
        bigint capital_distribution_id FK
        integer number
        string kind
        string status "open | cancelled"
        date effective_date
        integer payments_count
        decimal total_cents
        string currency "3"
        text file_data "Shrine"
        string file_name
        integer format_version
        bigint created_by_id FK
        bigint cancelled_by_id FK
        datetime cancelled_at
        string cancel_reason "500"
        datetime approvers_notified_at
    }
    payout_batch_items {
        bigint id PK
        bigint payout_batch_id FK
        bigint capital_distribution_payment_id "no FK"
        bigint investor_kyc_id
        string investor_name
        string routing_number "20"
        string account_last4 "4"
        decimal amount_cents
        string sec_code "3"
    }
```

**Indexes:** `payout_file_formats(fund_id)` unique · `payout_file_formats(entity_id)` ·
`payout_batches(capital_distribution_id, number)` unique · `payout_batches(entity_id)` · `payout_batches(fund_id)` ·
`payout_batch_items(payout_batch_id)` · `payout_batch_items(capital_distribution_payment_id)`.

**Schema changes**

**`payout_file_formats`** (new): the fund's one payout format, its settings and its confirmation state (D1, D3).

| Column / index | What changed | Why it's needed |
|---|---|---|
| `entity_id` | Added, FK, `attr_readonly` | Tenant scope |
| `fund_id` + unique index | Added | One format per fund |
| `kind` | Added, string(20) | NACHA or bank template |
| `status` | Added, string(20), default `awaiting` | Second-person confirmation |
| `bank_routing_number` | Added, string(9) | NACHA immediate destination, ODFI |
| `bank_name` | Added, string(23) | NACHA destination name |
| `company_id` | Added, string(10) | NACHA immediate origin + batch company ID |
| `company_name` | Added, string(16) | NACHA batch header |
| `entry_description` | Added, string(10), default `DISTRIB` | NACHA batch header (shows on LP statements) |
| `routing_source` | Added, string(100) | Where LP ABA numbers live (D4) |
| `account_type_map` | Added, json | Firm account type → checking/savings/none |
| `offset_debit` | Added, boolean, default false | Balancing debit on/off |
| `offset_account_number` | Added, string, `encrypts` | Fund's own account for the debit |
| `template_data` | Added, text | Stored bank template (Shrine) |
| `header_row` | Added, integer, default 1 | Where the template's column names are |
| `column_mappings` | Added, json | Fillings per column (D2) |
| `changed_by_id`, `changed_at` | Added | Maker |
| `confirmed_by_id`, `confirmed_at`, `only_approver` | Added | Confirmer |
| `approvers_notified_at` | Added | Send-once claim for the alert |
| `entity_id` index | Added | Scope queries |

**`payout_batches`** (new): one row per download (D8, D10, D12).

| Column / index | What changed | Why it's needed |
|---|---|---|
| `entity_id`, `fund_id`, `capital_distribution_id` | Added, FKs, readonly | Scope + parent |
| `number` + unique (distribution, number) | Added | "Batch #n"; race backstop |
| `kind` | Added | Format used, shown in the tab |
| `status` | Added, `open`/`cancelled` | Hold or not (Closed derived) |
| `effective_date` | Added | Shown; becomes the payment date |
| `payments_count`, `total_cents`, `currency` | Added | Tab row without summing items |
| `file_data`, `file_name` | Added | Stored file, byte-for-byte re-download |
| `format_version` | Added | Which audited version of the format wrote it |
| `created_by_id` | Added | Who downloaded |
| `cancelled_by_id`, `cancelled_at`, `cancel_reason` | Added | Cancel record |
| `approvers_notified_at` | Added | Send-once claim |

**`payout_batch_items`** (new): what each payment looked like in the file (D9).

| Column / index | What changed | Why it's needed |
|---|---|---|
| `payout_batch_id` + index | Added, FK | Parent |
| `capital_distribution_payment_id` + index | Added, no FK | Hold check; survives payment deletion |
| `investor_kyc_id` | Added | Link to the KYC from the batch view |
| `investor_name` | Added | Shown even if the payment is deleted |
| `routing_number` | Added, string(20) | Bank code as written (public, like IFSC) |
| `account_last4` | Added, string(4) | Masked account only; the full number is only in the file |
| `amount_cents` | Added, decimal(20,2) | Amount as written |
| `sec_code` | Added, string(3), null for templates | PPD/CCD as written |

**Changes to existing models:**
- None to tables. One constant is extracted: `InvestorKyc::DEFAULT_BANK_ACCOUNT_TYPES` (moved out of
  `investor_kycs/_form.html.erb` so ① reads the same list). This needs approval (memory: ask before changing existing models).

### Component contracts

| From → To | Contract | Direction rule |
|---|---|---|
| ① → ② | `after_save` sets awaiting; `after_commit` enqueues `PayoutNotifyJob("format", id)` when status became awaiting | ① never confirms |
| ② → ④ | `PayoutFileFormat#active?` checked by `PayoutBatchPolicy#create?` and again in the op | ④ never reads an awaiting format |
| ③ → ④ | Payments relation + KYC preload + awaiting KYC id set | ④ reads only |
| ⑥ → ④ | `held_payment_ids` Hash id → batch number | ④ never writes batches |
| ④ → ⑤ | `Array<ReadyRow>` (payment_id, name, entity, folio, routing, account, account_type_code, sec_code, amount_cents, kyc_id) | ⑤ never queries |
| ⑤ → ⑥ | `{bytes:, file_name:, content_type:}` | ⑥ stores bytes unchanged |
| ⑥ → ⑦ | `PayoutBatch.with_progress` rows | ⑦ reads only |
| ⑦ → ⑧ | `perform_later(batch_id, payment_ids, user_id)` | ⑧ re-authorizes |
| ⑧ → ③ | `CapitalDistributionPaymentUpdate.call(capital_distribution_payment:)` | the existing contract |

### Notifications

| Notification | Trigger | Recipients | Channel | Customisable | Default | Sent once? |
|---|---|---|---|---|---|---|
| "Payout file format for <fund> needs a second approver" | Format saved with changes | Firm users with Approver role + `FundPolicy#update?`, except maker | Email + bell (`PayoutFileNotifier`) | No (internal) | On, always | Claim on `payout_file_formats.approvers_notified_at` (cleared on each save) |
| "Payout file downloaded for <distribution> — n payments, $total" | Batch created | Same rule, except downloader | Email + bell | No | On | Claim on `payout_batches.approvers_notified_at` |
| "n of n payments marked completed for Batch #k" (or "Couldn't mark payments completed: …") | Completion job ends | The user who clicked | In-app message (`ApplicationJob#send_notification` toast; not stored) | No | On | Job runs once per click; a re-run sends its own count (E87) |
| Existing distribution notices to investors | The distribution's Send Notices job, for completed payments not yet notified (B19) | Unchanged (`send_notification_on_complete` + `Investor#notification_users`) | Unchanged | Yes (existing CustomNotification) | Unchanged | Unchanged (`notification_sent`) — completing via ⑧ emails nobody, as ticking by hand |
| Investors on format save / download / cancel | — | **None, by design**: the file is internal; LPs hear at completion | — | — | — | — |

### Cross-cutting concerns

#### Transactions and queries

- Download: one transaction inside `with_lock` (batch, items via `insert_all`, file attach). The security event and
  notify job run after commit.
- Format save: one transaction. The audit row is written by `audited`. The notify job runs after commit.
- Completion: each payment's update is its own transaction (as today), taken under the batch's row lock — the lock
  `PayoutBatch#cancel!` takes — so a cancel lands between payments, never between the check and the update (E94).
  Each payment is claimed with `SELECT … FOR UPDATE WHERE completed = false` before it is saved, so two runs never
  both complete it and double the roll-ups (E95). Partial progress is safe because completed payments are skipped on
  retry (E87).

#### Exception handling and monitoring

| Failure | Who is alerted | Channel | Detail |
|---|---|---|---|
| Writer raises (bad template) | User | Flash error "Couldn't write the file: …" | No batch; `ExceptionNotifier` email to devs |
| Template unreadable on upload | User | Field error | "Upload the bank's .xlsx or .csv template (up to 2 MB)" |
| Notify job fails | Devs | Sidekiq retry, then `ExceptionNotifier` | Claim stamp means retries never double-send |
| Completion job fails mid-way | User + devs | Bell "Completed 1 of 2 — retrying"; Sidekiq retry | Idempotent |

#### Architecture and design patterns

| # | Pattern | How this design applies it | Existing example reused | Where |
|---|---|---|---|---|
| 1 | Pack boundaries | New folder `app/packs/funds/payout_files` inside the `funds` pack; reads `core` (KYC, form fields, security events) through their public classes | `funds/capital_distribution_payments` | all boxes |
| 2 | Thin controllers, skinny models | Controllers authorize + render; download is a Trailblazer op; eligibility and writers are services | `CapitalDistributionPaymentUpdate` | ⑥, ④, ⑤ |
| 3 | Single responsibility | Eligibility decides; writers format; batch stores | — | ④⑤⑥ |
| 4 | Reuse before you add | `FormCustomField.payout_keys_for`, `BankDetailChange.awaiting`, `CapitalDistributionPaymentUpdate`, `FileUploader`, `SecurityEvents`, `audited`, action-summary modal; existing-model change flagged: the account-types constant | as listed | ①③⑥⑧ |
| 5 | Configuration as data | Fillings + account-type map are data per fund; no per-bank code; no global default needed (each fund's bank differs) | `ValidationRule` (pattern) | ① |
| 6 | Explicit state machines | Format: awaiting/active; batch: open/cancelled + derived closed; transitions in model methods, drawn in Lifecycles | `BankDetailChange` | ②⑥ |
| 7 | Append-only audit records | Batches and items never edited except cancel fields; files immutable; format changes `audited` | `BankDetailChange` | ⑥② |
| 8 | Background work | Notify + completion in idempotent Sidekiq jobs; download inline (fast, needs response) | `BankDetailChangeNotifyJob` | ⑦⑧ |
| 9 | Notifications | `PayoutFileNotifier` (Noticed) + mailer; recipients decided in one method | `InvestorKycNotifier` | ⑦ |
| 10 | UI | Turbo frames for tab and popup, turbo_stream row replace, one small Stimulus controller, existing styling named per screen | `capital_distributions/_details`, `_request_updates_modal` | ⑦ |
| 11 | Queries and data | Grouped queries, `_cents` money, distribution-scoped reads of a large table, `select` of needed payment columns | CLAUDE.md large-table rules | ③④ |
| 12 | AI | Not needed — no AI in this feature | — | — |
| 13 | Rollout | Per fund (nothing happens until a format is set); phased: NACHA → template → completion | — | all |
| 14 | YAGNI / DRY | One eligibility service; no preset library; no API integration | — | all |

#### Performance

- Volume: a distribution has 1–5,000 payments. Templates ≤ 2 MB. Files ≤ ~1 MB.
- `capital_distribution_payments` is a large table. Every read is by `capital_distribution_id` (indexed) with
  explicit `select` (no `json_fields`).
- `PayoutBatch.with_progress`: one grouped LEFT JOIN count, for both the tab and closed?.

**Query budget**

| Page / frame / job | Rows shown or processed | Queries (budget, independent of rows) | Preloads / grouped queries | Per-row lookups avoided |
|---|---|---|---|---|
| Payout File Format page | 1 format, ≤ 40 columns | ≤ 12 | payout keys once; account types once; example row 1 payment with includes | none per column |
| Template upload (turbo_stream) | ≤ 40 columns | ≤ 8 | — | — |
| Confirm Format popup + action | 1 | ≤ 10 | latest audit once; other-approver check memoised | — |
| Distribution Actions menu (show page) | 1 | +2 over today | format by fund_id once | — |
| Download preview popup | 1–5,000 payments | ≤ 10 | payments `includes(capital_commitment: :investor_kyc)`; awaiting ids pluck; held ids pluck | no per-payment KYC/bank-change/batch query |
| Download (create) | 1–5,000 | ≤ 14 + 1 `insert_all` | same as preview | items inserted in one statement |
| Payout Files tab | ≤ 50 batches | ≤ 6 | `with_progress` grouped; creators `includes(:created_by)` | no per-batch count |
| Batch show | 1–5,000 items | ≤ 8 | items + payments completed flags in one pluck | no per-item payment load |
| `PayoutNotifyJob` | ≤ 50 approvers | ≤ 6 + 1 per recipient delivery | approver users in one query; policy check per user uses cached roles | — |
| `PayoutBatchCompleteJob` | 1–5,000 | per payment = today's update cost | `find_each` with the same includes as `payments_completed` | — |

Each row gets a "runs at most N database queries" scenario on a distribution with 25 payments, 3 KYC types and 2
batches. Phase gates run with `PROSOPITE=1`.

#### Security

| # | Item | How this design meets it | Where | Test |
|---|---|---|---|---|
| 1 | Authorization (Pundit) | Every action calls `authorize`; formats loaded by `policy_scope(PayoutFileFormat)` + fund id; batches via `policy_scope(PayoutBatch)`; policies delegate to `FundPolicy` / `CapitalDistributionPolicy` | ⑦, policies | X30–X34 |
| 2 | Tenant isolation | `entity_id` set from the fund / distribution, `attr_readonly`; `fund_id` and `capital_distribution_id` validated same-entity | models | X31 (other firm) |
| 3 | Mass assignment | Strong params permit settings + `column_mappings` entries; never `status`, `confirmed_by_id`, `changed_by_id`, `entity_id`, `fund_id` | controllers | X20 |
| 4 | No code from data | `source` only from `PayoutSources::CATALOGUE`; lambdas, no `send` | ①⑤ | X14 |
| 5 | Injection | No SQL from params; CSV cells starting `= + - @` prefixed `'`; xlsx cells written as typed text/number cells, never formulas, so they need no prefix (B16); names escaped in views | ⑤⑦ | E58 |
| 6 | Background jobs | Jobs take ids, reload via entity, re-check `complete?` / recipients' policies | ⑦⑧ | X36 |
| 7 | Files and documents | Template: `.xlsx`/`.csv` by extension, ≤ 2 MB, then the content itself must parse — an xlsx as a workbook of ≤ 10 MB unpacked (zip-bomb guard), a csv as CSV — and hold a header row of column names (B22); stored files served only by authorized actions | ①⑥ | X9, X10, X40 |
| 8 | AI / LLM | N/A — no AI | — | — |
| 9 | Webhooks, tokens, links | N/A — no webhooks or tokens; email links go to sign-in-required pages | ⑦ | — |
| 10 | Rate limiting and cost | Download bounded by the distribution lock; template parse reads ≤ 20 rows | ①⑥ | E62, E63 |
| 11 | Audit and logging | `audited` on format and batch; `filter_parameters` adds `offset_account_number` and `account_number` (already) | models | H4, E18 |
| 12 | Verification | Brakeman + bundler-audit clean; `features/security/payout_files_access.feature` (other firm refused, investor refused, direct request refused) | — | X30–X34, X20, X36 |
| 13 | Stored paths and merge fields | `routing_source` validated against payout keys on save; read as `json_fields[name]`, never `send` | ①④ | X5, X6 |
| 14 | File names from data | Names built from `parameterize`d fund/distribution titles + number; template name never reused as the path | ⑤ | H17 |
| 15 | Hosts and URLs | N/A — no fetches; email links use the existing safe host helpers | ⑦ | — |
| 16 | Enforce at the endpoint, not the button | Same policy methods for menu, popup, POST, cancel, complete, download, and inside the job | ⑦⑧ | X22, X33, X34 |
| 17 | Impersonation | Support signed in as a client may set up and download (support action); security event records `support_user_id` (existing `SecurityEvents` actor) | ⑥ | E77 |
| 18 | Second person on money | Format change needs a second approver; maker blocked; only-approver explicit and recorded; LPs with awaiting bank changes left out (flagged, not silent) | ②④ | H7, H9, X17, H11 |
| 19 | Verification flags | `status`/`confirmed_by` never permitted; set only by `confirm!` after `confirm?` | ② | X20 |
| 20 | Security events | `data.exported` on download and re-download (what: `payout_batches#download`, name: "Batch #n — <distribution>"); alerted: none extra (approvers get the business email) | ⑥⑦ | H19, E65 |
| 21 | PII and secrets | Items keep last 4 only; `offset_account_number` encrypted + filtered + added to `DevPiiScrubber`; stored files contain PII → private storage, authorized serving | ⑥ | H4 |
| 22 | Emails that carry access | Emails carry no file and no account numbers; link to the distribution page (sign-in required) | ⑦ | H8, H24 |
| 23 | Front end | Names rendered with ERB escaping; Stimulus uses `textContent`; no new CDN scripts | ⑦ | — |
| 24 | Inbound and switch-on | N/A — no inbound channel or log-only flag | — | — |

### Worked examples

Every H/E/X row (shared setup, happy path, edge and error cases, with their spec scenario and feature) lives in
[business-rules.md](business-rules.md): **H1–H26, E1–E101, X1–X40** (167 rows, 6 feature files). The cards above cite the IDs. The QA checklist and
tasks reuse them.

### Testing

- Cucumber only. Feature files are under `features/funds/payout_files/` and `features/security/payout_files_access.feature`, with
  steps in `features/step_definitions/funds/payout_file_steps.rb` (new). Existing fund, distribution, KYC and
  bank-change steps are reused.
- The NACHA golden files are `test/fixtures/payout_files/*.ach` (not under `features/`; memory: cucumber loads `.rb` under
  features). They're compared line by line by a step.
- Traceability: every scenario has a `# H12 — Happy path: …` comment, and code comments name the IDs of the paths they implement.

### Risks and open questions

- Banks differ in NACHA header details (immediate origin, CRLF, a trailing 9-padding requirement) → the first live client
  validates with their bank's test file. Settings cover origin via Company ID, and open question 1 covers more if needed.
- rubyXL may drop some template features (data validation lists, macros) → we write rows only, and the user
  re-checks the file in the bank portal's validation step. The proposal FAQ will note it.
- Extracting `InvestorKyc::DEFAULT_BANK_ACCOUNT_TYPES` touches an existing model and view → a one-line move; **needs your approval**.
- Payment dates are overwritten on completion → stated in the confirm popup card.

| # | Open question | Current thinking | Status |
|---|---|---|---|
| 1 | Separate "Immediate origin" and CRLF settings for NACHA? | Add only when a client's bank needs it | Deferred |

### Post-deploy steps

| Step id | Environment | What to do (exact command) | Why | Done when |
|---|---|---|---|---|
| faq-import | production | `bin/rails guide_faqs:import_markdown` then `bin/rails guide_search:reindex` | The Payout Files user guide's FAQs reach FAQ Manager and the support chatbot (the 3 migrations run with the standard deploy, so they are not a manual step) | FAQ Manager lists the guide's questions |
| announce-us | production_us | CS tells US fund admins: add an "ABA Routing Number" text field on the KYC form, mark it a bank-code payout field, then set up Fund › Payout File Format | ACH needs ABA numbers that are not stored today | CS confirms message sent |
| first-file-check | production_us | With the first client: download a NACHA file on a test distribution and run it through the bank's file validator before any live upload | Bank-specific header quirks | Bank validator accepts the file |

**FAQ**

| Question | Answer |
|---|---|
| Where do I start reviewing? | Part 1 picture, then cards ④ and ⑥: the rule and the hold. |
| What's new vs reused? | The Part 2 picture colours: green new, amber modified, grey reused. |
| Is anything enabled for existing clients automatically? | No. A fund has no format until someone sets one. |

### Changed during the build

| # | Change | Why | Where |
|---|---|---|---|
| B1 | Payout files are offered on US servers only (`PayoutFileFormat.site_enabled?` — `CURRENT_SITE=US`): the fund menu items are hidden elsewhere, and `PayoutFileFormatPolicy` (and the batch policy, phase 2) refuse every action. New row X37. | User decision 2026-12-09 | ① ② policies, `funds/show`, `funds/_card_actions_menu` |
| B2 | No database foreign keys on the three new tables, only indexes | Repo convention (no migration adds `add_foreign_key`); integrity is kept by the models and the tenant checks | Migrations, lld "Schema Detail" |
| B3 | `PayoutApprovers.for(fund, except_id:)` is the one approver rule, used by the policy, the page's "… were notified" note and the alert job | One rule instead of three copies; `with_role` + `preload(:roles)` (an `includes` there loads only the approver role and hides `company_admin`) | ② ⑦ |

| B4 | Confirm carries the audit version the popup showed (`seen_version`); a save after the popup opened refuses the confirm. New row X38 | Code review: Confirm activated whatever was stored, including a change the approver never saw | ② `confirm!`, `_confirm_modal` |
| B5 | A fund account change always shows as "Fund account number changed" (its redacted audit reads the same on both sides). New row E88 | Code review: the most sensitive setting was dropped from the popup and email | ② `pending_changes` |
| B6 | Column-width checks run for every kind; a save ignores the other kind's hidden settings; account types post by position | Code review: over-long hidden values raised on MySQL; hidden edits sent formats back to awaiting with nothing to show; `[`/`]` in a type name broke the param | ① model, controller, `_nacha_fields` |
| B7 | The left-out reason for a bad account shows only its last 4 and its length: "Account number ending 4567 is not valid (18 characters)". E31 and E33 reworded | Code review (phase 2): the reason printed the whole account number on screen, against "last 4 only" | ④ `PayoutEligibility` |
| B8 | A batch over $99,999,999.99 with the balancing debit on is balanced by several code-27 debits, each at most $99,999,999.99. New row E89 | Code review: one debit for the whole batch overflowed its 10-digit amount, so such a distribution could never be downloaded | ⑤ `NachaFileWriter` |
| B9 | The tab reloads when the file has arrived (the response sets a cookie holding the form's token), not on a fixed 1.5 s timer | Code review: a slow download reloaded the tab before the batch existed, and the E42 notice was lost | ⑦ `payout-download`, `PayoutBatchesController#create` |
| B10 | Download Payout File clicked after it stopped being allowed opens a popup with the reason, instead of redirecting inside the frame. New row E90 | Code review: Turbo kept only the empty frame from the redirect, so nothing opened and the reason was lost | ⑦ `refusal.html.erb` |
| B11 | Writer errors show a generic message and email developers; the message never carries a file line. A failed save deletes the file it already uploaded | Code review: a NACHA line (account numbers) could reach the flash and the log; an unrecorded copy of the file could stay in storage | ⑥ `PayoutBatchCreate` |
| B12 | The mapping page's example row masks the account number (••4421), as every other screen does; the mock showed it in full | Security item 9 (last 4 only on screens) | ① `_mapping_table` |
| B13 | `template_columns` answers with an inline `turbo_stream.replace` of `_mapping_table` (no `.turbo_stream.erb` file); the stored-template download is `GET …/payout_file_format/template` → `#download_template` | `template` is a controller internal name; one partial serves the page and the stream | ① controller, routes |
| B14 | A bank template's Confirm popup lists column fillings: "Columns: Account No ← Fixed value 99999999 · …" on the first save, "Payment Method: Leave blank → Fixed value ACH" afterwards; red cards only for fixed values in columns that name an account, bank code, IBAN/SWIFT, beneficiary or amount, the rest in one "Same on every row" card | H10 without warning on every harmless constant (Payment Method = ACH) | ② `_confirm_modal`, `payout_files_helper` |
| B15 | A bank template's fillings must name a column of the template's header row at its own place: checked on every save (X39), and the page carries a filling over to a re-read table only for the same column. Blank columns are not stored (E92). Save is disabled while the columns are being re-read | Code review (phase 3): a template replaced before the re-read came back saved the old fillings by position, writing names into the Amount column; 75-column templates could never be saved | ① model `template_columns_match`, `_mapping_table`, `payout-format` |
| B16 | xlsx values are written as text cells exactly as they are; only CSV gets the leading `'` for `= + - @`. E58 reworded | Code review: a text cell is never a formula, so the `'` only changed names like "+Plus Holdings" at the bank | ⑤ `BankTemplateWriter` |
| B17 | CSV templates are cut by CSV record, not physical line, and the payment lines use the template's line ending (CRLF if it has any). New row E91. An xlsx that unpacks past 10 MB is refused before rubyXL reads it. New row X40. A writer error that is not the template's (a bug) gives the generic "Couldn't write the file — nothing was recorded" and alerts developers, never a 500 | Code review: a quoted multi-line preamble broke the cut; LF rows after CRLF headers; a zip bomb under 2 MB could exhaust a Puma worker | ① ⑤ `TemplateColumnReader`, `BankTemplateWriter`, `PayoutBatchCreate` |
| B18 | Batch items of a bank template record the first bank code the template writes (cut to the column's 20 characters), not the NACHA routing field; a NACHA save never stores an uploaded template | Code review: items recorded a leftover NACHA field | ④ `PayoutEligibility#ready_row`, ① controller |
| B19 | Mark Completed emails no investor, exactly as ticking Completed by hand does today (`CapitalDistributionPaymentUpdate` sends nothing; investors are emailed by the distribution's Send Notices job, for completed payments). The popup's card says so; E83 reworded. The Notifications row "Existing payment completion emails" reads as "unchanged: sent by the notices job" | Building ⑧: the design assumed completion itself emailed investors; it never has | ⑧ `PayoutBatchCompleteJob`, `_complete_form` |
| B20 | Cancel Batch and Mark Completed post Turbo Streams that redraw the batch card (or only the popup's form, with its error); the popups sit outside the card and close themselves (`payout-modal-form`) | Replacing the frame under an open Bootstrap popup leaves its backdrop on the page | ⑦ `payout_batches/_batch_card`, `_cancel_form`, `_complete_form` |
| B21 | The completion job locks per payment: the batch row (as `cancel!` does) and a claim on the payment row; it stops when the batch was cancelled meanwhile and names deleted or unsaved payments in its message. The batch card hides its actions until a refresh after Mark Completed | Code review: two runs could both complete a payment (counter_culture roll-ups doubled), and a cancel could land mid-run | ⑧ `PayoutBatchCompleteJob`, ⑦ `_batch_card` (E94–E97) |
| B22 | Template files are checked by extension and size, then by parsing the content (workbook or CSV, unpacked-size cap, a header row), not by a MIME sniff | A renamed file fails the parse with the same "wrong file" message, and parsing is what the save does anyway; a sniff added nothing the parse doesn't already refuse | ① `TemplateColumnReader`, Security row 7 |
| B23 | Mark Completed sends only the unticked payments (`excluded_ids[]` + `complete_open=1`) and the controller works out the rest from the batch; the job counts from one snapshot, catches each payment's error (named in the message, sent to ExceptionNotifier), names payments whose recomputed net payable no longer matches the file, and ends quietly only when the user or batch is gone. A refused cancel on a closed batch redraws the card | Branch review: over 4,096 ticked payments Rack refused the request; one payment's exception silenced the job; completion could record a different amount from the file unnoticed (E98–E101) | ⑦ `PayoutBatchesController#complete`, `_complete_form`, ⑧ `PayoutBatchCompleteJob` |
