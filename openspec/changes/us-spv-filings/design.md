# US SPV Filings — Design

> **Audience:** Engineering. **Companions:** [Proposal](proposal.md) · [Specs](specs/) · [Business rules](business-rules.md) · [LLD](lld.md)
> **Planning only — no code changes.**

**Changes to existing code need your approval — see [this table](#changes-to-existing-models-and-code-needs-approval).**

## Contents

- [1. The idea](#1-the-idea)
  - [What this adds](#what-this-adds) · [The idea in one picture](#the-idea-in-one-picture) · [Key concepts](#key-concepts) · [Walkthrough](#walkthrough-one-example-start-to-finish) · [Key ideas](#key-ideas)
- [2. The same picture with real names](#2-the-same-picture-with-real-names)
  - [Picture](#picture) · [What each box does](#what-each-box-does) · [One run](#one-run-end-to-end) · [Lifecycles](#lifecycles) · [What users see](#what-users-see) · [Design decisions](#design-decisions)
- [3. One card per box](#3-one-card-per-box)
  - [① First sale](#-first-sale) · [② Investor states](#-investor-states) · [③ State rules](#-state-rules) · [④ Sync](#-sync) · [⑤ Filing](#-filing) · [⑥ Verification](#-verification) · [⑦ Screens and reminders](#-screens-and-reminders)
- [4. Reference](#4-reference)
  - [Class diagram](#class-diagram) · [Data model](#data-model-and-schema-changes) · [Changes to existing code](#changes-to-existing-models-and-code-needs-approval) · [SEC facts](#sec-facts-checked) · [Contracts](#component-contracts) · [Notifications](#notifications) · [Cross-cutting](#cross-cutting-concerns) · [Worked examples](#worked-examples) · [Testing](#testing) · [Risks](#risks-and-open-questions) · [Post-deploy](#post-deploy-steps)

---

## 1. The idea

### What this adds

- A filing register for US SPVs: rows generated from the first sale date and investor states, using editable state rules.
- Follows the compliance duty scheduler (idempotent insert, derived due/overdue) and the ValidationRule default + firm override pattern.

### The idea in one picture

```mermaid
flowchart LR
    A["① First sale<br/>the day the clock starts"]
    B["② Investor states<br/>where each sale happened"]
    C["③ State rules<br/>what each state asks"]
    D["④ Work out filings<br/>what is owed and by when"]
    E["⑤ Filing<br/>one row, with proof"]
    F["⑥ SEC check<br/>does the record agree"]
    G["⑦ Screens and reminders<br/>what needs action"]
    A -- "start date" --> D
    B -- "states" --> D
    C -- "days, needed" --> D
    D -- "rows" --> E
    E -- "Form D" --> F
    F -- "result" --> E
    E -- "status" --> G
```

### Key concepts

```mermaid
flowchart TB
    subgraph RULES["The rules"]
        R["State rule"]
        H["Business day"]
    end
    subgraph REC["One SPV"]
        O["Offering"] --> S["Sale"] --> F["Filing"]
        F --> P["Proof"]
        F --> K["Check"]
    end
    RULES --> F
```

- Rules say what is owed; they are data.
- A filing is the unit of work.
- Proof and checks are two different kinds of confidence.

| Concept | What it is | Example | Stored in |
|---|---|---|---|
| US SPV | Fund with `vehicle_type="spv"`, `market="us"` | Northstar SPV I | `funds` (sibling change) |
| Offering | The securities sale of one SPV | 506(b), USD 2,000,000 | `spv_offerings`; exemptions in `spv_settings` (vehicle change) |
| Sale | One investor irrevocably committed, with their state **at that time** | Asha, Mar 1, CA | `spv_sales` |
| Proposed first sale | Date CapHive reads from the first signed document; **does not count until confirmed** | Mar 1, from Asha | `spv_offerings.proposed_first_sale_date` |
| First sale date | The **confirmed** date | Mar 1, 2027 | `funds.first_sale_date` |
| Provisional filing | A row dated from the proposal | "Form D, provisional, Mar 16" | `spv_filings.provisional` |
| Pending legal review | The rule behind a date or fee has not been checked by a lawyer | every seed rule | `us_state_filing_rules.legal_reviewed_on` blank |
| Filing | One obligation: kind + state + sequence | NY notice #1 | `spv_filings` |
| State rule | Need, days, renewal, fee, source | FL not required | `us_state_filing_rules` |
| Business day | Not weekend, not US federal holiday | Jan 18, 2027 is not one | computed |
| Assumed date | No rule held | "Assumed — check rule" | `spv_filings.due_assumed` |
| Proof | Uploaded filed copy or receipt | NY receipt | `documents` |
| Evidenced | Proof uploaded | NY | `spv_filings.status` |
| Verified | Found on SEC record, no material difference | Form D | `spv_filings.status` |
| Check | One comparison with the SEC | 2 matches, 1 differs | `spv_filing_checks` |
| Accession number | SEC's id of one submission | 0001999999-27-000001 | `spv_filings.accession_number` |
| CIK | SEC's id of an issuer | 0001999999 | `spv_offerings.cik` |

#### Evidenced and Verified

- **What:** two levels of confidence. **Why:** a receipt is a claim; a public record is a fact.

| Kind | Who sets it | Applies to |
|---|---|---|
| Evidenced | an editor, by uploading | every filing |
| Verified / Differs | only the system | Form D and D/A |

**Does NOT cover:** whether the SEC "accepted or suspended" a submission (needs the filer's token), any state system, or legal correctness.

**Rules:** an upload never sets Verified; a failed fetch never changes a status; a later check may turn Verified into Differs.

### Walkthrough: one example, start to finish

Northstar SPV I, shared setup in [business-rules](business-rules.md#shared-setup). ✓ done, ● waiting on this.

| # | When | What happens | Behind the scenes | Result&nbsp;&nbsp;&nbsp;&nbsp;&nbsp;&nbsp;&nbsp;&nbsp; |
|---|---|---|---|---|
| 1 | Mar 1 | Asha signs | First sale (①) proposes Mar 1; sync (④) adds provisional rows | **● Confirm&nbsp;first&nbsp;sale** |
| 2 | Mar 2 | Priya confirms (she is reminded daily until she does) | first sale (①), sync (④) | **● File&nbsp;Form&nbsp;D**<br>● File&nbsp;CA,&nbsp;NY,&nbsp;TX |
| 3 | Mar 10 | Priya uploads NY receipt | filing (⑤) | ✓ NY&nbsp;evidenced<br>**● File&nbsp;Form&nbsp;D**<br>● File&nbsp;CA,&nbsp;TX |
| 4 | Mar 12 | Counsel files Form D; Priya types a wrong accession (mistake) | check (⑥) finds nothing | **● Verify&nbsp;Form&nbsp;D**<br>✓ NY |
| 5 | Mar 12 | She corrects it | check (⑥) | ✓ Form&nbsp;D&nbsp;verified<br>● Amend&nbsp;by&nbsp;Mar&nbsp;12,&nbsp;2028 |
| 6 | Mar 17 | TX still open (stall) | reminder (⑦) | **● File&nbsp;TX** (overdue) |

**What to notice:** no date was typed; a wrong number never showed as Verified; the stall is visible and reminded once.

### Key ideas

| # | Idea | In one line | Card |
|---|---|---|---|
| 0 | Propose, then a person confirms | Deadlines show at once, marked provisional | [①](#-first-sale) |
| 1 | One sync, safe to repeat | Rows are derived from facts | [④](#-sync) |
| 2 | Rules are data | Correct without release | [③](#-state-rules) |
| 3 | Never hide a gap | Missing state or rule is shown | [②](#-investor-states) |
| 4 | Only the system verifies | Two words, never blurred | [⑥](#-verification) |

**FAQ**

| Question | Answer |
|---|---|
| Does it block anything? | No. It tracks and reminds. |
| Submission? | Out of scope. |

---

## 2. The same picture with real names

### Picture

```mermaid
flowchart LR
    classDef new fill:#d4edda,stroke:#2e7d32,color:#000
    classDef mod fill:#fff3cd,stroke:#b8860b,color:#000
    classDef reuse fill:#eceff1,stroke:#90a4ae,color:#000
    A["① SpvFirstSale<br/>funds.first_sale_date<br/><i>proposes; a person confirms</i>"]:::mod
    B["② SpvSales + spv_sales<br/><i>records sales with states</i>"]:::new
    C["③ UsStateFilingRule<br/><i>says what a state asks</i>"]:::new
    D["④ SpvFilingSync<br/><i>creates and dates rows</i>"]:::new
    E["⑤ SpvFiling + Document<br/><i>holds status and proof</i>"]:::new
    F["⑥ SpvFormDVerification<br/><i>compares with EDGAR</i>"]:::new
    G["⑦ SpvFilings screens,<br/>FundDeadlines, notifier<br/><i>shows and reminds</i>"]:::mod
    A -- "proposed or<br/>confirmed date" --> D
    B -- "Sale list" --> D
    C -- "rule_for(state)" --> D
    D -- "upsert" --> E
    E -- "accession, cik" --> F
    F -- "SpvFilingCheck" --> E
    E -- "status, due_on" --> G
    click A "#-first-sale"
    click B "#-investor-states"
    click C "#-state-rules"
    click D "#-sync"
    click E "#-filing"
    click F "#-verification"
    click G "#-screens-and-reminders"
```

Green new, amber modified, grey reused. Pack: `app/packs/funds/spv_filings`.

### What each box does

| # | Box | What it does | When | What it decides | Details |
|---|---|---|---|---|---|
| ① | `SpvFirstSale` | Proposes from e-signed document; editor confirms, corrects or rejects | sync, request | which date | [→](#-first-sale) |
| ② | `SpvSales`, `SpvSale` | One stored row per commitment: date, country, US state | sync | is it a sale | [→](#-investor-states) |
| ③ | `UsStateFilingRule` | Default + firm override | sync | needed, days | [→](#-state-rules) |
| ④ | `SpvFilingSync` | Upsert rows, recalculate open ones | nightly, button, after ⑤ | what is owed | [→](#-sync) |
| ⑤ | `SpvFiling` | Status, proof, history | request | evidenced | [→](#-filing) |
| ⑥ | `SpvFormDVerification` | Fetch and compare | job | verified/differs | [→](#-verification) |
| ⑦ | screens, `SpvFilingNotifier` | List, tab, calendar, reminders | request, daily | who is told | [→](#-screens-and-reminders) |

### One run, end to end

```mermaid
sequenceDiagram
    participant J as SpvFilingSyncJob
    participant S as SpvFilingSync
    participant DB as Database
    actor P as Priya
    participant V as SpvFormDVerifyJob
    participant SEC as sec.gov
    J->>S: call(fund)
    S->>DB: first sale, sales, rules
    S->>DB: upsert spv_filings
    P->>DB: upload proof (Evidenced)
    P->>V: enqueued on save
    V->>SEC: submissions JSON
    V->>SEC: primary_doc.xml
    V->>DB: add check, set status
    V->>S: call(fund) for next amendment
```

### Lifecycles

`spv_filings.status` is stored. Scheduled, Due (30 days) and Overdue are derived from `due_on` while open.

```mermaid
stateDiagram-v2
    [*] --> open: sync creates
    [*] --> not_required: rule says no
    open --> evidenced: proof uploaded
    open --> verified: found on SEC
    open --> not_required: no sales /<br/>offering closed
    evidenced --> verified: check matches
    evidenced --> differs: material diff
    open --> differs: found, differs
    differs --> verified: check matches
    verified --> differs: later check
    not_required --> open: sale returns
```

### What users see

| Where | Today | After | Who |
|---|---|---|---|
| Company menu | — | Filings | fund staff, firm with a US SPV |
| Fund page | — | Filings tab (US SPV only) | fund staff |
| Calendar, weekly digest | — | filing deadlines | fund staff |
| State rules | — | list and form | support, firm admin |

Main journey (mock S12 in `docs/gtm/us_spv_mocks/index.html`):

```
① [Due in 30 days][Overdue][Verified][Evidenced]
② SPV | Filing | Triggered by | Due | Filed by | Status | Actions
③                                             [Upload proof] [View]
```

| Step | The user… | They see |
|---|---|---|
| ① | reads cards | counts of the rows below |
| ② | filters by SPV, state, status | rows |
| ③ | uploads proof | row replaced, cards refreshed |

**Corrections to the GTM mocks** (mock files are not changed here):

- S12: no Delaware annual tax row; no "Review and file" button (submission is later).
- S14: Form D has **no list of investor states** and publishes no "accepted" flag — drop the States and Accepted rows; an investor count difference is information, not "amendment needed".

**Screen standards**

| Screen | Kind | Copies | Breadcrumbs | Tabs | Turbo | Stats cards | Filter + search | Actions | Help | Full width |
|---|---|---|---|---|---|---|---|---|---|---|
| Filings | index | `compliance_duties/_index` + `_grid_stats` | Filings | none | grid frame; upload = stream row + cards | 4, = grid | SPV, state, kind, status, overdue | Filter; row: Upload proof, View, Check again | title ⓘ, column help, empty state | mw-100 |
| SPV Filings tab | tab | `funds/_owner_fund_details` pill, lazy frame | fund | pill | frame; streams for row actions | none | search | Refresh filings, Filing details, Change first sale date, Mark offering closed | warnings as alert only when action needed | yes |
| Filing page | show | `capital_calls/show` + `_show` | Filings › SPV › filing | none | Check again = stream | none | none | Upload proof, Check again, Mark not required | tooltips on compared fields | mw-100 |
| Comparison (on filing page) | table | allocation review results table | — | — | with Check again | — | — | — | column source labels | yes |
| First sale alert (tab, list banner) | alert | `compliance_shared/_whats_next` placement, `alert-danger` | — | — | confirm = stream | — | — | Confirm, Use another date, Not a sale | names the source document | yes |
| State rules | index + form | `compliance_duties/_index`; form = FormCard | State rules | none | grid frame | none | state, firm/default | New override | field help, source link | yes |

- Badges `bg-X-subtle text-X` with `ti` icon: Verified success, Evidenced info, Differs/Overdue danger, Due info, Scheduled/Not required secondary. The mock's `warning` tint is not used.
- Dates use `l(...)`; emails render `Mon dd, yyyy`.
- Mark offering closed and Mark not required confirm with action-summary cards.

### Design decisions

**At a glance**

| # | Decision | Why |
|---|---|---|
| D1 | Own `spv_filings`, not `ComplianceDuty` | duties need Compliance bought and a pack |
| D2 | Sync derives rows; no model callbacks | no change to commitments or e-sign |
| D3 | Rules append-only with effective date | corrections stay traceable |
| D4 | First sale proposed from signed copy, confirmed by a person | legal fact; clock shown meanwhile |
| D5 | Amendment from filing anniversary | Rule 503(a)(3)(iii) |
| D6 | Public data only | no tokens stored |
| D7 | Holidays computed in code | no new gem |
| D8 | Seed all states from research, flagged pending legal review | user decision; lawyers review later |

#### D1. Own filing table
- **Problem:** GTM asks for "two new triggers" in the rule engine.
- **Decision:** `spv_filings`, generated by `SpvFilingSync`; reuse its idioms (unique key, `insert_all`, derived state, evidence upload).
- **Why:** `FundCompliancePack` needs `enable_compliance`; duty due dates are calendar days only (`ComplianceDutyScheduler`, E117); unique key has a numeric `subject_id`, no state; no evidenced/verified/accession.
- **Not chosen:** new triggers in the pack JSON — changes `ComplianceDefinitionValidator`, versioned packs and the duty grid.
- **Where:** `SpvFiling`.

#### D2. Sync, not callbacks
- **Problem:** how a new investor creates a state row.
- **Decision:** nightly `SpvFilingNightlyJob`, a Refresh button, and after first sale / proof / rule changes.
- **Why:** idempotent; no existing model touched. Due date counts from the sale date, so a one-day delay does not move the deadline.
- **Not chosen:** `after_commit` on `CapitalCommitment` and `Document`.
- **Where:** `SpvFilingSync`, `config/schedule.rb`.

#### D3. Rules
- **Problem:** fees and days change.
- **Decision:** `us_state_filing_rules`; `entity_id` nil = CapHive default; newest `effective_from` wins; firm row beats default; edits add rows.
- **Why:** ValidationRule + override pattern; history.
- **Not chosen:** YAML in code (release per change); two tables (same columns).
- **Where:** `UsStateFilingRule`.

#### D4. First sale: propose, then confirm (user decision)
- **Problem:** CapHive has no countersignature field, and the 15-day clock legally runs from the sale, not from confirmation.
- **Decision:** the proposal is the earliest created-at of a "Signed" copy whose source document has `esign_status="completed"` and owner is a commitment of the SPV (`signature_completed` uses `update_all`, so the copy's `created_at` is the time). It is stored as a proposal; `funds.first_sale_date` is written only when a person confirms or enters a date. Meanwhile rows are generated **provisional**, dated from the proposal, and chased daily.
- **Why:** a person decides a legal fact; no deadline is hidden while waiting.
- **Not chosen:** auto-set (no human check); no rows until confirmed (the clock would run unseen).
- **Where:** `SpvFirstSale`, `spv_offerings`, `spv_filings.provisional`.

#### D5. Amendment date
- **Problem:** GTM says "12 months on" from first sale.
- **Decision:** first anniversary of the latest filed D or D/A; no weekend roll (conservative; rule for anniversaries unconfirmed).
- **Why:** Rule text.
- **Not chosen:** anniversary of first sale.
- **Where:** `SpvFilingSync`.

#### D6. Public data only
- **Problem:** verify without credentials.
- **Decision:** `submissions/CIK##########.json` and `primary_doc.xml`.
- **Why:** no keys; works when counsel files.
- **Not chosen:** Submission Status API (filer token); full-text search (not a documented API).
- **Where:** `SecEdgarClient`.

#### D7. Holidays
- **Problem:** "next business day".
- **Decision:** `UsBusinessDay` computes the 11 federal holidays with observed days.
- **Why:** deterministic, testable. One-off government closures are not covered.
- **Not chosen:** `holidays` gem.
- **Where:** `UsBusinessDay`.

#### D8. Seed rules from research
- **Problem:** a rule is needed per state before counsel has reviewed any.
- **Decision:** [state-rules-seed.csv](state-rules-seed.csv) (50 states, DC, PR, VI, GU) with source and confidence per row; `legal_reviewed_on` blank shows "Pending legal review" wherever the rule is used.
- **Why:** user decision; better a labelled date than none.
- **Not chosen:** seeding only confirmed states (earlier draft).
- **Where:** `spv_filings:seed_rules`, `UsStateFilingRule`.

**FAQ**

| Question | Answer |
|---|---|
| Why not reuse Compliance screens? | Same look is copied; the data differs (D1). |

---

## 3. One card per box

### ① First sale

| Owns | Reads | Produces |
|---|---|---|
| `spv_offerings` proposal and confirmation columns; `funds.first_sale_date` | signed copies | proposed, then confirmed date |

```mermaid
stateDiagram-v2
    [*] --> none
    none --> proposed: signed copy found
    proposed --> confirmed: person confirms<br/>or corrects
    proposed --> none: "not a sale"<br/>with reason
    none --> confirmed: entered by hand
    confirmed --> confirmed: changed<br/>with reason
```

- **Confirm** is one click; a different date or a rejection needs a reason. Rejected documents are remembered and the next earliest is proposed.
- A confirmed date is never overwritten. If a signature earlier than it appears, a warning and one alert: "An earlier signature exists (date)".
- **Visibility while proposed:** red alert with a Confirm button on the SPV Filings tab; "Confirm first sale" badge on the fund page tab; banner on the Filings list naming each waiting SPV with days left; rows badged "Provisional"; calendar title ends "(unconfirmed)"; provisional rows count in Due/Overdue cards.
- **Chasing:** alert at once, then daily; company admins added when 3 days or fewer remain, or overdue.
- Proof upload and SEC check are refused until confirmed.

**Worked examples:** [H1–H2, H12, E1–E3, E25–E27, X1–X2, X13](business-rules.md#1-phase-1--first-sale-and-dates)

**FAQ**

| Question | Answer |
|---|---|
| Side letter signed first? | It is only a proposal; reject it with a reason. |
| Does late confirmation move the deadline? | No. It counts from the sale date. |

### ② Investor states

| Owns | Reads | Produces |
|---|---|---|
| `spv_sales` | commitments; `commitment.investor_kyc.country_code` / `us_state_code` (`us-spv-investor-onboarding`) | recorded sales + unplaced list |

- Sale date = signed-copy date, else `commitment_date`; never earlier than that date.
- Only once a date is proposed or confirmed.
- `country != US` → ignored. Blank country, or US with blank state → `unplaced` list → warning.
- **Snapshot:** once a sale has a country and state they are never rewritten (onboarding keeps only the current value and relies on filings to copy it). A blank one is filled when the KYC is completed.
- A removed (soft-deleted) commitment's sale is ignored by the sync.
- No KYC on the commitment → unplaced.
- **Contract with onboarding:** one method, `SpvSales#location(commitment)`, is the only reader of those columns.

**Worked examples:** [H4, E7–E8, E24](business-rules.md#2-phase-2--generation-and-state-rules)

**FAQ**

| Question | Answer |
|---|---|
| Residence or where the offer was made? | Investor residence/principal office; counsel to confirm. |
| Entity investors? | Their principal office state. |

### ③ State rules

| Owns | Reads | Produces |
|---|---|---|
| `us_state_filing_rules` | — | rule for (entity, state, date) |

- Fields: required (yes / no / unknown), days, renewal months, flat fee, fee / late / renewal notes, filing method, confidence (deadline, fee), source URL, researched date, legal review date.
- No rule, or required unknown → a filing is created, 15 days, "Assumed — check rule".
- Fees are shown, never computed.
- A change re-dates **open** rows; rows with proof are untouched.
- **Pending legal review** badge on the rule, on every filing it dates and on the filing page until a review is recorded (support for defaults, firm admin for overrides). A review adds a new row version.

**Seed:** [state-rules-seed.csv](state-rules-seed.csv), researched 2026-12-29.

| Confidence | Meaning |
|---|---|
| high | an official state page or rule text was read |
| medium | two secondary readings of the NASAA fee matrix agree |
| low | one secondary source, or sources disagree |

| Finding | Detail |
|---|---|
| Notice required | all listed except FL (no); IN and GU unknown |
| Deadline | 15 days after first sale in the state; no other period found. Most rows low confidence |
| Pre-sale filing | none found. NY dropped its pre-offer filing on 2 Dec 2020. Not proven for all states |
| NY reach | sales "within **or from** New York": a NY-based sponsor may owe it without a NY investor — lawyers to decide |
| Renewal | 12 months: MT, ND, WA (high); NV, SC (less sure). 48 months: NY. Fee seen but period unknown: AR, GA, MS, TN, VT (no renewal row; warning on the filing) |
| Filing method | NASAA EFD read only for MT, ND, NY, TX, WA; blank elsewhere. Secondary sources say most states use EFD |
| EFD system fee | about 160 USD once per initial Form D (secondary source) |
| Not reached | NASAA's own site refuses automated fetches; its matrix was seen only as search excerpts |

**Worked examples:** [H5, E13–E16, E28–E29, X3–X4](business-rules.md#2-phase-2--generation-and-state-rules)

**FAQ**

| Question | Answer |
|---|---|
| Can a user rely on a seeded fee? | Not until reviewed; the badge says so. |

### ④ Sync

| Owns | Reads | Produces |
|---|---|---|
| row creation and re-dating | ①②③, offering | upserts |

```mermaid
flowchart TD
    A{"US SPV and a date<br/>(proposed or confirmed)?"} -- "no" --> Z["do nothing"]
    A -- "yes" --> B["Form D: sale + 15, roll"]
    B --> C["each US state<br/>with a sale"]
    C --> D{"rule required?"}
    D -- "no" --> E["not_required row"]
    D -- "yes" --> F["notice: state first<br/>sale + days, roll"]
    F --> G{"filed and<br/>renews?"}
    G -- "yes" --> H["renewal row"]
    B --> I{"D filed and<br/>offering open?"}
    I -- "yes" --> J["amendment:<br/>filed + 1 year"]
```

- Unique key `(fund_id, kind, state, sequence)`; runs under `fund.with_lock`.
- Open state rows with no sale left → `not_required` ("no sales"); they reopen if a sale returns. A manual not-required is never reopened.

**Worked examples:** [H3, E4–E6, E9–E12](business-rules.md#2-phase-2--generation-and-state-rules)

**FAQ**

| Question | Answer |
|---|---|
| Fund stops being a US SPV? | Rows stay; no new ones. |

### ⑤ Filing

| Owns | Reads | Produces |
|---|---|---|
| status, filed_on, filed_by, accession, proof | upload form | Evidenced |

- `SpvFilingEvidence.call`: validates, creates the `Document` in the filing's folder and updates the row in one transaction, then enqueues ⑥.
- Filed by: GP, Counsel, Partner.
- "Mark not required" needs a reason.

**Worked examples:** [H6–H8, X5–X6](business-rules.md#3-phase-3--proof-list-reminders)

**FAQ**

| Question | Answer |
|---|---|
| Wrong proof? | Upload again; earlier documents are kept, history is audited. |

### ⑥ Verification

| Owns | Reads | Produces |
|---|---|---|
| `spv_filing_checks` | EDGAR, fund, offering, commitments | status |

```mermaid
flowchart TD
    A{"CIK set?"} -- "no" --> Z["ask for CIK"]
    A -- "yes" --> B["fetch submissions"]
    B -- "fails" --> Y["no change"]
    B --> C{"accession or a<br/>new D / D/A?"}
    C -- "no" --> N["not found"]
    C -- "yes" --> D["fetch primary_doc.xml"]
    D --> E{"material diff?"}
    E -- "yes" --> F["differs"]
    E -- "no" --> G["verified"]
```

| Field | XML element | Ours | Weight |
|---|---|---|---|
| Issuer CIK and name | `primaryIssuer/cik`, `entityName` | offering CIK, fund name (normalised) | material |
| Federal exemption | `federalExemptionsExclusions/item` `06b`/`06c` | `spv_settings.exemption` | material |
| Company Act | `3C.1`/`3C.7` | `spv_settings.ic_exemption` | material |
| First sale | `dateOfFirstSale/value` or `yetToOccur` | fund | material |
| Offering amount | `totalOfferingAmount` (may be `Indefinite`) | offering | material over 10% |
| Non-accredited | `numberNonAccreditedInvestors` | from onboarding if held, else not compared | material over 35 |
| Amount sold | `totalAmountSold` | `fund.committed_amount` | information |
| Investors | `totalNumberAlreadyInvested` | distinct investors with a sale | information |
| Filed on time | `filingDate` | `due_on` | information |

- Candidate without accession: form `D` (or `D/A`) filed on/after first sale (or after the previous filing), newest.
- Which `D` belongs to which row: the accession, once stored, is fixed until a person changes it.

**Worked examples:** [H10–H11, E18–E23, X8–X12](business-rules.md#4-phase-4--verification-sec-stubbed)

**FAQ**

| Question | Answer |
|---|---|
| SPV name differs only by punctuation? | Normalised (case, punctuation, "LLC"/"L.L.C."). |
| Multiple issuers on one Form D? | Only `primaryIssuer` and `issuerList` CIKs are matched; a CIK in neither is Differs. |

### ⑦ Screens and reminders

| Owns | Reads | Produces |
|---|---|---|
| controllers, notifier, `filings` source in `FundDeadlines` | filings via policy scope | pages, alerts |

| Verb and path | Action | Does | Responds |
|---|---|---|---|
| GET `/spv_filings` | index | list + cards | html, turbo_stream |
| GET `/spv_filings/:id` | show | detail + checks | html |
| GET `/spv_filings/:id/evidence` · POST | new_evidence, evidence | proof | modal, turbo_stream |
| POST `/spv_filings/:id/verify` | verify | enqueue check | turbo_stream |
| PATCH `/spv_filings/:id/not_required` | not_required | with reason | turbo_stream |
| GET `/funds/:fund_id/spv_offering` · PATCH | show, update | tab, details | frame |
| PATCH `/funds/:fund_id/spv_offering/first_sale` (confirm, change, reject), `/close` · POST `/refresh` | first_sale, close, refresh | | stream |
| `/us_state_filing_rules` | index, new, create | rules (no destroy) | html |

| Role | View | Upload, check, change date | Firm rules | Default rules |
|---|---|---|---|---|
| Fund staff with fund view | yes | no | view | view |
| Fund staff with fund update | yes | yes | view | view |
| Company admin | yes | yes if fund update | edit | view |
| CapHive support | per existing support access | per same | edit | edit |
| Investor, investor advisor, other firm | no | no | no | no |

- `SpvFilingPolicy`: same firm, not acting as investor, then `FundPolicy#show?` / `#update?` on `record.fund`. `FundPolicy#show?` alone is not enough: it admits permissioned investors.
- Components: `SpvFilingNightlyJob` (`:low`, per fund, idempotent), `SpvFormDVerifyJob` (`:low`, 3 retries), `SpvFormDSweepJob` (weekly unfiled, monthly filed; serial).

**Worked examples:** [H9, E17, X7](business-rules.md#3-phase-3--proof-list-reminders)

**FAQ**

| Question | Answer |
|---|---|
| Calendar users without fund access? | `FundDeadlines` goes through policy scopes. |

---

## 4. Reference

### Class diagram

```mermaid
classDiagram
    namespace Models {
        class SpvOffering
        class SpvSale
        class SpvFiling {
            +state_on(date)
            +verifiable?()
        }
        class SpvFilingCheck
        class UsStateFilingRule {
            +for(entity, state, on)$
        }
    }
    namespace Services {
        class SpvFirstSale {
            +detect(fund)
            +change(fund, date, reason, user)
        }
        class SpvSales {
            +call(fund)
        }
        class SpvFilingSync {
            +call(fund)
        }
        class SpvFilingEvidence
        class SpvFormDVerification {
            +call(filing)
        }
        class SecEdgarClient {
            +submissions(cik)
            +primary_doc(cik, accession)
        }
        class FormDDocument {
            +parse(xml)$
        }
        class UsBusinessDay {
            +roll(date)$
        }
    }
    namespace Web {
        class SpvFilingsController
        class SpvOfferingsController
        class UsStateFilingRulesController
        class SpvFilingPolicy
        class SpvOfferingPolicy
        class UsStateFilingRulePolicy
        class SpvFilingNotifier
    }
    SpvFiling --> SpvFilingCheck
    SpvFilingSync --> SpvSales
    SpvFilingSync --> UsStateFilingRule
    SpvFilingSync --> UsBusinessDay
    SpvFormDVerification --> SecEdgarClient
    SpvFormDVerification --> FormDDocument
    SpvFilingsController --> SpvFiling
```

### Data model and schema changes

```mermaid
erDiagram
    funds ||--o| spv_offerings : has
    funds ||--o{ spv_sales : sold
    funds ||--o{ spv_filings : owes
    spv_filings ||--o{ spv_filing_checks : "checked by"
    us_state_filing_rules ||--o{ spv_filings : "dated by"
    funds {
        date first_sale_date "NEW"
    }
    spv_offerings {
        bigint id PK
        bigint entity_id FK
        bigint fund_id FK
        string cik
        bigint offering_amount_cents
        date proposed_first_sale_date
        bigint proposed_document_id
        json rejected_document_ids
        bigint first_sale_confirmed_by_id
        datetime first_sale_confirmed_at
        date first_sale_alerted_on
        date closed_on
        string first_sale_source
        string first_sale_reason
        bigint first_sale_document_id
    }
    spv_sales {
        bigint id PK
        bigint entity_id FK
        bigint fund_id FK
        bigint capital_commitment_id FK
        date sold_on
        string country_code
        string us_state_code
    }
    spv_filings {
        bigint id PK
        bigint entity_id FK
        bigint fund_id FK
        string kind
        string state
        int sequence
        date triggered_on
        date due_on
        boolean due_assumed
        boolean provisional
        bigint rule_id FK
        string status
        date filed_on
        string filed_by
        string accession_number
        bigint evidenced_by_id FK
        datetime checked_at
        string not_required_reason
        boolean not_required_manual
        date reminded_on
        date overdue_notified_on
        bigint document_folder_id
        datetime deleted_at
    }
    spv_filing_checks {
        bigint id PK
        bigint entity_id FK
        bigint spv_filing_id FK
        string outcome
        string accession_number
        json results
        datetime created_at
    }
    us_state_filing_rules {
        bigint id PK
        bigint entity_id FK
        string state
        boolean required
        int days_after_sale
        int renewal_months
        bigint fee_cents
        string fee_note
        string source_url
        string late_fee_note
        string renewal_fee_note
        string filing_method
        string deadline_confidence
        string fee_confidence
        date checked_on
        date legal_reviewed_on
        date effective_from
        bigint created_by_id
    }
```

**Indexes:** `spv_sales(capital_commitment_id)` unique, `(fund_id,us_state_code)`; `spv_offerings(fund_id)` unique; `spv_filings(fund_id,kind,state,sequence)` unique, `(entity_id,status,due_on)`; `spv_filing_checks(spv_filing_id,created_at)`; `us_state_filing_rules(state,entity_id,effective_from)`.

**Schema changes**

**`funds`** (existing): the clock start is a fact about the vehicle (fixed cross-design decision).

| Column | Change | Why |
|---|---|---|
| `first_sale_date` | Added, date, null | Starts every deadline; null = not sold |

**`spv_offerings`** (new): offering facts Form D is compared with, without widening `funds`.

| Column / index | What changed | Why |
|---|---|---|
| `entity_id`, `fund_id` (unique) | Added | tenant scope; one offering per SPV |
| `cik` | Added | find the SPV on EDGAR |
| `offering_amount_cents` | Added | 10% comparison |
| `closed_on` | Added | stops amendments and renewals |
| `first_sale_source`, `_reason`, `_document_id` | Added | show where the date came from and why changed |
| `proposed_first_sale_date`, `proposed_document_id` | Added | proposal kept apart from the confirmed date |
| `rejected_document_ids` | Added | do not re-propose |
| `first_sale_confirmed_by_id`, `_at` | Added | who decided |
| `first_sale_alerted_on` | Added | chase once a day |

**`spv_sales`** (new): the state where each sale happened must survive later KYC edits.

| Column / index | What changed | Why it's needed |
|---|---|---|
| `entity_id`, `fund_id` | Added | tenancy; grouping per SPV |
| `capital_commitment_id` (unique) | Added | one sale per commitment |
| `sold_on` | Added | first sale in a state |
| `country_code`, `us_state_code` | Added, null until known | snapshot |
| `(fund_id,us_state_code)` | Added | counts per state |

**`spv_filings`** (new): one row per obligation.

| Column / index | What changed | Why |
|---|---|---|
| `entity_id`, `fund_id` | Added | tenancy, listing |
| `kind`, `state`, `sequence` + unique index | Added | identity; `state=""` for SEC, so re-runs collide |
| `triggered_on`, `due_on`, `due_assumed` | Added | why this date, and whether guessed |
| `rule_id` | Added | which rule dated it |
| `provisional` | Added | dated from an unconfirmed proposal |
| `status` | Added | lifecycle |
| `filed_on`, `filed_by`, `accession_number`, `evidenced_by_id` | Added | proof facts |
| `checked_at` | Added | "last checked" and sweep selection |
| `not_required_reason`, `_manual` | Added | explain; do not reopen manual ones |
| `reminded_on`, `overdue_notified_on` | Added | send once |
| `document_folder_id` | Added | `WithFolder` |
| `deleted_at` | Added | `Trackable` |
| `(entity_id,status,due_on)` | Added | list and cards |

**`spv_filing_checks`** (new): append-only evidence of each comparison. Columns: `entity_id` (scope), `spv_filing_id` (parent), `outcome`, `accession_number` (what was compared), `results` (field, SEC, ours, weight), `created_at` (when); index on `(spv_filing_id,created_at)` for history.

**`us_state_filing_rules`** (new): law as data. `entity_id` (null default), `state`, `required`, `days_after_sale`, `renewal_months`, `required` nullable (unknown), `fee_cents`, `fee_note`, `late_fee_note`, `renewal_fee_note` (fees are not computed), `filing_method` (how to file), `deadline_confidence`, `fee_confidence`, `source_url`, `checked_on`, `legal_reviewed_on` (trust), `effective_from` (versioning), `created_by_id`; lookup index.

### Changes to existing models and code (needs approval)

| # | Existing item | Change | Behaviour change for today's users |
|---|---|---|---|
| 1 | `Fund` / `funds` table | **add `first_sale_date`** column; `has_one :spv_offering`, `has_many :spv_filings`, `has_many :spv_sales` | none; not in `FundsController` permitted params |
| 2 | `db/schema.rb`, `db/schema_test.rb` | new column and 5 tables | none |
| 3 | `FundDeadlines` (service) | new `filings` source, kind, icon | filing dates appear in calendar, feed, breadcrumb badge, weekly digest, AI deadline tools |
| 4 | `config/locales` events keys | title for the new kind | none |
| 5 | Fund page view `funds/_owner_fund_details` | Filings pill for US SPVs | none for other funds |
| 6 | `layouts/modernize/_company_menus` | Filings entry | only firms with a US SPV |
| 7 | `config/routes.rb`, `config/schedule.rb` | draw routes, 3 cron jobs | none |

`Document`, `CapitalCommitment`, `Investor`, compliance models, `ApplicationMailer`: **read or reused only, not changed.** A polymorphic `Document` owner of type `SpvFiling` needs no `Document` change.

### SEC facts checked

Checked 2026-12-29.

| Fact | Status |
|---|---|
| `https://data.sec.gov/submissions/CIK##########.json`, 10-digit CIK, no key, no CORS | Confirmed, [SEC API page](https://www.sec.gov/search-filings/edgar-application-programming-interfaces) and one live call |
| `filings.recent` parallel arrays: `accessionNumber`, `filingDate`, `form`, `primaryDocument` (`xslFormDX01/primary_doc.xml`) | Confirmed by a live call |
| Raw XML at `www.sec.gov/Archives/edgar/data/{cik}/{accession without dashes}/primary_doc.xml` | Seen live once; path not a documented API |
| Element names and codes (`06b`, `06c`, `3C.1`, `3C.7`) | Confirmed, Form D XML Technical Specification v13, March 2025 ([zip](https://www.sec.gov/files/edgar/filer-information/specifications/formdxmltechspec-81_d.zip)); live `schemaVersion` X0708 |
| 10 requests per second | Confirmed, [developer resources](https://www.sec.gov/about/developer-resources) |
| User-Agent naming the client and a contact e-mail | **Unconfirmed** from an SEC page fetched; search summary only. Send it anyway |
| 15 days, weekend/holiday roll, first sale = irrevocably committed | Confirmed, [SEC Form D guide](https://www.sec.gov/files/formdguide.htm) |
| Yearly amendment; changes needing none | [Cornell LII 230.503](https://www.law.cornell.edu/cfr/text/17/230.503) (summary; eCFR blocked the fetch) |
| State deadlines, fees, Florida | **Unconfirmed**, secondary sources that disagree |
| Public record implies "accepted"; suspended filings not shown | **Unconfirmed** |

### Component contracts

| From → To | Contract | Rule |
|---|---|---|
| ① → ④ | `fund.first_sale_date` | nil = no rows |
| ② → ④ | `Sale` list + unplaced list | read only |
| ③ → ④ | `UsStateFilingRule.for` → rule or nil | rules preloaded once |
| ④ → ⑤ | insert/update by unique key | never touches rows with proof |
| ⑤ → ⑥ | filing id | job reloads through entity |
| ⑥ → ⑤ | check row + status | fetch failure writes nothing |
| ⑤ → ⑦ | policy-scoped relation | investors never |

### Notifications

| Notification | Trigger | Recipients | Channel | Customisable | Default | Sent once? |
|---|---|---|---|---|---|---|
| Confirm first sale | proposal made, then daily until confirmed or rejected | Compliance-tagged and fund editors; admins too at ≤ 3 days left | in-app + email | no | on | once per day (`first_sale_alerted_on`) |
| Earlier signature | a signature predates the confirmed date | same | in-app + email | no | on | once per document |
| New filings | sync created open confirmed rows | users tagged `Compliance` with fund access; else company admins | in-app + email | no | on | one per sync run per fund |
| Due in 7 days | daily | same | in-app + email | no | on | `reminded_on` |
| Overdue | daily | same | in-app + email | no | on | `overdue_notified_on`, cleared on re-date |
| Differs | status turns to differs | same | in-app + email | no | on | only on transition |
| Investors, advisors | — | **none**: filings are the issuer's duty | — | — | — | — |

Calendar and weekly digest show deadlines (no new message). `SpvFilingMailer` is new, in this pack.

### Cross-cutting concerns

#### Transactions and queries
- Sync: one fund per transaction, `with_lock`; loads commitments (needed columns), investors, signed copies and rules once.
- Evidence: document + row in one transaction; job after commit. No HTTP inside a transaction.

#### Exception handling and monitoring

| Failure | Handling | Who knows |
|---|---|---|
| SEC 4xx/5xx/timeout | no status change, retry 3 times | user on manual check; log |
| SEC 403/429 | stop the sweep, resume next run | error tracker |
| XML unreadable | no change | error tracker |
| Sync error for one fund | rescue, continue others | error tracker |

#### Architecture and design patterns

| # | Pattern | Application | Reused | Where |
|---|---|---|---|---|
| 1 | Pack boundaries | new pack, declared dependencies | `funds/compliance` layout | all |
| 2 | Thin controllers | `.call` services | `ComplianceDutyComplete` | ⑤ |
| 3 | Single responsibility | one class per box; HTTP only in client | — | ⑥ |
| 4 | Reuse first | `WithFolder`, `Trackable`, `RansackTable`, `FundDeadlines` | yes | ⑤⑦ |
| 5 | Config as data | default + firm override | ValidationRule pattern | ③ |
| 6 | State machine | transitions only in services | diagram above | ⑤ |
| 7 | Append-only | checks, rule versions | compliance results | ③⑥ |
| 8 | Background work | idempotent jobs, cron | `ComplianceScheduleJob` | ④⑥ |
| 9 | Notifications | one notifier picks recipients | `ComplianceNotifier` | ⑦ |
| 10 | UI | copy named screens | see Screen standards | ⑦ |
| 11 | Queries | grouped counts, Ransack allowlist, cents | duties grid | ⑦ |
| 12 | AI | not needed — deterministic | — | — |
| 13 | Rollout | only US SPVs; phases shippable | — | all |
| 14 | YAGNI/DRY | no provider abstraction for one source | — | ⑥ |

#### Performance

| Page / job | Rows | Query budget | Preloads / grouped | Per-row avoided |
|---|---|---|---|---|
| `/spv_filings` | 10–500 | ≤ 15 | `includes(:fund)`; investor counts grouped by fund+state; cards by SQL counts | policy per row → fund ids and updatable ids memo |
| SPV tab | ≤ 80 | ≤ 15 | same | same |
| Filing page | 1 + last 20 checks | ≤ 12 | — | — |
| Rules list | ≤ 200 | ≤ 8 | `includes(:entity)` | — |
| Calendar | 200 | +2 | `includes(:fund)` | — |
| Nightly sync | per SPV | ≤ 20 per fund | one load each | rules in memory |
| Verify job | 1 filing | ≤ 12 + 2 HTTP | — | — |
| Daily reminders | due rows | ≤ 6 per firm | grouped recipients | — |

#### Security

| # | Item | How met | Where | Test |
|---|---|---|---|---|
| 1 | Authorization | `authorize` everywhere; load via `policy_scope` | 3 policies | X4, X7, X12 |
| 2 | Tenant isolation | `entity_id` readonly, set from fund; fund id from route re-authorised | models, controllers | X7, X12, E13 |
| 3 | Mass assignment | never `status`, `entity_id`, `fund_id`, `first_sale_date` in generic params | permitted params | X7 |
| 4 | No code from data | fixed kind/status lists; no `send` | models | N/A tests — no dynamic dispatch |
| 5 | Injection | Ransack allowlist; CIK `\A\d{1,10}\z`, accession `\A\d{10}-\d{2}-\d{6}\z` | models, client | X6 |
| 6 | Background jobs | ids only, reload via entity, idempotent | jobs | E4, E17 |
| 7 | Files | PDF/image, size limit, existing authorised download | ⑤ | X5 |
| 8 | AI | N/A — none; new tables get no MCP tool | — | — |
| 9 | Webhooks, tokens | N/A — no tokens stored | — | — |
| 10 | Rate and cost | "Check again" limited to 1 per filing per minute; serial sweep, ≤ 5 req/s | ⑥ | X10 |
| 11 | Audit | `Trackable`; rule rows append-only | models | H2 |
| 12 | Verification | Brakeman, bundler-audit, `features/security/spv_filings.feature` | CI | X4, X7, X12 |
| 13 | Stored paths | N/A — none | — | — |
| 14 | File names | N/A — no import/zip | — | — |
| 15 | Hosts and URLs | fixed hosts `data.sec.gov`, `www.sec.gov`, redirects not followed; `source_url` shown only if https | client, view | X3 |
| 16 | Endpoint enforcement | hidden buttons refused by same policy | policies | X7 |
| 17 | Impersonation | no credentials involved; support user recorded by audit | — | N/A |
| 18 | Second person on money | N/A — no money moves; fee is display only | — | — |
| 19 | Verification flags | verified/differs never from params | ⑥ | H6, X9 |
| 20 | Security events | N/A — no role, credential or export change | — | — |
| 21 | PII and secrets | SEC contact e-mail in credentials; no investor data sent to SEC (only CIK/accession); checks store no investor names | client | H10 |
| 22 | Emails with access | ordinary signed-in links, no attachments | mailer | E17 |
| 23 | Front end | ERB escaping; SEC text is untrusted, no `raw` | views | X8 |
| 24 | Inbound / switch-on | N/A — outbound only; XML parsed with no network, no entity expansion | `FormDDocument` | X10 |

### Worked examples

All rows are in [business-rules.md](business-rules.md): H1–H12, E1–E29, X1–X13.

### Testing

- Cucumber only, Playwright; SEC stubbed with WebMock using trimmed fixtures in `test/fixtures/edgar/`.
- Each scenario and code branch carries its ID.

### Risks and open questions

- Wrong state rule → source and confidence shown, "Pending legal review" and "Assumed" badges; lawyers review.
- SEC changes XML path or schema → failures never change status; alerts to error tracker.
- Proposal from the wrong document → source named, rejectable.
- Nobody confirms → daily chase, admins added, provisional rows visible everywhere.
- Seed values wrong → confidence and "Pending legal review" on screen; lawyers review.
- Sibling changes late → phases 1–2 need `vehicle_type`/`market`; ② needs investor state.

| # | Open question | Current thinking | Status |
|---|---|---|---|
| 1 | Approve the changes table? | required before apply | **Needs user** |
| 2 | Auto-set or confirm first sale? | propose and confirm | Decided by user |
| 3 | Exemptions: `us-spv-vehicle-and-conversion` holds them in `spv_settings`; onboarding also proposes `funds.us_exemption` (M5) | read `spv_settings`; onboarding should drop M5 | **Needs coordination** |
| 4 | Investor state lives on `investor_kycs` (`country_code`, `us_state_code`) | read through the commitment's KYC, snapshot in `spv_sales` | Aligned |
| 5 | State rules | researched seed, lawyers review later | Decided by user |
| 7 | Does NY apply when the sponsor sells from New York? | only investor states generate rows | For lawyers |
| 6 | Contact address for the SEC User-Agent | a CapHive role mailbox | Before deploy |

### Post-deploy steps

| Step id | Environment | What to do | Why | Done when |
|---|---|---|---|---|
| `sec-contact` | production_us | add `sec_edgar.user_agent` to `config/credentials/production.us.yml.enc`; restart | SEC fair access | "Check again" works on one filing |
| `sec-contact-staging` | staging_in | same in staging credentials | test | same |
| `seed-rules` | all | `bin/rails spv_filings:seed_rules` (dry run), then `EXECUTE=1` | default rules | State rules lists 54 rows |
| `legal-review` | production_us | lawyers review each default; record the review on screen | unverified seeds | no "Pending legal review" on defaults |

**FAQ**

| Question | Answer |
|---|---|
| Does IN need the SEC contact? | No US SPVs there; checks say "not set up". |
