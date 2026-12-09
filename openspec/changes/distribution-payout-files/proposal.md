# Distribution Payout Files — Proposal

> **Audience:** Business team, product, QA, support — non-technical.
> **Companion document:** [Design](design.md)
> **New to this? Start with the [Workflow Journey](#workflow-journey)** — every action, in order, from start to the outcome.

> **Planning phase — no code changes.** This document proposes and explains the change. Do not
> edit application code while writing it; implementation happens later, in the tasks phase.

---

## Why

- Paying out a distribution today means **retyping every LP's bank details and amount into the bank's portal**,
  or hand-editing the Distribution Payments Excel export into the bank's own bulk-upload layout.
- That retyping is where money goes wrong: a transposed account digit, a stale routing number, an LP paid
  twice because two people each uploaded "the latest" spreadsheet.
- Banks do not accept CapHive's Excel export. US banks take a **NACHA file** for bulk ACH. Most banks
  (US and India) also offer their **own bulk-payment template** (an Excel/CSV with their column names).
- CapHive already holds everything the file needs (each LP's net payable, verified bank details, and the bank-change
  controls), so it can write the bank's file directly.

```mermaid
flowchart LR
    A["CapHive: approved distribution<br/>net payable per LP"] --> B["Excel export"]
    B --> C["Someone retypes / reshapes<br/>into the bank's layout"]
    C --> D["Bank portal upload"]
    classDef manual fill:#fdecea,stroke:#c62828,color:#000
    class C manual
```

---

## What Changes

- A fund gets one **payout file format**, set up once: either **NACHA** (USD funds) or **the bank's own
  template** (any currency).
- On an approved distribution, **Actions › Download Payout File** writes that file for every payment that is
  ready to pay, and lists the payments it left out and why.
- Every download is kept as a **payout batch** (who, when, which LPs, total, and the exact file), so the same
  LP is never put in two files by accident.
- After the bank confirms, the GP marks the batch's payments **Completed** from the batch. A returned payment is left
  unticked and goes into the next file.
- CapHive **never sends money**. The GP still uploads the file to the bank portal, and the bank's own approval releases it.
- Nothing existing changes: the Distribution Payments Excel export, Mark Payments Completed, and KYC screens
  stay as they are. No **BREAKING** changes.

### Key concepts

```mermaid
flowchart LR
    F["Fund"] -->|"has one"| PF["Payout file format<br/>(NACHA or bank template)"]
    PF -->|"bank template only"| CM["Column mapping<br/>bank column ← CapHive value"]
    D["Approved distribution"] -->|"Download Payout File"| PB["Payout batch<br/>(the file + its LPs)"]
    PF --> PB
    PB -->|"includes"| P["Ready payments"]
    PB -->|"lists"| S["Skipped payments + reason"]
    K["LP's KYC bank details<br/>incl. ABA routing number"] --> P
```

| Concept | What it means for you | Example |
|---|---|---|
| ACH | US bank-to-bank transfer, settles in 0–2 business days | Fund pays Meera $400,000 by ACH |
| NACHA file | The standard text file every US bank accepts for bulk ACH | `alpha-q3-2026.ach`, 3 payments |
| ABA routing number | 9-digit US bank identifier; ACH needs it | `021000021` |
| Bank template | Your bank's own bulk-payment Excel/CSV layout | "Bulk ACH upload.xlsx" from your bank |
| Column mapping | For each bank column, which CapHive value fills it | "Amount" ← Net payable |
| Fixed value | A column filled with the same text on every row | "Payment Method" = `ACH` |
| Payout file format | The fund's chosen format + its settings | Alpha Growth Fund I: NACHA |
| Payout batch | One download: its file, its LPs, its total | Batch #1: 3 LPs, $1,000,000.00 |
| Skipped payment | A payment left out of the file, with the reason | Blue Pine LP — bank change awaiting a second approver |
| Effective date | The date the bank should pay on | Dec 11, 2026 |
| Originator details | Your fund's identity at the bank (NACHA only) | Company ID `1234567890` |

**Payout file format: confirmed before use**
- What: any change to a fund's format (new format, changed mapping, changed NACHA details) waits for a
  **second person** to confirm it before a file can be downloaded.
- Why: a mapping can put a fixed account number in every row, which would send all the money to one account.
  This is the same two-person rule that already protects LP bank details.
- Does NOT cover: the bank's own approval when you upload the file. That stays with the bank.
- Example: Meera maps "Account No" ← Account number and saves. Anil confirms. Downloads are allowed from then on.

**Payout batch**
- What: the record of one download. It holds the file exactly as downloaded, the LPs in it and the total.
- Why: an LP in an **open** batch is left out of the next file, so two uploads cannot pay them twice.
- Does NOT cover: whether the bank actually paid. You confirm that by marking payments Completed.
- Example: Batch #1 has Meera, Oak Trust and R. Iyer. A second download the same day finds nothing to pay.

### Flow Diagram

**Paying a distribution — Before:** CapHive exports Excel; people reshape and retype it.

```mermaid
flowchart LR
    A["Distribution approved"] --> B["Download payments Excel"]
    B --> C["Copy name, account, routing,<br/>amount into bank layout by hand"]
    C --> D{"Already uploaded<br/>this LP?"}
    D -- "check by memory / email" --> E["Upload to bank portal"]
    E --> F["Bank approval releases"]
    F --> G["Tick each payment Completed"]
    classDef manual fill:#fdecea,stroke:#c62828,color:#000
    class C,D manual
```

**Paying a distribution — After:** CapHive writes the bank's file and remembers what it put in.

```mermaid
flowchart LR
    A["Distribution approved"] --> B["Download Payout File"]
    B --> C["CapHive writes NACHA / bank template<br/>skips LPs not ready, records the batch"]
    C --> E["Upload to bank portal"]
    E --> F["Bank approval releases"]
    F --> G["Batch › Mark Completed<br/>(untick any returned)"]
    classDef newstep fill:#d4edda,stroke:#2e7d32,color:#000
    class B,C,G newstep
```

---

## Workflow Journey

One fund throughout: **Alpha Growth Fund I** (USD), distribution **"Q3 2026 Income"**.

### Who is involved

| Person | Role | What they do in the journey |
|---|---|---|
| Meera Shah | Fund admin (can edit the fund and its distributions) | Sets up the format, downloads files, marks payments paid |
| Anil Rao | Approver at the same firm | Confirms the format, approves the distribution |
| Fund's bank | Outside CapHive | Receives the uploaded file, releases the payments |
| LPs | Investors | Their KYC holds the bank details; they do nothing new |

### The journey on one page

```mermaid
flowchart TD
    subgraph P0["Before you start (exists today)"]
        Z1["Z1 LP KYCs have account number,<br/>account type, ABA routing field"]
        Z2["Z2 Distribution generated + approved"]
    end
    subgraph PA["Part A — once per fund (setup)"]
        A1["A1 Fund › Actions › Payout File Format"] --> A2{"A2 NACHA or<br/>bank template?"}
        A2 -- "NACHA" --> A3["A3 Enter originator details,<br/>pick routing field, map account types"]
        A2 -- "Bank template" --> A4["A4 Upload bank's sample file,<br/>map each column"]
        A3 --> A5["A5 Save → Awaiting confirmation"]
        A4 --> A5
        A5 --> A6{"A6 Anil confirms?"}
        A6 -- "rejects / asks changes" --> A1
    end
    subgraph PB["Part B — every distribution"]
        B1["B1 Distribution › Actions ›<br/>Download Payout File"] --> B2["B2 Preview: ready vs skipped,<br/>pick effective date"]
        B2 --> B3{"B3 Skipped LPs<br/>to fix first?"}
        B3 -- "yes" --> B4["B4 Fix KYC / get bank change<br/>confirmed"] --> B1
        B3 -- "no / pay them later" --> B5["B5 Download → batch recorded"]
        B5 --> B6["B6 Upload file at bank portal<br/>(outside CapHive)"]
        B6 --> B7["B7 Bank confirms payments"]
        B7 --> B8["B8 Payout Files tab › batch ›<br/>Mark Completed (untick returned)"]
    end
    subgraph PC["Part C — if something goes wrong later"]
        C1["C1 A payment is returned"] --> C2["C2 Fix the LP's KYC"]
        C2 --> C3["C3 Cancel the batch with a reason<br/>(frees its unpaid LPs)"]
        C3 --> B1
    end
    P0 --> A1
    A6 -- "yes" --> B1
    B8 -.-> C1
    classDef once fill:#e3f2fd,stroke:#1565c0,color:#000
    classDef every fill:#d4edda,stroke:#2e7d32,color:#000
    classDef later fill:#fff3cd,stroke:#b8860b,color:#000
    class A1,A2,A3,A4,A5,A6 once
    class B1,B2,B3,B4,B5,B6,B7,B8 every
    class C1,C2,C3 later
```

### Before you start

| Needed | Why | Where it comes from |
|---|---|---|
| LP KYCs with account number + account type | Every payment row needs them | KYC form (exists today) |
| An "ABA Routing Number" text field on the KYC form, marked as a payout field (bank code) | ACH needs the 9-digit routing number; the existing "Swift Code" box holds SWIFT, not ABA | Settings › Form Types › KYC form (exists today) |
| Fund's ACH details from its bank (NACHA only) | Company ID, bank routing, names the bank prints | Your bank relationship manager |
| Bank's bulk-payment sample file (template only) | CapHive copies its columns | Your bank portal's "bulk upload template" |
| An approved distribution with generated payments | Only approved distributions pay out | Distribution › Approve (exists today) |
| A second user who can approve at the firm | Confirms the format | Existing Approver role |

### Part A — once per fund (setup)

| Step | Who | Where | Action | What the system does | What you see |
|---|---|---|---|---|---|
| A1 | Meera | Fund › Actions › **Payout File Format** | Opens the page | Shows the current format, or "No payout file format yet" | Choice: NACHA / Bank template |
| A2 | Meera | Same page | Picks **NACHA** | NACHA offered only when the fund currency is USD | NACHA settings card |
| A3 | Meera | NACHA settings | Enters bank routing `021000021`, Company ID `1234567890`, company name, picks "ABA Routing Number" as the routing field, maps account types | Checks the 9-digit routing number and its checksum, and the field lengths | Account type table: "Savings Account" → Savings, "Current Account" → Checking, "NRO Account" → Not ACH |
| A4 | Meera | Bank template settings | Uploads `bulk_ach_upload.xlsx`, sets header row 1, maps each column | Reads the column names from the header row | One row per bank column with a "Fill with" choice |
| A5 | Meera | Same page › **Save** | Saves | Format saved as **Awaiting confirmation**; Anil emailed + notified | Blue (info) badge + note: "Awaiting confirmation by another approver. Payout files can't be downloaded yet." |
| A6 | Anil | Same page › **Confirm Format** | Reviews and confirms | Popup lists what changed; on confirm, the format becomes **Active** | Green (success) badge "Active — confirmed by Anil Rao on Dec 10, 2026" |
| A6 ✗ | Meera | Same page | Tries to confirm her own change | Refused (unless she is the firm's only approver) | Greyed button: "You changed this format. Another approver must confirm it." |

### Part B — every distribution

| Step | Who | Where | Action | What the system does | What you see |
|---|---|---|---|---|---|
| B1 | Meera | Distribution › Actions › **Download Payout File** | Clicks | Refused if not approved, no active format, or the format awaits confirmation | Popup with the preview |
| B2 | Meera | Popup | Checks ready vs skipped, picks effective date (default next business day) | Works out each payment: ready, or skipped with a reason | Two lists + totals (see mockup) |
| B3/B4 | Meera | KYC page | Optionally fixes a skipped LP first | Existing KYC + bank-change rules | Back to B1 when done |
| B5 | Meera | Popup › **Download File** | Downloads | Writes the file, records **Batch #1** (open), notifies approvers | File downloads; Payout Files tab shows Batch #1 |
| B6 | Meera / bank user | Bank portal | Uploads and releases the file | Outside CapHive | Bank's own screens |
| B7 | Bank | — | Pays the LPs | Outside CapHive | Bank statement shows the debits |
| B8 | Meera | Distribution › **Payout Files** tab › Batch #1 › **Mark Completed** | Leaves paid LPs ticked, unticks any returned one | Marks ticked payments Completed with the effective date as payment date | Batch shows "3 of 3 completed" → **Closed** |

### Part C — if a payment comes back

| Step | Who | Where | Action | What the system does | What you see |
|---|---|---|---|---|---|
| C1 | Bank | — | Returns Oak Trust's payment (R03 "no account") | Outside CapHive | Bank notice |
| C2 | Oak Trust / Meera | KYC page | Corrects the account number | Existing bank-change rule: awaits a second approver | KYC shows awaiting bank change |
| C3 | Meera | Payout Files tab › Batch #1 › **Cancel Batch** | Enters reason "Oak Trust returned R03" | Batch → Cancelled; its not-completed payments become free again | Batch row shows Cancelled + reason |
| C4 | Meera | Download Payout File | After Anil confirms the KYC change | Oak Trust now ready | Batch #2: 1 LP, $350,000.00 |

### What you see

**Download Payout File popup (step B2)**

```
┌───────────────────────────────────────────────────────────────────────────┐
│  Download Payout File — Q3 2026 Income                                   ✕ │
│  Format: NACHA (confirmed by Anil Rao, Dec 10, 2026)                       │
│  Effective date: [12/11/2026]                                              │
│                                                                            │
│  Ready to pay — 3 payments                                                 │
│  Investor              Routing     Account   Type      Net payable         │
│  Meera Shah            021000021   ••4421    Checking  $400,000.00         │
│  Oak Trust LLC         121000358   ••9910    Checking  $350,000.00         │
│  R. Iyer               026009593   ••1187    Savings   $250,000.00         │
│                                              Total   $1,000,000.00         │
│                                                                            │
│  Left out — 3 payments (not in this file)                                  │
│  Blue Pine LP          $120,000.00  Bank change awaiting a second approver │
│  Harbor Family Office   $80,000.00  Routing number 02100002 is not 9 digits│
│  Cedar Partners         $50,000.00  Account type 'NRO Account' not ACH     │
│                                                                            │
│                                   [Cancel]  [Download File (3 payments)]   │
└───────────────────────────────────────────────────────────────────────────┘
```

Arithmetic:
- Ready: 400,000.00 + 350,000.00 + 250,000.00 = **1,000,000.00**
- Left out: 120,000.00 + 80,000.00 + 50,000.00 = 250,000.00
- Distribution net payable: 1,000,000.00 + 250,000.00 = **1,250,000.00** (matches the Payments tab total)

**Inside the NACHA file** (what the bank reads; one line each):

```
1  File header     — your bank 021000021, created Dec 10, 2026
5  Batch header    — PPD, "ALPHA GROWTH FUND I", Company ID 1234567890, "DISTRIB", effective 261211
6  Entry 22 Meera Shah     021000021 …4421  0040000000
6  Entry 32 R. Iyer        026009593 …1187  0025000000
8  Batch control   — 2 entries, $650,000.00
5  Batch header    — CCD (companies), same fund details
6  Entry 22 Oak Trust LLC  121000358 …9910  0035000000
8  Batch control   — 1 entry, $350,000.00
9  File control    — 2 batches, 3 entries, $1,000,000.00
```

- Individuals go in a **PPD** batch, companies and trusts in a **CCD** batch. Banks expect consumer and corporate
  payments to be kept apart.
- 22 = credit to a checking account, 32 = credit to a savings account.

**Bank template mapping (step A4)**

```
Payout File Format — Alpha Growth Fund I                 Status: Awaiting confirmation
Format: (•) Bank template   Template: bulk_ach_upload.xlsx [Replace]   Header row: [1]

Bank column        Fill with                     Example (Meera Shah)
───────────────────────────────────────────────────────────────────────
Payee Name         Investor name (KYC)           Meera Shah
Routing No         ABA Routing Number            021000021
Account No         Account number                12884421
Acct Type          Account type as C / S         C
Amount             Net payable                   400000.00
Payment Method     Fixed value: ACH              ACH
Effective Date     Effective date (MM/DD/YYYY)   12/11/2026
Reference          Folio number                  AGF-0012
Memo               Leave blank
```

### What goes wrong

- **Step B2 shows "Bank change awaiting a second approver" for Blue Pine LP.**
  - Why: Blue Pine's account number changed last week, and nobody has confirmed the change yet. Paying it now
    could send money to a hijacked account.
  - Fix: Anil verifies Blue Pine's KYC (existing Verify popup). Then Meera downloads again. Blue Pine is ready
    and goes into Batch #2, while the LPs in Batch #1 stay left out.
- **Step B1 refused: "This fund's payout file format is awaiting confirmation."**
  - Why: Meera changed the mapping yesterday.
  - Fix: Anil confirms it on the Payout File Format page.

### Summary: the minimum actions

| # | Action | Who | How often |
|---|---|---|---|
| 1 | Add/mark the ABA Routing Number field on the KYC form | Company admin | Once per firm |
| 2 | Set up the payout file format | Meera | Once per fund |
| 3 | Confirm the format | Anil | Once per fund (and after each change) |
| 4 | Download Payout File | Meera | Every distribution |
| 5 | Upload at the bank | Meera / bank user | Every distribution |
| 6 | Mark the batch Completed | Meera | Every distribution |

---

## User Stories

### US-1: Set up NACHA for a USD fund

**As a** fund admin, **I want** to enter my fund's ACH details once, **so that** every distribution can produce a
NACHA file.

**Acceptance criteria:**
- Fund › Actions shows **Payout File Format** to users who may edit the fund.
- NACHA is offered only for USD funds. For other currencies the choice is greyed out with the tooltip
  "NACHA files are for US dollar payments only".
- Required: bank routing number (9 digits, valid checksum), bank name, Company ID (10 characters), company name
  (max 16), entry description (max 10, default `DISTRIB`), routing number field.
- "Routing number field" lists the KYC's IFSC/SWIFT box and every KYC text field marked as a **bank code**
  payout field.
- Account type table lists the firm's account types, each set to Checking / Savings / Not ACH, pre-filled
  ("saving" → Savings; "current" or "checking" → Checking; anything else → Not ACH).
- Optional "Add a balancing debit to the fund's account", with the fund's account number. Off by default.

### US-2: Set up my bank's own template

**As a** fund admin, **I want** to upload my bank's bulk-payment sample and say what fills each column, **so that**
CapHive writes a file my bank accepts without CapHive writing code for my bank.

**Acceptance criteria:**
- Accepts `.xlsx` and `.csv`, up to 2 MB.
- Header row number (default 1). Rows above it are copied into every file unchanged.
- Each column found in the header row gets one "Fill with" choice: a CapHive value (see Validation Rules), a fixed value, or
  "Leave blank".
- Date values offer a format: MM/DD/YYYY, DD/MM/YYYY, YYYY-MM-DD, YYYYMMDD.
- Account type offers an output: Checking/Savings, C/S, 22/32, or the KYC's own wording.
- The page shows a live example row for the fund's first LP.
- Save refused unless at least one column is filled with Net payable and one with Account number.
- The output file has the same type as the upload (xlsx → xlsx, csv → csv).

### US-3: A second person confirms the format

**As an** approver, **I want** to confirm payout format changes made by someone else, **so that** no single
person can redirect a distribution.

**Acceptance criteria:**
- Saving any change sets the status to **Awaiting confirmation** and emails and notifies the fund's approvers
  (not the maker).
- **Confirm Format** is available to users with the Approver role who may edit the fund, other than the maker.
- The confirm popup shows action cards: the format, each column whose filling changed (old → new), any
  **fixed value** in a column, and who made the change.
- The maker sees the button greyed out: "You changed this format. Another approver must confirm it."
- If the maker is the firm's only approver, they may confirm. This is recorded as "confirmed by the person who made the
  change", just as with bank-detail changes.

### US-4: Download a payout file

**As a** fund admin, **I want** to download the bank file for an approved distribution, **so that** I can upload it
without retyping.

**Acceptance criteria:**
- **Download Payout File** appears in the distribution's Actions menu for users who may update the
  distribution.
- It is refused with a message when the distribution is not approved, the fund has no active format, or
  the format awaits confirmation.
- The preview shows ready and left-out payments with reasons, both totals, and the effective date picker.
- Downloading records a batch and returns the file named `<fund>-<distribution>-batch-<n>.<ach|xlsx|csv>`.
- If every payment is left out, the Download button is disabled and reads "Nothing ready to pay".

### US-5: Never put an LP in two files

**As a** fund admin, **I want** LPs already in an open batch to be left out, **so that** a second upload can't
pay them twice.

**Acceptance criteria:**
- A payment in an **open** batch is left out with "Already in open Batch #n".
- Cancelling a batch requires a reason (min 10 characters). Its not-completed payments become free again.
- A cancelled batch keeps its file and stays listed, labelled Cancelled with the reason.

### US-6: Mark the batch paid

**As a** fund admin, **I want** to mark a batch's payments Completed in one step, leaving out any the bank
returned, **so that** CapHive matches what the bank actually paid.

**Acceptance criteria:**
- Batch › **Mark Completed** opens a popup listing the batch's not-completed payments, all ticked.
- Confirming marks the ticked payments Completed with payment date = the batch's effective date. This is the same
  update as ticking Completed on a payment today, so notifications, journey and roll-ups behave as they do now.
- A batch whose payments are all completed shows **Closed**.
- Unticked payments stay in the open batch until it is cancelled.

### US-7: See and re-download past files

**As an** approver, **I want** to see each file that was downloaded and by whom, **so that** I can check what
went to the bank.

**Acceptance criteria:**
- Distribution › **Payout Files** tab lists batches: #, created by, created at, format, effective date,
  payments, total, status.
- Each batch opens to its payments (investor, routing, account last 4, amount, completed) and a
  **Download again** button that returns the **stored** file byte for byte. It does not regenerate the file.

---

## UI Behavior

### Fund › Payout File Format

```
┌─────────────────────────────────────────────────────────────────────────┐
│ Payout File Format — Alpha Growth Fund I         [Awaiting confirmation]│
│ ⓘ Changed by Meera Shah on Dec 10, 2026. Anil Rao was notified.         │
│                                                                         │
│ Format   (•) NACHA (US ACH)    ( ) Bank template                        │
│                                                                         │
│ Your bank                                                               │
│   Bank routing number  [021000021]     Bank name  [FIRST BANK OF AUSTIN]│
│ Your fund at the bank                                                   │
│   Company ID [1234567890]  Company name [ALPHA GROWTH I]                │
│   Entry description [DISTRIB]                                           │
│ LP details                                                              │
│   Routing number field  [ABA Routing Number ▾]                          │
│   Account types         Savings Account → [Savings ▾]                   │
│                         Current Account → [Checking ▾]                  │
│                         NRO Account     → [Not ACH ▾]                   │
│ [ ] Add a balancing debit to the fund's account                         │
│                                                                         │
│                              [Cancel] [Save]   [Confirm Format] (Anil)  │
└─────────────────────────────────────────────────────────────────────────┘
```

**Behavior notes:**
- Switching between NACHA and Bank template swaps the settings card without a reload.
- A routing number failing its checksum shows "021000022 is not a valid ABA routing number" under the box.
- The status badge is grey (No format), blue info (Awaiting confirmation) or green success (Active), using the theme badges.

### Distribution › Payout Files tab

```
┌────────────────────────────────────────────────────────────────────────────┐
│ Payments | Notification | Workflow | Payout Files                          │
├────────────────────────────────────────────────────────────────────────────┤
│ #  Created by   Created        Format  Effective    LPs  Total         Status │
│ 2  Meera Shah   Dec 15, 2026   NACHA   12/16/2026   1    $350,000.00   Open   │
│ 1  Meera Shah   Dec 10, 2026   NACHA   12/11/2026   3    $1,000,000.00 Cancelled│
│                                         "Oak Trust returned R03"            │
└────────────────────────────────────────────────────────────────────────────┘
```

**Behavior notes:**
- The tab appears for users who may update the distribution, and only once a batch exists or the fund has a format.
- Opening a batch shows its payments plus the buttons **Download again**, **Mark Completed** and **Cancel Batch**.
  Each button is hidden when it can't apply. For example, Cancel is hidden on a Closed batch.

---

## What This Feature Does NOT Cover

| Excluded | Covered In |
|---|---|
| Sending money through a bank or payments API | Later phase (payments API) |
| Matching bank-feed debits/returns to batches | Later phase (Plaid feed) |
| Wires / international payments (SWIFT) | Later phase |
| Collecting capital calls by ACH debit | Not planned |
| Bank holiday calendar for the effective date | Weekends only; GP adjusts |
| Built-in presets for named banks | Not planned (GP maps columns) |
| Changing the Distribution Payments Excel export | Unchanged |
| LP-facing notifications | Existing "Send Payment Notifications" |

---

## Validation Rules

| Field | Rule | Default |
|---|---|---|
| Format | NACHA only when fund currency is USD | None |
| Bank routing number (NACHA) | 9 digits + ABA checksum | — |
| Company ID | 1–10 characters, letters/digits | — |
| Company name | 1–16 characters | Fund name, cut to 16 |
| Bank name | 1–23 characters | — |
| Entry description | 1–10 characters | `DISTRIB` |
| Routing number field | IFSC/SWIFT box or a bank-code payout field | — |
| Template file | .xlsx/.csv, ≤ 2 MB, header row has ≥ 2 non-blank names | — |
| Header row | 1–20 | 1 |
| Fixed value | ≤ 100 characters | — |
| Mapping | Must include Net payable and Account number | — |
| Cancel reason | 10–500 characters | — |
| Effective date | Today or later | Next weekday |

**CapHive values a bank column can be filled with:** Investor name (KYC), Investing entity, Account number,
Routing number field, Account type, Bank name, Net payable, Effective date, Folio number, Distribution title,
Fund name, a fixed value, or blank.

**A payment is left out when** (first matching reason shown):
1. It is already Completed: "Already completed"
2. It is in an open batch: "Already in open Batch #n"
3. Net payable is zero or less: "Nothing to pay"
4. There is no KYC on the commitment: "No KYC on this folio"
5. Its KYC has a bank change awaiting a second approver: "Bank change awaiting a second approver"
6. The account number is blank (or, for NACHA, not 4–17 letters/digits): "Account number missing / invalid"
7. NACHA only: the routing field is blank, not 9 digits, or fails the checksum: "Routing number … is not valid"
8. NACHA only: the account type maps to Not ACH: "Account type 'NRO Account' is not set up for ACH"
9. NACHA only: the amount is over $99,999,999.99 (the most one ACH entry can carry): "Amount over $99,999,999.99 is too large for one ACH entry"

---

## Behavior Rules

| Scenario | What User Sees |
|---|---|
| Distribution not approved | Menu item greyed: "Approve the distribution before downloading a payout file" |
| Fund has no format | Menu item links to setup: "Set up this fund's payout file format first" |
| Format awaiting confirmation | Greyed: "This fund's payout file format is awaiting confirmation" |
| Everyone left out | Preview shows reasons; Download disabled "Nothing ready to pay" |
| Two people download at once | The second gets "Batch #1 was just created by Meera Shah — refresh to see what is left" |
| Format changed after Batch #1 | Batch #1 keeps its stored file; new batches use the new format |
| Payment completed by hand while in an open batch | Fine — batch counts it as completed |
| Payment deleted while in a batch | Batch keeps the row in its record (name, amount), marked "Payment deleted" |
| Bank-change confirmed after preview opened | Download re-checks; the file matches the re-check, popup says if counts changed |
| Non-USD fund with bank template | Amounts in fund currency, no currency symbol |

---

## Resolved Design Decisions

| # | Decision | Resolution |
|---|---|---|
| 1 | How do bank-specific layouts work? | GP uploads the bank's sample and maps columns; no per-bank code |
| 2 | Where does the ABA routing number live? | A KYC text field marked as a **bank code** payout field; KYC model unchanged |
| 3 | Preventing double payment | Each download records a batch; LPs in open batches are left out; cancel needs a reason |
| 4 | Does download mark payments paid? | No — "Mark Completed" on the batch after the bank confirms |
| 5 | Who confirms format changes? | A second approver; only-approver self-confirm recorded (same as bank changes) |
| 6 | Mixed individual and company LPs in NACHA | Two batches in one file: PPD (individuals), CCD (others) |
| 7 | Amount | Net payable as the Payments tab shows it (cut to whole cents) |
| 8 | Re-download | Returns the stored file, never regenerates |
| 9 | NACHA for non-USD | Not offered |

---

## Capabilities

### New Capabilities

- `funds/distribution-payout-files`: a fund's payout file format (NACHA or a mapped bank template) with
  second-person confirmation, the Download Payout File preview and file, payout batches (open, closed,
  cancelled), and marking a batch's payments completed.

### Modified Capabilities

<!-- None: KYC bank-change controls, distribution approval and payment completion keep their requirements; this
     feature reads them. -->

---

## Impact

- **Fund page:** new Actions menu item "Payout File Format" and its settings page.
- **Distribution page:** new Actions menu item "Download Payout File", and a new "Payout Files" tab.
- **New records:** the fund's payout format and the payout batches (with their stored files). Nothing existing is
  changed or migrated.
- **Notifications:** emails and in-app alerts to approvers when a format needs confirming and when a payout file is
  downloaded.
- **Reads (unchanged):** KYC bank details and payout fields, pending bank changes, distribution approval.
- **No new outside service.** Files are written inside CapHive.

---

## Benefits

1. No retyping: the bank's file comes straight from approved figures and verified bank details.
2. No double payments: every file is recorded, and an LP can't be in two open files.
3. No paying a hijacked account: LPs with an unconfirmed bank change are left out automatically.
4. Works with any bank: NACHA for US ACH, or your bank's own template, including Indian banks' bulk formats.
5. Audit trail: who downloaded what, when, the exact file, and who confirmed the format.

---

## FAQ

| Question | Answer |
|---|---|
| Does CapHive send the money? | No. You upload the file to your bank and the bank releases it. |
| Who can set up the format? | Users who can edit the fund. A different approver must confirm it. |
| Who can download a file? | Users who can update the distribution, once it is approved and the format is active. |
| My bank wants its own Excel, not NACHA — is that supported? | Yes. Upload its sample and map the columns. |
| Our LPs' routing numbers are in "Swift Code" — will that work? | Not for ACH. Add an "ABA Routing Number" field marked as a bank code payout field. |
| What if the bank rejects one payment? | Mark the others Completed, fix the KYC, cancel the batch, and download again. |
| Do LPs get an email? | Not from this feature. Use the existing "Send Payment Notifications" after completing payments. |
| Is anything migrated? | No. Existing distributions can download files as soon as the fund has an active format. |
| Does it change billing? | No. |
| Can it pay several distributions in one file? | No, one distribution per file. |

---

## Design Principle for the Next Phase

- Keep it DRY. Reuse the existing parts:
  - the payout-field list and pending-bank-change check (KYC bank-change controls)
  - the payment completion update (same path as ticking Completed)
  - the Pundit approver-role checks
  - the stored-file uploader
  - the existing popup and tab styling
- Risks to handle head-on:
  - **NACHA layout:** a fixed-width writer with tested padding, hashes and control totals. Keep it one small
    class with golden-file tests.
  - **Template reading/writing:** copy the header block and write rows only. Don't try to keep every Excel style.
  - **Format confirmation:** mirror the bank-change awaiting/confirmed pattern rather than inventing a new workflow.
  - **Concurrent downloads:** one lock per distribution while a batch is created.
