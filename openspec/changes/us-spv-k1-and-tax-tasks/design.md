# US SPV K-1 Delivery and Tax Tasks — Design

> **Audience:** Engineering. **Companions:** [Proposal](proposal.md) · [Specs](specs/) · [Business rules](business-rules.md) · [LLD](lld.md) · [Mocks](mocks.html)
> **Planning only, no code changes.** Changes to existing code need approval: [table](#changes-to-existing-code-needs-approval).
> **Legal dates:** every one needs lawyer/accountant confirmation. See [Legal facts and sources](#legal-facts-and-sources).

## Contents

- [1. The idea](#1-the-idea): [What this adds](#what-this-adds) · [Picture](#the-idea-in-one-picture) · [Key concepts](#key-concepts) · [Walkthrough](#walkthrough-one-example-start-to-finish) · [Key ideas](#key-ideas)
- [2. The same picture with real names](#2-the-same-picture-with-real-names): [Picture](#picture) · [What each box does](#what-each-box-does) · [One run](#one-run-end-to-end) · [Lifecycles](#lifecycles) · [What users see](#what-users-see) · [Design decisions](#design-decisions)
- [3. One card per box](#3-one-card-per-box): [①](#-upload-and-match) · [②](#-release) · [③](#-consent-and-access) · [④](#-delivery-and-opens) · [⑤](#-tax-rules) · [⑥](#-yearly-tasks) · [⑦](#-screens-and-reminders)
- [4. Reference](#4-reference): [What exists today](#what-exists-today) · [Legal facts](#legal-facts-and-sources) · [Classes](#class-diagram) · [Schema](#data-model-and-schema-changes) · [Existing code](#changes-to-existing-code-needs-approval) · [Contracts](#component-contracts) · [Notifications](#notifications) · [Cross-cutting](#cross-cutting-concerns) · [Patterns](#architecture-and-design-patterns) · [Security](#security) · [Worked examples](#worked-examples) · [Testing](#testing) · [Risks](#risks-and-open-questions) · [Post-deploy](#post-deploy-steps)

---

## 1. The idea

### What this adds

- A holding area for K-1 files: matched first, visible to investors only after release.
- Yearly tax tasks as new kinds of the existing `SpvFiling`, dated from tax rules built like the state rules.

### The idea in one picture

```mermaid
flowchart LR
    A["① Upload and match<br/>whose file is it"]
    B["② Release<br/>a person says go"]
    C["③ Consent and access<br/>who may see it, and how"]
    D["④ Delivery and opens<br/>did it reach them"]
    E["⑤ Tax rules<br/>what is due when"]
    F["⑥ Yearly tasks<br/>one row per duty"]
    G["⑦ Screens and reminders<br/>what needs action"]
    A -- "matched files" --> B
    B -- "released" --> C
    C -- "electronic<br/>or paper" --> D
    D -- "all delivered" --> F
    E -- "dates" --> F
    D -- "status" --> G
    F -- "due dates" --> G
```

### Key concepts

```mermaid
flowchart TB
    subgraph DOCS["Documents"]
        T["Tax document"] --> V["Newer version"]
        T --> DL["Delivery"]
        T --> OP["Open"]
        CO["Consent"] --> DL
    end
    subgraph DATES["Dates"]
        R["Tax rule"] --> K["Tax task"]
        X["Extension"] --> K
    end
    DL --> K
```

| Concept | What it is | Example | Stored in |
|---|---|---|---|
| Tax document | One accountant-prepared file for one investor, year and kind | Lena's federal K-1, 2027 | `spv_tax_documents` + `documents` |
| Expected investor | A distinct KYC with a commitment dated in or before the tax year | 18 for 2027 | computed |
| Unmatched / Matched | Investor unknown / known; not visible | `K1_scan_17.pdf` | `spv_tax_documents.status` |
| Released | Visible to that investor | Mar 10, 2028 | same |
| Replaced / Withdrawn | Superseded by a correction / taken back | | same |
| Consent | Latest answer on electronic delivery, per KYC | agreed Jan 20, 2028 | `spv_tax_consents` |
| Delivered | See below | Mar 10, 2028 | `delivered_on`, `delivery_method` |
| Opened | An investor-side person opened the document page | Mar 11, 2028 | `viewed_bies` (existing) |
| Tax task | One duty for one tax year | Form 1065, 2027 | `spv_filings` (existing) |
| Tax rule | Month, day, extension, source, review date | Mar 15, 6 months | `us_tax_rules` |
| Pending legal review | No professional has confirmed the rule | every seed rule | `us_tax_rules.legal_reviewed_on` blank |

#### Delivered

- **What:** our record that the K-1 was furnished. **Why:** the K-1 task may close only on this, not on "uploaded".

| Way | Needs | Date used |
|---|---|---|
| Electronic | released + consent in force + a contact notified | day of notice |
| Paper | a person records posting it | posting date |

- **Does NOT cover:** whether the investor read it, or whether an email bounced (see [risks](#risks-and-open-questions)).
- **Undo:** withdrawing the document clears it. Withdrawing consent later does not.

### Walkthrough: one example, start to finish

Northstar SPV I, 18 investors holding 19 folios (Ben has two). The [worked examples](business-rules.md#shared-setup) use three of them. ✓ done, ● waiting on this.

| # | When | What happens | Behind the scenes | Result |
|---|---|---|---|---|
| 1 | Jan 1, 2028 | Year 2027 has ended | Yearly tasks (⑥) reads tax rules (⑤) | **● Form 1065, Mar 15**<br>● K-1s, Mar 15<br>● Delaware tax, Jun 1 |
| 2 | Mar 9 | Priya uploads the ZIP | Upload (①) matches 17 by folio | **● Choose 1 investor** |
| 3 | Mar 10 | She picks Omar for the last file and releases 18 | Release (②); consent (③) finds Omar has none | ✓ 17 delivered<br>**● Paper copy for Omar** |
| 4 | Mar 11 | Lena opens hers | Opens (④) reads `viewed_bies` | 1 opened |
| 5 | Mar 12 | Omar's copy is posted | Delivery (④) tells the task (⑥) | ✓ K-1s closed<br>**● Form 1065** |
| 6 | Mar 20 | Ben's K-1 was wrong (mistake); withdrawn | Access ends; the K-1 task reopens, now overdue | **● K-1s: 1 left**<br>● Form 1065 |
| 7 | Mar 22 | Corrected K-1 released | Release (②) | ✓ K-1s closed<br>**● Form 1065** (overdue, stalled) |

**What to notice:** nobody typed a due date; the wrong file was contained by one click; the open Form 1065 stays visible until proof is uploaded.

### Key ideas

| # | Idea | In one line | Card |
|---|---|---|---|
| 1 | Held until released | Visibility follows the tax document, not the folder | [②](#-release) |
| 2 | Never guess the investor | Unclear means a person chooses | [①](#-upload-and-match) |
| 3 | Delivered is not Opened | Two facts, two columns | [④](#-delivery-and-opens) |
| 4 | One tracker | Tax tasks reuse filings, proof, reminders, calendar | [⑥](#-yearly-tasks) |
| 5 | Dates are data | Source and review date on every rule | [⑤](#-tax-rules) |

**FAQ**

| Question | Answer |
|---|---|
| Does CapHive check the K-1's figures? | No. The accountant owns them. |

---

## 2. The same picture with real names

### Picture

```mermaid
flowchart LR
    classDef new fill:#d4edda,stroke:#2e7d32,color:#000
    classDef mod fill:#fff3cd,stroke:#b8860b,color:#000
    A["① ImportSpvTaxDocs<br/>ImportUpload<br/><i>unzips and matches</i>"]:::new
    B["② SpvTaxRelease<br/>SpvTaxDocument<br/><i>changes what is visible</i>"]:::new
    C["③ SpvTaxDocumentPolicy<br/>SpvTaxConsent<br/><i>who, and how</i>"]:::new
    D["④ SpvTaxDelivery<br/>SpvTaxOpens<br/><i>delivered, opened</i>"]:::new
    E["⑤ UsTaxRule<br/><i>month, day, source</i>"]:::new
    F["⑥ SpvTaxTaskSync<br/>SpvFiling<br/><i>creates and dates rows</i>"]:::mod
    G["⑦ Tax documents tab,<br/>Filings, FundDeadlines<br/><i>shows and reminds</i>"]:::mod
    A -- "matched rows" --> B
    B -- "released rows" --> C
    C -- "consent<br/>in force?" --> D
    D -- "delivered<br/>count" --> F
    E -- "due_on(year)" --> F
    D -- "status" --> G
    F -- "due_on" --> G
    click A "#-upload-and-match"
    click B "#-release"
    click C "#-consent-and-access"
    click D "#-delivery-and-opens"
    click E "#-tax-rules"
    click F "#-yearly-tasks"
    click G "#-screens-and-reminders"
```

Green new, amber modified. Pack for documents: `app/packs/funds/spv_tax` (new). Tax tasks and rules: `app/packs/funds/spv_filings` (existing).

### What each box does

| # | Box | What it does | When | What it decides | Details |
|---|---|---|---|---|---|
| ① | `ImportSpvTaxDocs` | One held row and `Document` per PDF | import job | investor, or unmatched | [→](#-upload-and-match) |
| ② | `SpvTaxRelease` | Release, correct, withdraw | request + job | what is current | [→](#-release) |
| ③ | `SpvTaxDocumentPolicy`, `SpvTaxConsent` | Access; consent log | every request | who may open | [→](#-consent-and-access) |
| ④ | `SpvTaxDelivery`, `SpvTaxOpens` | Delivery date; opens | release, paper entry, page | delivered or not | [→](#-delivery-and-opens) |
| ⑤ | `UsTaxRule` | Default + firm rule | sync | due date | [→](#-tax-rules) |
| ⑥ | `SpvTaxTaskSync` | Yearly rows | nightly, after extension | what is owed | [→](#-yearly-tasks) |
| ⑦ | screens, notifier | List, tabs, reminders | request, daily | who is told | [→](#-screens-and-reminders) |

### One run, end to end

```mermaid
sequenceDiagram
    actor P as Priya
    participant I as ImportSpvTaxDocs
    participant R as SpvTaxRelease
    participant DB as Database
    actor L as Lena
    participant S as SpvTaxTaskSync
    P->>I: ZIP, tax year 2027
    I->>DB: held rows, matched by folio
    P->>R: release matched
    R->>DB: status released, delivered_on
    R-->>L: email, sign-in link only
    L->>DB: opens document (viewed_bies)
    R->>S: progress(fund, 2027)
    S->>DB: close K-1 task when all delivered
```

### Lifecycles

Tax document (stored):

```mermaid
stateDiagram-v2
    [*] --> unmatched: no clear folio
    [*] --> matched: folio found
    unmatched --> matched: person<br/>chooses
    matched --> released: release
    released --> replaced: correction<br/>released
    released --> withdrawn: with reason
    matched --> [*]: removed
    unmatched --> [*]: removed
```

Tax tasks keep the `SpvFiling` lifecycle (open, evidenced, not required; Scheduled/Due/Overdue derived). One addition: the K-1 task goes evidenced → open when a delivery is undone.

### What users see

| Where | Today | After | Who |
|---|---|---|---|
| SPV page (firm) | — | Tax documents tab | fund staff |
| SPV page (investor) | — | Tax documents section: consent, own files | investor contacts |
| Filings list and tab | Form D, state notices | + tax tasks, "Tax" filter | fund staff |
| Tax rules | — | list and form | support, firm admin |

```
① Tax year [2027 v]                        ② [Upload] [Release 17]
③ [18 Expected] [0 Released] [0 Delivered] [0 Opened]
④ Investor        Folio   File             Matched by   Status            Actions
   Lena Ortiz      F-0002  K1_F-0002.pdf    File name    Ready to release  v
   Choose investor         K1_scan_17.pdf   —            Needs investor    v
```

| Step | The user… | They see |
|---|---|---|
| ① | picks the year | that year's rows |
| ② | uploads, then releases | summary cards: files, emails, paper copies needed |
| ③ | reads cards | counts of the rows below; an expected investor with no file has a "No file yet" row, and replaced or withdrawn files are not counted |
| ④ | opens each file, fixes matches | row updates in place |

**Differences from GTM mocks S17/S18:** "Downloaded" → "Opened" (downloads are not recorded); Delivered and paper copies added; tax-adviser access not included; "Published" → "Released". HTML mocks for approval: [mocks.html](mocks.html) (needs the dev server on 3001 for its styles).

**Screen standards**

| Screen | Kind | Copies | Breadcrumbs | Tabs | Turbo | Stats cards | Filter + search | Actions | Help | Full width |
|---|---|---|---|---|---|---|---|---|---|---|
| Tax documents (firm) | tab | Filings tab `spv_offerings/show` + `spv_filings/_grid_stats` | fund | lazy pill | frame; row streams | 4, = rows of the year | year, status, search | header Upload, Release; row dropdown | title ⓘ, column help, empty state | yes |
| Tax documents (investor) | accordion section (the investor fund page has no pills) | `funds/_investor_fund_details` section, document list table | fund | lazy section | frame | none | year | Open; Agree / Withdraw consent | notice text, tooltip | yes |
| Upload, choose investor, remove, paper copy, withdraw, withdraw consent, extension, add task | modal | `spv_filings/_modal`, `new_evidence` | — | — | stream closes modal | — | — | Save | field tooltips | — |
| Release | confirm | action-summary cards | — | — | stream | 3 | — | Release | what emails go out | — |
| Filings | index | itself | unchanged | — | unchanged | unchanged counts | + Tax / Securities | row: Record extension | source tooltip | yes |
| Tax rules | index + form | `us_state_filing_rules/index`, `new` | Tax rules | — | grid frame | none | firm/default | New rule, Record review | source link | yes |

### Design decisions

| # | Decision | Why |
|---|---|---|
| D1 | `Document` is owned by `SpvTaxDocument` | access follows release |
| D2 | Tax tasks are `SpvFiling` kinds | proof, reminders, calendar already built |
| D3 | `us_tax_rules`, a sibling of the state rules | different shape, same pattern |
| D4 | Consent decides "delivered", not access | matches the IRS rule's purpose |
| D5 | Match by folio only | never guess with tax data |
| D6 | Opens from `viewed_bies` | already recorded |

#### D1. Document owned by the tax document
- **Problem:** Fund Docs import puts the file on the commitment. `DocumentPolicy#show?` then lets that investor open it at once, before anyone has checked the match.
- **Decision:** `documents.owner` = `SpvTaxDocument`; its policy lets an investor in only when released. Folder outside the fund's own folder, as `SpvFiling#folder_path` does, and with no access rights.
- **Why:** one rule in one policy; release and withdraw move no files.
- **Not chosen:** a private folder then a move (two copies of the truth); a "released" flag on `documents` (changes a core model).
- **Where:** `SpvTaxDocument`, `SpvTaxDocumentPolicy`.

#### D2. Tax tasks are filings
- **Problem:** tax duties need dates, proof, reminders, a list and calendar entries.
- **Decision:** add kinds to `SpvFiling`; a separate `SpvTaxTaskSync` owns those rows.
- **Why:** everything except the dates exists already.
- **Not chosen:** general `Task` rows (no proof, no derived overdue, no "not required"); compliance packs (need Compliance switched on; India defaults).
- **Must change:** `SpvFilingSync#retire` marks every open row it did not ask for as "No longer needed", so it would close all tax tasks the same night. It must read securities kinds only (E17).
- **Where:** `SpvFiling`, `SpvFilingSync`, `SpvTaxTaskSync`.

#### D3. Own rule table
- **Problem:** `us_state_filing_rules` counts days after a sale; tax dates are a month and day.
- **Decision:** `us_tax_rules` with the same conventions: blank `entity_id` = default, firm row wins, rows added not edited, source, review date.
- **Not chosen:** more nullable columns on the state rules.
- **Where:** `UsTaxRule`.

#### D4. Consent
- **Problem:** electronic-only delivery appears to need the investor's consent.
- **Decision:** everyone can open a released K-1; without consent the row asks for a paper copy and the K-1 task stays open.
- **Why:** useful to the investor, honest in the record.
- **Not chosen:** hiding it from investors without consent; treating signup as consent.
- **Where:** `SpvTaxConsent`, `SpvTaxDelivery`.

#### D5. Matching by folio number only
- **Problem:** accountants name files in many ways; a wrong match discloses tax data.
- **Decision:** whole folio in the file name, or an `index.xlsx`; else a person chooses. Release always follows a check.
- **Not chosen:** investor names (duplicates, spelling); tax ID in file names (puts it in logs); reading the tax ID inside the PDF as a cross-check. That last one is worth adding later, but masked numbers and scans make it unreliable alone.
- **Where:** `ImportSpvTaxDocs`.

#### D6. Opens
- **Problem:** who has seen it?
- **Decision:** reuse `viewed_bies`, written by `DocumentsController#show`: `created_at` = first, `updated_at` = last, `count`. Investor pages link only to that page, never to a raw file URL.
- **Limit:** a download is not recorded separately; the label says "Opened".
- **Where:** `SpvTaxOpens`.

**FAQ**

| Question | Answer |
|---|---|
| Why not extend Fund Docs import? | Its files are visible on import, and other funds rely on that. Its unzip and safe-path helpers are reused. |

---

## 3. One card per box

### ① Upload and match

| Owns | Reads | Produces |
|---|---|---|
| held rows | ZIP, optional index, folios of the SPV | matched / unmatched rows |

```mermaid
flowchart TD
    A{"PDF by content?"} -- "no" --> X["refused, reason<br/>in results file"]
    A -- "yes" --> B{"named in<br/>index.xlsx?"}
    B -- "yes" --> C["use its folio"]
    B -- "no" --> D["whole folios<br/>in file name"]
    C --> E{"how many<br/>investors?"}
    D --> E
    E -- "one" --> M["matched"]
    E -- "none or<br/>several" --> U["unmatched"]
```

- New import type `SpvTaxDocs` on `ImportUpload` (owner = the SPV): job, progress and results file come with it.
- `F-1` does not match `F-10`: the characters either side of a folio must not be letters or digits.
- One K-1 per **KYC** (the investing entity), not per folio. Two folios of one KYC count as one investor.
- Index columns: File Name, Folio No, Kind, State. Kinds: federal K-1, state K-1 (needs a state), other tax document.
- Uploading again before release replaces the held row for the same investor, year, kind and state.

**Worked examples:** [H1–H2, E1–E5, X2–X3](business-rules.md#1-upload-and-match--phase-1)

**FAQ**

| Question | Answer |
|---|---|
| Schedule K-3? | Bundle it in the K-1 PDF, or send as "other tax document". |

### ② Release

| Owns | Reads | Produces |
|---|---|---|
| status changes | matched rows | released rows, notices |

- Under `fund.with_lock`; only `matched` rows; a second click finds none (E10).
- One current document per (KYC, tax year, kind, state). Another is refused unless uploaded as a correction.
- Correction: the old row becomes `replaced` when the new one is **released**, not when uploaded. The investor sees the old one labelled "Replaced".
- Withdraw: reason required; access ends on the next request; opens so far are kept and shown.

**Worked examples:** [H3, E10, X4, X6](business-rules.md#2-release-consent-and-opens--phase-2) · [H7–H8, X8](business-rules.md#3-correction-and-withdrawal--phase-3)

**FAQ**

| Question | Answer |
|---|---|
| Second approver? | Not in this version; release is confirmed on summary cards. See [question 5](#risks-and-open-questions). |

### ③ Consent and access

| Owns | Reads | Produces |
|---|---|---|
| `spv_tax_consents`, access rule | commitment access | who may open; consent in force |

| Role | See held | See released | Upload, release, withdraw | Consent |
|---|---|---|---|---|
| Fund staff, can view SPV | yes | yes | no | view |
| Fund staff, can edit SPV | yes | yes | yes | view |
| Investor contact who can see the commitment | no | own only | no | give, withdraw |
| Investor's advisor who can see the commitment | no | own only | no | no |
| Other investor, other firm | no | no | no | no |

- Staff rule: `SpvFilingAccess.fund_viewable?` / `fund_editable?`. Investor rule: `released` or `replaced`, and `CapitalCommitmentPolicy#show?` on the row's commitment.
- Consent is append-only: action, person, time, wording version. The newest row counts.
- Consent covers all US SPVs of the firm, and the wording says so.
- The wording is shown before consent: paper alternative, scope, how to withdraw, contact changes, what software is needed. **The text must come from counsel.**

**Worked examples:** [H4, E6, E8–E9, X1, X5](business-rules.md#2-release-consent-and-opens--phase-2)

**FAQ**

| Question | Answer |
|---|---|
| Can the GP record consent for an investor? | No. |

### ④ Delivery and opens

| Owns | Reads | Produces |
|---|---|---|
| `delivered_on`, `delivery_method`, `notified_at` | consent, contacts, `viewed_bies` | delivered count, opens |

- Contacts: `Investor#notification_users(tax_document)`, which already drops people without access.
- No contact → "No one to notify"; not delivered.
- Consent given after release → notice sent, delivered from that day.
- Opens count people who are contacts or advisors of **that investor**. Staff previews never count.
- One grouped `viewed_bies` query per page.

**Worked examples:** [H5–H6, E6–E9, E11](business-rules.md#2-release-consent-and-opens--phase-2)

**FAQ**

| Question | Answer |
|---|---|
| Support opens it while signed in as the investor? | It would count, as today for all documents. Listed as a risk. |

### ⑤ Tax rules

| Owns | Reads | Produces |
|---|---|---|
| `us_tax_rules` | — | due date for a kind, state and year |

- Fields: kind, state, month, day, extension months, moves off weekends, when it applies, amount note, source, checked date, review date.
- Seed: [the rules marked "Seeded"](#legal-facts-and-sources), all "Pending legal review".
- A review adds a new row version. A rule change re-dates open rows only.

**Worked examples:** [E18–E20](business-rules.md#4-yearly-tax-tasks--phase-4)

**FAQ**

| Question | Answer |
|---|---|
| Does CapHive compute the tax? | No. The amount is a note. |

### ⑥ Yearly tasks

| Owns | Reads | Produces |
|---|---|---|
| tax rows of `spv_filings` | rules, first sale date, `spv_settings`, KYC country | rows, re-dates |

```mermaid
flowchart TD
    A{"US SPV, first sale<br/>confirmed?"} -- "no" --> Z["nothing"]
    A -- "yes" --> B["year = last<br/>ended year"]
    B --> C{"between first sale<br/>and last tax year?"}
    C -- "no" --> Z
    C -- "yes" --> D["Form 1065, K-1s"]
    D --> E["formation state<br/>tax, if a rule"]
    E --> F{"member outside<br/>the US?"}
    F -- "yes" --> G["8804/8805 and<br/>1042/1042-S:<br/>ask accountant"]
```

| Kind | Applies | Closes |
|---|---|---|
| `form_1065` | every SPV | proof |
| `k1_delivery` | every SPV | by itself when all delivered |
| `form_8804`, `form_1042` | member outside the US; accountant decides | proof, or not required |
| `state_entity_tax` | formation state has a rule | proof |
| `other_tax` | added by hand (state return, registered agent, first-year or older return) | proof |

- Calendar tax year only. Investors' home states do **not** create state returns: that depends on where the SPV does business, so a person adds them.
- Unique key `(fund_id, kind, state, sequence)` is reused with `sequence` = tax year.
- Extension: recorded on Form 1065, moves Form 1065 and K-1 rows; the original date is kept.
- Closing the securities offering does not stop tax tasks; "last tax year" does.

**Worked examples:** [H9–H12, E12–E22, X9–X10](business-rules.md#4-yearly-tax-tasks--phase-4)

**FAQ**

| Question | Answer |
|---|---|
| Single-member SPV? | It may not file Form 1065. Mark not required; accountant to confirm. |

### ⑦ Screens and reminders

| Verb and path | Action | Responds |
|---|---|---|
| GET `/funds/:fund_id/spv_tax_documents` | list (staff or investor view) | frame |
| POST same | upload | stream |
| PATCH `/spv_tax_documents/:id/match` · `/paper` · `/withdraw` | row actions | stream |
| POST `/funds/:fund_id/spv_tax_documents/release` | release matched | stream |
| DELETE `/spv_tax_documents/:id` | remove a held file | stream |
| POST `/funds/:fund_id/spv_tax_consent` | give or withdraw | stream |
| PATCH `/spv_filings/:id/extension` · POST `/funds/:fund_id/tax_tasks` | extension, add task | stream |
| `/us_tax_rules` | index, new, create | html |

- Tax tasks remind at 30 days, not 7: the accountant needs lead time. Overdue as today.

**Worked examples:** [E21, X7, X10](business-rules.md#4-yearly-tax-tasks--phase-4)

**FAQ**

| Question | Answer |
|---|---|
| New menu entry? | No. |

---

## 4. Reference

### What exists today

Read in code on 2026-12-29; nothing was run.

| Piece | Where | Verdict |
|---|---|---|
| ZIP + `index.xlsx`, matched by folio | `capital_commitments/services/import_fund_docs.rb` | exists; no check before the investor can see it. The later-phases note that "nothing matches a file to an investor" misses this |
| Visibility from the owner's policy | `core/documents/policies/document_policy.rb` `show?` | reused (D1) |
| Opens | `documents_controller.rb` `show` → `ViewedBy`; `DocumentReadingActivity` | reused (D6) |
| Filing rows, proof, not required | `funds/spv_filings` | reused, extended |
| Reminders, calendar | `SpvFilingReminderJob`, `FundDeadlines` `filings` source | reused |
| Contacts filtered by access | `Investor#notification_users` | reused |
| Tax forms, tax ID, country | `InvestorTaxForm`, `UsTaxIdentity` | country read; no tax ID read |
| Formation state | `spv_settings.formation_state` | reused |
| Consent, holding area, corrections, tax dates | — | missing |

### Legal facts and sources

**Every row needs lawyer/accountant confirmation before clients rely on it.** Read 2026-12-29. IRS pages were for the then-current form edition; re-check each year.

| Fact | Source | Used as | Status |
|---|---|---|---|
| Form 1065 is due the 15th day of the 3rd month after the tax year (Mar 15 for calendar years) | [IRS, Form 1065 instructions (2025)](https://www.irs.gov/instructions/i1065) | Seeded | **Confirm** |
| K-1s are due to partners on or before the day the return is required to be filed | [26 USC 6031(b)](https://www.law.cornell.edu/uscode/text/26/6031) | Seeded, same date | **Confirm**, including that an extension also moves the K-1 date |
| Form 7004 extends "generally" by 6 months and is filed by the original due date | [IRS, Form 7004 instructions](https://www.irs.gov/instructions/i7004) | Seeded, 6 months | **Confirm** for Form 1065 |
| Weekend or legal holiday → next business day | [IRS, Form 8804 instructions](https://www.irs.gov/instructions/i8804) | Federal rules roll | **Confirm** for Form 1065 |
| Forms 8804/8805: 15th day of the 3rd month, if there is US business income for foreign partners | same | Seeded, "accountant decides" | **Confirm** |
| Form 1042-S: Mar 15 of the next year | [IRS, Form 1042-S instructions](https://www.irs.gov/instructions/i1042s) | Seeded, "accountant decides" | **Confirm** |
| Form 1042: Mar 15 of the next year | [IRS, Form 1042 instructions](https://www.irs.gov/instructions/i1042) | same task | **Confirm** |
| Delaware LLC tax: due by Jun 1 for the prior year; 400 USD; late penalty 200 USD plus 1.5% a month; no annual report | [Delaware Division of Corporations](https://corp.delaware.gov/alt-entitytaxinstructions/) | Seeded, no weekend roll | **Confirm** amount (sources we read earlier disagreed) and weekend rule |
| California LLC tax of 800 USD, 15th day of the 4th month of the year; return date shown as 3rd or 4th month | [FTB due dates](https://www.ftb.ca.gov/file/when-to-file/due-dates-business.html) (search excerpt only; page not read) | **Not seeded** | Unconfirmed |
| Electronic K-1 needs the partner's affirmative consent, with disclosures first | [Rev. Proc. 2012-17, §§4–5](https://www.irs.gov/irb/2012-10_IRB) | Consent (③) | **Confirm**, and supply wording |
| Notice must say "IMPORTANT TAX RETURN DOCUMENT AVAILABLE", in the subject if by email | same, §7.01 | Email subject | **Confirm** |
| Bounced notice with no new address: mail or hand over within 30 days | same, §7.02 | Paper copy | **Confirm** |
| Corrected K-1: furnish and notify within 30 days | same, §8.01 | Notice sent on release; no timer | **Confirm** |
| Keep online until the later of 12 months after the tax year ends and 6 months after issue | same, §9.01 | Never deleted by the system | **Confirm** |
| The partner's tax ID may be shortened on the partner's copy | [Form 1065 instructions](https://www.irs.gov/instructions/i1065) | Advice to accountants | **Confirm** |

### Class diagram

```mermaid
classDiagram
    namespace Documents_pack_spv_tax {
        class SpvTaxDocument {
            +current?()
            +delivered?()
        }
        class SpvTaxConsent {
            +in_force(kyc)$
        }
        class ImportSpvTaxDocs
        class SpvTaxRelease {
            +release(fund, year, user)
            +withdraw(doc, reason, user)
        }
        class SpvTaxDelivery {
            +progress(fund, year)
        }
        class SpvTaxOpens {
            +for(documents)
        }
        class SpvTaxDocumentPolicy
        class SpvTaxNotifier
    }
    namespace Filings_pack {
        class UsTaxRule {
            +due_on(year)
        }
        class SpvTaxTaskSync {
            +call(fund)
        }
        class SpvFiling {
            +tax?()
        }
    }
    ImportSpvTaxDocs --> SpvTaxDocument
    SpvTaxRelease --> SpvTaxDocument
    SpvTaxRelease --> SpvTaxDelivery
    SpvTaxDelivery --> SpvTaxConsent
    SpvTaxDelivery --> SpvTaxTaskSync
    SpvTaxTaskSync --> UsTaxRule
    SpvTaxTaskSync --> SpvFiling
```

### Data model and schema changes

```mermaid
erDiagram
    funds ||--o{ spv_tax_documents : has
    investor_kycs ||--o{ spv_tax_documents : receives
    investor_kycs ||--o{ spv_tax_consents : gives
    spv_tax_documents ||--o| spv_tax_documents : replaces
    spv_tax_documents ||--|| documents : file
    us_tax_rules ||--o{ spv_filings : dates
    funds ||--o{ spv_filings : owes
```

**`spv_tax_documents`** (new): holds a file's investor, visibility and delivery apart from the core `documents` table.

| Column / index | What changed | Why it's needed |
|---|---|---|
| `entity_id`, `fund_id` | Added | tenancy, listing |
| `investor_kyc_id`, `capital_commitment_id` | Added, null | who it is for; blank = unmatched; commitment decides access |
| `tax_year` | Added | grouping |
| `kind`, `state` | Added | federal K-1, state K-1, other |
| `file_name`, `matched_by` | Added | show how it was matched |
| `status` | Added | lifecycle |
| `replaces_id` | Added, null | correction chain |
| `import_upload_id` | Added | which upload |
| `released_at`, `released_by_id` | Added | who said go |
| `notified_at`, `delivered_on`, `delivery_method` | Added | delivery record; send once |
| `withdrawn_at`, `withdrawn_by_id`, `withdrawn_reason` | Added | audit |
| `document_folder_id` | Added | `WithFolder` |
| index `(fund_id, tax_year, status)` | Added | tab and cards |
| index `(investor_kyc_id, tax_year)` | Added | investor view, duplicate check |

**`spv_tax_consents`** (new, append-only): proof of consent.

| Column / index | What changed | Why it's needed |
|---|---|---|
| `entity_id`, `investor_kyc_id` | Added | whose consent, to which firm |
| `action` | Added | given or withdrawn |
| `wording_version` | Added | what they were shown |
| `user_id`, `created_at` | Added | who and when |
| index `(investor_kyc_id, id)` | Added | newest row |

**`us_tax_rules`** (new): dates as data.

| Column / index | What changed | Why it's needed |
|---|---|---|
| `entity_id` | Added, null | blank = default |
| `kind`, `state` | Added | which duty |
| `due_month`, `due_day` | Added | date in the year after the tax year |
| `extension_months` | Added, null | blank = no extension offered |
| `rolls` | Added | move off weekends and holidays |
| `applies` | Added | always, formation state, foreign member |
| `amount_note` | Added | shown, never computed |
| `source_url`, `checked_on`, `legal_reviewed_on` | Added | trust |
| `effective_from`, `created_by_id` | Added | versions |
| index `(kind, state, entity_id, effective_from)` | Added | lookup |

**`spv_filings`** (existing): carries tax rows.

| Column | What changed | Why it's needed |
|---|---|---|
| `tax_year` | Added, null | shown and filtered; null = securities row |
| `tax_rule_id` | Added, null | which rule dated it |
| `label` | Added, null | name of a hand-added task |
| `extension_filed_on`, `original_due_on` | Added, null | extension and what it moved |

**`spv_settings`** (existing): `final_tax_year` added, null: tasks must stop when the SPV ends.

### Changes to existing code (needs approval)

| # | Existing item | Change | Effect on today's users |
|---|---|---|---|
| 1 | `SpvFiling` | tax kinds, names, `securities` / `tax` scopes, review badge from either rule, "Tax preparer" as filed-by | none |
| 2 | `SpvFilingSync` | read and retire securities rows only | none; protects tax rows |
| 3 | `SpvFilingNightlyJob`, `SpvFilingReminderJob` | also run the tax sync; 30-day lead for tax rows | none for Form D |
| 4 | Filings list, tab, page | Tax filter, extension action, add task | more rows for US SPV firms |
| 5 | `SpvSetting` and SPV edit form | last tax year | none |
| 6 | `ImportUpload::TYPES` | `SpvTaxDocs` | none |
| 7 | Fund page: owner and investor tab partials | one pill for US SPVs | none for other funds |
| 8 | Both schema files, routes | tables, columns | none |

`Document`, `DocumentPolicy`, `ViewedBy`, `CapitalCommitment`, `InvestorKyc`, `ApplicationMailer`, Fund Docs import: **not changed**.

### Component contracts

| From → To | Contract | Direction rule |
|---|---|---|
| ① → ② | rows with status `matched` | upload never releases |
| ② → ③ | status | policy reads, never writes |
| ③ → ④ | `SpvTaxConsent.in_force(kyc)` | consent never changes status |
| ④ → ⑥ | `SpvTaxDelivery.progress(fund, year)` → delivered, expected | only ⑥ writes the task |
| ⑤ → ⑥ | `UsTaxRule.due_on(year)` | rules loaded once |
| ④⑥ → ⑦ | policy-scoped rows | investors never see tasks |

### Notifications

| Notification | Trigger | Recipients | Channel | Customisable | Default | Sent once? |
|---|---|---|---|---|---|---|
| Tax document available | release, correction, or consent after release | approved contacts of that investor who can see it (advisors only if so approved) | in-app + email | body yes, subject **no** (fixed phrase, see legal facts) | on | once with consent: sent only while `delivered_on` is blank |
| Released without consent | same | same; text says a paper copy follows | same | body yes | on | once: sent only while `notified_at` is blank. Consent given later still sends the row above (E8) |
| Upload finished | import job ends | the uploader | in-app | no | on | per upload |
| Tax task due in 30 days, overdue | daily job | `Compliance` tag with fund access, else company admins (`SpvFilingNotices.watchers`) | in-app + email | no | on | `reminded_on`, `overdue_notified_on` |
| New yearly tasks | sync creates rows | same | in-app + email | no | on | one per SPV per year |
| Withdrawn | — | **no one**: the GP tells the investor, on advice | — | — | — | — |

Emails carry a sign-in link and no attachment, investor name or tax ID. New mailer in `spv_tax`; no base mailer change.

### Cross-cutting concerns

**Transactions:** release per SPV under `with_lock`; emails after commit. The import commits per file, so one bad file does not stop the rest.

| Failure | Handling | Who knows |
|---|---|---|
| Bad file in ZIP | row in results file | uploader |
| Email job fails | retried; `notified_at` unset, so not delivered | row shows "Not notified" |
| Sync fails for one SPV | others continue | error tracker |

**Query budget**

| Page / job | Rows | Queries | Preloads / grouped | Per-row avoided |
|---|---|---|---|---|
| Tax documents tab (firm) | ≤ 250 | ≤ 18 | commitment, KYC, document; consents, opens and contacts grouped | policy per row |
| Tab (investor) | ≤ 20 | ≤ 15 | commitment, document | same |
| Filings list | 10–500 | today's + 1 | `tax_rule` | — |
| Tax rules | ≤ 60 | ≤ 8 | — | — |
| Release | ≤ 250 | ≤ 15 + 2 per investor written | contacts in one load | consent per row |
| Import | ≤ 500 files | ≤ 10 + 6 per file saved | folios once | folio lookup |
| Nightly sync | per SPV | ≤ 12 | rules once per run | — |

### Architecture and design patterns

| # | Pattern | Application | Reused | Where |
|---|---|---|---|---|
| 1 | Pack boundaries | new `spv_tax`; tasks stay in `spv_filings` | pack layout | all |
| 2 | Thin controllers | `.call` services | `SpvFilingEvidence` | ②④ |
| 3 | Single responsibility | match, release, delivery apart | — | ①②④ |
| 4 | Reuse first | `WithFolder`, `ImportUtil`, `ViewedBy`, `UsBusinessDay` | yes | all |
| 5 | Config as data | default + firm rule | `UsStateFilingRule` | ⑤ |
| 6 | State machine | moves only in services | diagram above | ② |
| 7 | Append-only | consents, rule versions, document versions | `InvestorTaxForm` | ②③⑤ |
| 8 | Background work | import and email jobs, nightly sync | `SpvFilingNightlyJob` | ①⑥ |
| 9 | Notifications | one notifier picks recipients | `SpvFilingNotices` | ⑦ |
| 10 | UI | named screens copied | Screen standards | ⑦ |
| 11 | Queries | grouped counts, Ransack allowlist | filings grid | ⑦ |
| 12 | AI | not needed: a wrong guess discloses tax data | — | — |
| 13 | Rollout | `enable_spv` + US SPV; phases ship alone | `SpvFilingAccess` | all |
| 14 | YAGNI/DRY | no tax-year table, no delegate model | — | all |

### Security

| # | Item | How this design meets it | Where | Test |
|---|---|---|---|---|
| 1 | Authorization | `policy_scope` then `authorize`; investor rule delegates to the commitment policy | ③ | X1, X5, X6 |
| 2 | Tenant isolation | `entity_id` read-only, set from the fund; chosen commitment must be in the same fund | ①③ | X5, X6 |
| 3 | Mass assignment | never status, year after upload, delivery fields, owner ids | controllers | X6 |
| 4 | No code from data | fixed kind, status and applies lists | models | N/A — no dynamic calls |
| 5 | Injection | Ransack allowlist; folio compared as text, escaped in patterns | ① | E3 |
| 6 | Jobs | ids only; release re-checks the user | ①② | E10 |
| 7 | Files | PDF by content, size limit, existing document viewer; no raw URLs on investor pages | ①③ | X2 |
| 8 | AI | N/A — none; no MCP tool for these tables | — | — |
| 9 | Webhooks, tokens | N/A — none | — | — |
| 10 | Rate and cost | one running upload per SPV and year | ① | E5 |
| 11 | Audit | `audited`, plus who released and withdrew | ② | H8 |
| 12 | Verification | Brakeman, bundler-audit, `features/security/spv_tax.feature` | — | X1, X3, X5–X7, X10 |
| 13 | Stored paths | N/A — none | — | — |
| 14 | File names | `import_file_path`; escaping symlinks removed | ① | X3 |
| 15 | URLs | rule `source_url` https only | ⑤ | E20 |
| 16 | Endpoint, not button | same policy on every action and the import type | ③ | X6, X7 |
| 17 | Impersonation | consent refused while support is signed in as the investor | ③ | X5 |
| 18 | Second person on money | N/A — no money moves; release approver is an open question | ② | — |
| 19 | Flags | released/delivered only from services | ②④ | X6 |
| 20 | Security events | release and withdrawal recorded as data shared / access removed | ② | H8 |
| 21 | PII | files may hold full tax IDs: never logged, never in emails, not indexed for search; file names not in error reports | ①④ | H3 |
| 22 | Emails with access | sign-in link, no attachment | ④ | H3 |
| 23 | Front end | file names escaped | ⑦ | X2 |
| 24 | Inbound / switch-on | N/A — no inbound channel | — | — |

### Worked examples

All rows are in [business-rules.md](business-rules.md): H1–H12, E1–E22, X1–X10.

### Testing

- Cucumber only, through the screens. `features/funds/spv_tax/tax_documents.feature`, `features/funds/spv_filings/tax_tasks.feature`, `features/security/spv_tax.feature`.
- Fictional PDFs in `test/fixtures/spv_tax/`. Every scenario and code branch carries its ID.

### Risks and open questions

- **Wrong investor** → no guessing, check before release, withdraw at once. What was already seen cannot be undone.
- **Bounced email** → CapHive has no link here from a bounce to the row; staff record a paper copy by hand.
- **Opens overstated** → support signed in as an investor counts as that investor.
- **The upload ZIP holds every K-1** → stays on the staff-only `ImportUpload`; LLD checks its policy and "delete data".
- **Rule changes yearly** → `checked_on` shown; support re-checks each December.

| # | Open question | Current thinking | Who decides |
|---|---|---|---|
| 1 | Approve the [existing-code table](#changes-to-existing-code-needs-approval)? | needed before build | User |
| 2 | No consent: show the K-1 online and also ask for paper? | yes (D4) | User, then lawyer |
| 3 | May an investor's advisor see K-1s? | yes, if they can see the commitment; not consent | User |
| 4 | Consent wording, one consent for all SPVs of a firm, and all dates above | seeded, "Pending legal review" | Lawyer / accountant |
| 5 | Second person to approve a release? | no; summary cards only | User |
| 6 | Does an extension move the K-1 date? | yes | Accountant |

### Post-deploy steps

| Step id | Environment | What to do | Why | Done when |
|---|---|---|---|---|
| `seed-tax-rules` | all | `bin/rails spv_filings:seed_tax_rules`, then with `EXECUTE=1` | default rules | Tax rules lists 5 rows, all pending review |
| `tax-legal-review` | production_us | accountant confirms each rule; record the review | unverified dates | no pending badge on defaults |
| `consent-wording` | production_us | counsel approves the consent text before the first investor sees it | legal text | approval filed |

**FAQ**

| Question | Answer |
|---|---|
| Which 5 rules? | Form 1065, K-1 delivery, 8804/8805, 1042/1042-S, Delaware LLC tax. |

## Approval (2026-12-29)

Approved by the user with the recommended answers to the open questions. Build after the current tests and review fixes are committed.
