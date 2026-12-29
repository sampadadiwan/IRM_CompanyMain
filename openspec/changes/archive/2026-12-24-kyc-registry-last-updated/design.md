# KYC registry "last updated" dates — Design

> **Audience:** Engineering team.
> **Companion documents:** [Proposal](proposal.md) · [Spec](specs/kyc/registry-last-updated/spec.md) · [LLD](lld.md) · [QA checklist](qa-checklist.md) · [Tasks](tasks.md)

> **Planning phase — no code changes.** This document explains HOW the proposal will be built.
> Do not edit application code while writing it; implementation happens later, in the tasks phase.

> **Design, not code.** Real class, method, table and path names appear in diagrams and tables only.

---

## Contents

- [1. The idea](#1-the-idea)
  - [What this adds](#what-this-adds) · [The idea in one picture](#the-idea-in-one-picture) · [Key concepts](#key-concepts) · [Walkthrough](#walkthrough-one-example-start-to-finish) · [Key ideas](#key-ideas)
- [2. The same picture with real names](#2-the-same-picture-with-real-names)
  - [Picture](#picture) · [What each box does](#what-each-box-does) · [One run, end to end](#one-run-end-to-end) · [Lifecycles](#lifecycles) · [What users see](#what-users-see) · [Design decisions](#design-decisions)
- [3. One card per box](#3-one-card-per-box)
  - [① Registry answer and ② Call log](#-registry-answer-and--call-log) · [③ Date reader](#-date-reader) · [④ Saved dates](#-saved-dates) · [⑤ KYC Data page](#-kyc-data-page) · [⑥ Excel download](#-excel-download) · [⑦ Backfill script](#-backfill-script)
- [4. Reference](#4-reference)
  - [Class diagram](#class-diagram) · [Data model and schema changes](#data-model-and-schema-changes) · [Component contracts](#component-contracts) · [Notifications](#notifications) · [Cross-cutting concerns](#cross-cutting-concerns) · [Worked examples](#worked-examples) · [Testing](#testing) · [Risks and open questions](#risks-and-open-questions) · [Post-deploy steps](#post-deploy-steps)

---

## 1. The idea

### What this adds

- Two date columns on each CKYC / KRA lookup row (`kyc_data`), filled from the registry answer CapHive already logs, at the moment a successful fetch saves its record.
- The KYC Data page reads them; the KYC list Excel reads them with one grouped query per sheet, following the existing **Last AML Report Generated** column (`InvestorKyc.last_aml_report_generated_at`).
- Older rows are filled once by a hand-run script, as `kyc-registry-status-filters` did (`docs/operations/kyc_registry_status_backfill.md`).

### The idea in one picture

```mermaid
flowchart LR
    A["① Registry answer<br/>CKYC search, KRA inquiry"]
    B["② Call log<br/>every answer, kept as sent"]
    C["③ Date reader<br/>this fetch's two dates"]
    D["④ Saved dates<br/>last updated, created"]
    E["⑤ KYC Data page<br/>two rows"]
    F["⑥ Excel download<br/>CKYC / KRA Last Updated"]
    G["⑦ Backfill script<br/>older lookups, once"]
    A -- "logged" --> B
    B -- "same fetch's<br/>entry" --> C
    C -- "on a successful<br/>save" --> D
    G -- "asks" --> C
    D -- "one row" --> E
    D -- "one query<br/>a sheet" --> F
```

### Key concepts

**How the concepts fit together**

```mermaid
flowchart TB
    subgraph REG["At the registry"]
        RU["Last updated date"]
        RC["Created date"]
        SD["KRA status date<br/>(not used)"]
    end
    subgraph ONE["One lookup row"]
        CL["Call log"] --> FA["Fetched answer"]
        CL --> SV["Saved dates"]
    end
    RU --> CL
    RC --> CL
    SV --> OUT["Page and Excel"]
```

- The registry knows when a record was made and last changed; it says so in the answer to a lookup.
- A lookup row keeps every answer in its call log and the record it fetched as its answer; the saved dates come from the same fetch as that record.
- The page and the Excel only ever read the saved dates.

**Glossary**

| Concept | What it is, in one line | Example | Stored in |
|---|---|---|---|
| Registry | CKYC (CERSAI) or KRA (CVL and the KRAs it reaches) | KRA held by NDML | — |
| Lookup row | One KYC's lookup at one registry, for one PAN | KRA row for ABCDE1234F | `kyc_data` (`source`) |
| Fetch | One run of a lookup: calls, answers, outcome | KRA run on 24 Dec 2026 11:11 | — |
| Fetched answer | The record a successful fetch brought in, or a failure | Validated (held by NDML) | `kyc_data.response` |
| Call log | Every registry answer of every fetch, keyed by time | `"2026-12-24 11:11:58 +0530" => {...}` | `kyc_data.response_data` |
| KRA inquiry | KRA's first answer: who holds the PAN, with record dates | `APP_MODDT 01-11-2025 08:10:00` | call log entry with `resdtls.APP_PAN_INQ` |
| KRA fetch | KRA's second answer: the record itself (`KYC_DATA`) | address, status | call log; mapped into the answer |
| CKYC search | CKYC's first answer: matching records with dates | `UPDATED_DATE 07-06-2022` | call log entry with `search_response` / `search_results` |
| CKYC download | CKYC's last answer: the record; its own date is masked | `KYC_DATE ********` | the answer |
| Last updated date | When the record last changed at the registry | 01 Nov 2025 | `kyc_data.registry_updated_on` (new) |
| Created date | When the record was first made at the registry | 14 Feb 2008 | `kyc_data.registry_created_on` (new) |
| KRA status date | When KRA last changed the record's *status* | 16 Oct 2026 | not stored separately; in the answer |
| Placeholder date | KRA's way of saying "no date" | `01/01/1900`, `00-00-0000` | — |
| Current lookup | The KYC's newest row per registry for its current PAN | as `InvestorKyc#kra_data` | — |

#### Where each registry puts its dates

- **What:** each registry sends the two dates in a different answer, in a different format.
- **Why it matters:** the date reader must look in the right logged answer, or it reads the wrong date or none.

| Registry | Answer that has them | Last updated | Created | Format | Seen on |
|---|---|---|---|---|---|
| KRA | inquiry (`APP_PAN_INQ`) | `APP_MODDT` | `APP_ENTRYDT` | `DD-MM-YYYY HH:MM:SS`, blank if never changed | a production KYC, staging 17 Dec |
| KRA | fetch (`KYC_DATA`) | not sent | not sent | — | same |
| CKYC 1.0 | search (one or several records) | `UPDATED_DATE` | `KYC_DATE` | `DD-MM-YYYY` | a production KYC, CERSAI v1.3 §1.4.3 |
| CKYC 1.0 | download | not sent | `KYC_DATE`, masked `********` | — | a production KYC |

**What it does NOT cover:** KRA's status date (`APP_STATUSDT`, in both KRA answers), KRA's fetch dates (`APP_DATE`, `APP_IPV_DATE`, ...), CKYC's declaration date (`DEC_DATE`), CKYC 2.0's `lastUpdatedOn`.

```mermaid
sequenceDiagram
    participant App as CapHive
    participant KRA as CVL KRA
    App->>KRA: GetPanStatus (inquiry)
    KRA-->>App: APP_STATUS 107, APP_MODDT 01-11-2025, APP_ENTRYDT 14-02-2008
    App->>KRA: SolicitPANDetailsFetchALLKRA (fetch)
    KRA-->>App: KYC_DATA (no MODDT, no ENTRYDT)
    App->>App: log both, save Validated record + its two dates
```

**Rules**
- The status date is not a data change: on a production KYC the data last changed 01-11-2025 and the status 16-10-2026.
- A blank or placeholder date is no date; the other date is never put in its place.
- KRA writes both `-` and `/` (`01-11-2025 08:10:00`, `16/10/2026 12:40:00`); the reader takes either.

### Walkthrough: one example, start to finish

Meera fetches KRA, then CKYC, for Investor 1 (PAN ABCDE1234F, born 16/08/1985); Ravi downloads the Excel. Dates are those of the real prod record (seen on a production KYC); the person is made up.

Legend: **✓** set · **○** empty · **↺** cleared.

| # | When | What happens | Behind the scenes | Result |
|---|---|---|---|---|
| 1 | 24 Dec 11:11 | Meera opens the KRA step | the registry answer (①) is logged in the call log (②): inquiry, then fetch | KRA last updated ○<br>KRA created ○ |
| 2 | same second | KRA record is Validated and saved | the date reader (③) reads that inquiry; saved dates (④) set | **KRA last updated ✓ 01-11-2025**<br>**KRA created ✓ 14-02-2008** |
| 3 | 11:12 | Meera fetches CKYC: search, OTP, download | search logged (②); the download is saved; the date reader (③) reads the search entry of the chosen record | **CKYC last updated ✓ 07-06-2022**<br>**CKYC created ✓ 19-01-2017** |
| 4 | 11:13 | Ravi opens the KRA Data page | the page (⑤) reads row ④ | Same as row 2 |
| 5 | 11:20 | Meera corrects a DOB typo on the KRA row | answer cleared as today; saved dates (④) cleared with it | **KRA last updated ↺ ○**<br>**KRA created ↺ ○** |
| 6 | 11:21 | Re-fetch; CVL refuses (account problem) | failure saved as the answer; the date reader (③) gives nothing for a non-success; the older inquiry in the log is not read | KRA last updated ○<br>KRA created ○ |
| 7 | 11:40 | Re-fetch succeeds | as rows 1-2 | **KRA last updated ✓ 01-11-2025**<br>**KRA created ✓ 14-02-2008** |
| 8 | 12:00 | Ravi downloads the Excel | the Excel download (⑥): one query for the KYCs' PANs, one for the rows' dates | CKYC Last Updated 07-Jun-2022<br>KRA Last Updated 01-Nov-2025 |

```
KRA Data: Rahul K Mehta
| KRA status                      | Validated (held by NDML) |
| Record last updated at KRA (i)  | 01/11/2025               |   <- APP_MODDT, not the status date 16/10/2026
| Record created at KRA      (i)  | 14/02/2008               |
```

**What to notice**
- The dates are written in one place, when the answer is saved, so every fetch path gets them.
- A failure never borrows dates from an older logged answer (row 6).
- The Excel never opens a stored answer: CKYC answers average 177 KB.

### Key ideas

| # | Idea | In one line | Card |
|---|---|---|---|
| 1 | Dates follow the answer | Set with a successful record, cleared with anything else | [④](#-saved-dates) |
| 2 | Same fetch only | The reader takes the log entry of the fetch that made the answer | [③](#-date-reader) |
| 3 | Right answer per registry | KRA inquiry, CKYC search | [③](#-date-reader) |
| 4 | Read small columns in bulk | Two queries per Excel sheet, no stored answers | [⑥](#-excel-download) |
| 5 | Old rows once | A hand-run script reuses the same reader | [⑦](#-backfill-script) |

**FAQ**

| Question | Answer |
|---|---|
| Why not show KRA's status date? | It changes on re-validation without any data change (seen on a production KYC) |
| Why not read the dates when showing them? | Fine for one page; the Excel would parse 15-90 MB of answers for 500 KYCs |
| Does this add registry calls? | No; the dates arrive with calls that already happen |

---

## 2. The same picture with real names

### Picture

```mermaid
flowchart LR
    classDef new fill:#d4edda,stroke:#2e7d32,color:#000
    classDef mod fill:#fff3cd,stroke:#b8860b,color:#000
    classDef reuse fill:#eceff1,stroke:#90a4ae,color:#000
    A["① Kra::Cvl::Gateway + Ckyc::Cersai::Gateway<br/><i>ask the registry</i>"]:::reuse
    B["② KycVerify#store_kyc_data<br/>kyc_data.response_data<br/><i>logs every answer</i>"]:::reuse
    C["③ KycData#registry_dates_from_log<br/>KycData.registry_date<br/><i>picks this fetch's two dates</i>"]:::new
    D["④ KycData before_save<br/>registry_updated_on, registry_created_on<br/><i>saves or clears them</i>"]:::mod
    E["⑤ kyc_datas/_show<br/><i>two rows</i>"]:::mod
    F["⑥ InvestorKyc.registry_updated_on<br/>investor_kycs/index.xlsx.axlsx<br/><i>two columns</i>"]:::mod
    G["⑦ docs/operations/<br/>kyc_registry_dates_backfill.md<br/><i>fills older rows</i>"]:::new
    A -- "exchanges" --> B
    B -- "APP_PAN_INQ /<br/>search candidates" --> C
    C -- "{updated:,<br/>created:}" --> D
    G -- "registry_dates_<br/>from_log" --> C
    D -- "two columns" --> E
    D -- "pluck" --> F
    click A "#-registry-answer-and--call-log" "Open card ①"
    click B "#-registry-answer-and--call-log" "Open card ②"
    click C "#-date-reader" "Open card ③"
    click D "#-saved-dates" "Open card ④"
    click E "#-kyc-data-page" "Open card ⑤"
    click F "#-excel-download" "Open card ⑥"
    click G "#-backfill-script" "Open card ⑦"
```

Colour = footprint: **green** new, **amber** modified, **grey** reused unchanged. Exact files are in [lld.md File Map](lld.md#file-map).

### What each box does

| # | Box | Real parts | What it does | When it runs | What it decides | Details |
|---|---|---|---|---|---|---|
| ① | Registry answer | `Kra::Cvl::Gateway`, `Ckyc::Cersai::Gateway` | Calls the registry | Each fetch | — (unchanged) | [card →](#-registry-answer-and--call-log) |
| ② | Call log | `KycVerify#store_kyc_data`, `response_data` | Keeps each answer by time | Each call | — (unchanged) | [card →](#-registry-answer-and--call-log) |
| ③ | Date reader | `KycData#registry_dates_from_log`, `.registry_date` | Finds and parses the two dates | When ④ asks; backfill | Which log entry; which record | [card →](#-date-reader) |
| ④ | Saved dates | `KycData` callback, two columns | Sets or clears the dates | Every save that changes `response` | Success sets, else clears | [card →](#-saved-dates) |
| ⑤ | KYC Data page | `kyc_datas/_show.html.erb` | Shows both rows | Page view | Date or Not available | [card →](#-kyc-data-page) |
| ⑥ | Excel download | `InvestorKyc.registry_updated_on`, `index.xlsx.axlsx` | Adds the columns | Download | Which columns; which row per KYC | [card →](#-excel-download) |
| ⑦ | Backfill script | `docs/operations/kyc_registry_dates_backfill.md` | Fills older rows | Once, by Dev | Rows that would change | [card →](#-backfill-script) |

### One run, end to end

```mermaid
sequenceDiagram
    actor U as Meera
    participant S as CkycKraService
    participant V as KycVerify
    participant G as Kra::Cvl::Gateway
    participant K as KycData
    U->>S: get_kra_data(kra_data)
    S->>V: get_kra_pan_response
    V->>G: lookup(pan, date)
    G-->>V: record + exchanges
    V->>K: store_kyc_data (inquiry, fetch) in response_data
    S->>K: update(status: Success, response:)
    K->>K: before_save: registry_dates_from_log
    K->>K: registry_updated_on, registry_created_on
    K-->>S: saved
    U->>K: open KYC Data page: read the two columns
```

### Lifecycles

Saved dates of one lookup row (derived from the answer, stored in two columns):

```mermaid
stateDiagram-v2
    [*] --> Empty
    Empty --> Set: success saved<br/>with log dates
    Empty --> Empty: success with<br/>no dates, or<br/>failure saved
    Set --> Set: success re-saved<br/>(dates may change)
    Set --> Empty: failure saved<br/>(KRA)
    Set --> Empty: PAN / DOB<br/>corrected
    Set --> Set: CKYC download<br/>fails, or<br/>KRA reuse
```

- Stored: `registry_updated_on`, `registry_created_on` (each may be empty on its own inside "Set").
- "Set" means the row holds a successful record; one or both dates may still be empty because the registry gave none.

### What users see

| Where in CapHive | Today | After this change | Who sees it |
|---|---|---|---|
| KYC › CKYC Data / KRA Data | No registry dates | Two rows | Anyone who can open the page today |
| KYCs › Download › Excel | No registry dates | Up to two columns | Anyone who can download today |

Main journey: opening the KRA Data page.

```
+--------------------------------------------------+
| KRA Data: Rahul K Mehta                          |
| KRA status          | Validated (held by NDML)   |
| (1) Record last updated at KRA (i) | 01/11/2025  |
| (2) Record created at KRA      (i) | 14/02/2008  |
+--------------------------------------------------+
```

| Step | The user... | They see |
|---|---|---|
| 1 | reads (1) | KRA's last change, or Not available |
| 2 | hovers (i) | "As KRA reported it when this record was fetched" |
| 3 | reads (2) | KRA's creation date, on its own |

**Screen standards**

| Screen | Kind | Copies | Breadcrumbs | Tabs (lazy pills) | Turbo | Stats cards | Filter + search | Actions | Help | Full width |
|---|---|---|---|---|---|---|---|---|---|---|
| KYC Data page | show (existing table) | its own rows (Phone row's ⓘ tooltip) | unchanged | none | none (read-only rows) | none | none | unchanged | ⓘ tooltip per label | unchanged |
| KYC list Excel | download | Last AML Report Generated column | — | — | — | — | — | — | — | — |

- No action changes a row; nothing new needs Turbo.

### Design decisions

**At a glance**

| # | Decision | Why, in one line |
|---|---|---|
| D1 | Two date columns on `kyc_data` | The Excel reads small columns, not 177 KB answers |
| D2 | Filled in one `before_save` when `response` changes (KRA: or its call log) | Covers every success and every clear in one place |
| D3 | Only a "Success" save gets dates | A failure must not borrow an older inquiry's dates |
| D4 | KRA: inquiry `APP_MODDT` / `APP_ENTRYDT` | The fetch has neither; the status date is not a data change |
| D5 | CKYC: the chosen search record's `UPDATED_DATE` / `KYC_DATE` | The download masks its date |
| D6 | No fallback between the two dates | "Created" in the updated row would be false |
| D7 | `date` columns, not datetime | CKYC gives no time; one shape for both |
| D8 | Excel: two plucks per sheet, current lookup picked in Ruby | Mirrors `kra_data` / `ckyc_data`; fixed queries |
| D9 | Backfill as a hand-run doc script | The team runs one-off fixes; no rake task |
| D10 | CKYC 2.0 not read | Not live; its answers differ |

#### D1. Two date columns on `kyc_data`

- **Problem:** the Excel needs a date per KYC per registry for hundreds of KYCs. Prod, 24 Dec 2026: CKYC `response` averages 177 KB (max 528 KB, photos), `response_data` 31 KB (max 185 KB).
- **Decision:** add `kyc_data.registry_updated_on` and `kyc_data.registry_created_on` (`date`, nullable).
- **Why:**
  - Reading them is one `pluck` of a few bytes a row.
  - Parsing the logs at download time: 500 × 31 KB ≈ 15 MB average, 90 MB worst case, and the log only grows with each re-fetch.
  - The page also gets a plain column, no JSON walk.
- **Not chosen:** reading `response_data` at download time with `select` — cost grows with fetch history; MySQL `JSON_EXTRACT` with `$.*` paths — keys are timestamps and the test database is SQLite.
- **Where:** `kyc_data` migration; `KycData`.

#### D2. One `before_save` when `response` changes (KRA: or its call log)

- **Problem:** a record is saved in three places (KRA success, CKYC individual download, CKYC business download) and cleared in others (`reset_fetched_data`, KRA failures).
- **Decision:** `before_save :copy_registry_dates, if: :registry_answer_changed?`, declared after `before_save :reset_fetched_data`, so a cleared answer clears its dates. `registry_answer_changed?` is `will_save_change_to_response? || (kra? && will_save_change_to_response_data?)`: a KRA re-fetch can return the same record while its new inquiry has a newer `APP_MODDT` (E6). CKYC stays on `response` only, because its search is logged before the download and a failed download must keep the earlier dates (E16).
- **Why:**
  - One place; a future fetch path gets dates for free.
  - The call log entries of the run are already on the object (logged before the save), so the reader sees them.
- **Not chosen:** setting the dates in `CkycKraService` at each `update` — three places to keep in step, and the clears would be missed.
- **Where:** `KycData`.

#### D3. Only a "Success" save gets dates

- **Problem:** a KRA "not configured" refusal saves a failure answer without calling KRA. The newest inquiry in the log is then an older run's.
- **Decision:** `registry_dates_from_log` returns nothing unless `status == "Success"`; on success, the run's own inquiry or search is the newest one in the log.
- **Why:**
  - A success always logs its inquiry (KRA) or follows its search (CKYC) before the save.
  - A non-validated KRA record is saved as "Failed": no dates, the same as the rest of the app (only 007 is used).
- **Not chosen:** matching log entries by time to the save — fragile and unneeded given the rule above.
- **Where:** `KycData#registry_dates_from_log`.

#### D4. KRA: inquiry `APP_MODDT` / `APP_ENTRYDT`

- **Problem:** KRA sends three record dates; only the inquiry has the data-change one.
- **Decision:** last updated = `APP_MODDT`, created = `APP_ENTRYDT`, from the newest call log entry whose `resdtls` holds `APP_PAN_INQ`.
- **Why:**
  - CVL's spec: `APP_MODDT` "Latest modify Date and Time of KYC record in Parent KRA".
  - A production KYC: `APP_MODDT` 01-11-2025, `APP_STATUSDT` 16-10-2026; the status moved without a data change.
  - The fetch's `KYC_DATA` has neither (CVL spec and both staging replies).
- **Not chosen:** `APP_STATUSDT` from the fetch (already in the answer's `other_details`) — it is a status date.
- **Where:** `KycData#latest_kra_inquiry`.

#### D5. CKYC: the chosen search record's dates

- **Problem:** CKYC's download masks `KYC_DATE` (`********` on a production KYC) and has no updated date; the search may return several records.
- **Decision:** reuse `KycData#ckyc_search_candidates` (the newest search) and take the candidate whose `ckyc_reference_id` equals the row's `external_identifier`, or the only candidate.
- **Why:**
  - `Ckyc::Cersai::Translator#search_records` already keeps `kyc_date` and `updated_date` per candidate.
  - `external_identifier` is the record the OTP and download were for.
- **Not chosen:** the download's `DEC_DATE` — a declaration date, not a registry update.
- **Where:** `KycData#registry_dates_from_log`.

#### D6. No fallback between the two dates

- **Problem:** KRA leaves `APP_MODDT` blank for a record never changed.
- **Decision:** each date stands alone; blank shows "Not available".
- **Why:** the user asked for it; "last updated 14-02-2008" would claim a change that never happened.
- **Not chosen:** last updated = created when blank.
- **Where:** `KycData#registry_dates_from_log`; `_show`.

#### D7. `date` columns

- **Problem:** KRA gives a time of day, CKYC does not.
- **Decision:** both stored as `date`.
- **Why:** freshness is judged in days; one type keeps the page and Excel the same for both.
- **Not chosen:** `datetime` — a CKYC date would show a false midnight.
- **Where:** migration.

#### D8. Excel: two plucks per sheet

- **Problem:** the column must show the KYC's current lookup (newest row for its current PAN), as `InvestorKyc#ckyc_data` / `#kra_data` do, without a query per row.
- **Decision:** `InvestorKyc.registry_updated_on(kyc_scope, sources)` plucks `[id, PAN]` of the sheet's KYCs, then `[investor_kyc_id, source, PAN, registry_updated_on]` of their rows ordered by `id`, keeping the newest row per KYC and source whose PAN equals the KYC's normalised PAN. Columns go after every other header, custom-field headers included (`headers + custom_headers + registry_headers`), so no existing column moves; shown per `current_user.entity.permissions.enable_ckyc?` / `enable_kra?`.
- **Why:**
  - Same pattern as `last_aml_report_generated_at`.
  - PAN comparison in Ruby uses `KycData.normalize_value_for(:PAN, ...)`, the same as `ckyc_data`.
- **Not chosen:** a SQL join on PAN — `investor_kycs.PAN` is not normalised.
- **Where:** `InvestorKyc`, `investor_kycs/index.xlsx.axlsx`.

#### D9. Backfill as a hand-run doc script

- **Problem:** rows fetched before release (27 on production IN, 24 Dec 2026) have no dates.
- **Decision:** `docs/operations/kyc_registry_dates_backfill.md` with a dry run and `EXECUTE=1`, calling `registry_dates_from_log` and `update_columns`.
- **Why:** the team runs one-off fixes by hand; no rake task left behind; precedent `kyc_registry_status_backfill.md`.
- **Not chosen:** a data migration — runs unreviewed on deploy in every region.
- **Where:** docs; `KycData#registry_dates_from_log`.

#### D10. CKYC 2.0 not read

- **Problem:** CKYC 2.0 rows (`api_version 2`) log a different shape and are not live.
- **Decision:** the reader returns nothing for them.
- **Why:** no live data to verify against.
- **Not chosen:** reading `searchResult.lastUpdatedOn` now — untested shape.
- **Where:** `KycData#registry_dates_from_log` (`ckyc_v1?` only).

**FAQ**

| Question | Answer |
|---|---|
| Does the callback slow down every lookup save? | It walks one row's log in memory, only when `response` changes |
| What if a later search happens without a download? | `response` doesn't change, so the dates stay; the next successful download reads the newest search |
| Why not store the KRA status date too? | Not asked for, and it would invite the confusion D4 avoids |

---

## 3. One card per box

### ① Registry answer and ② Call log

Unchanged. The gateways already log every answer into `response_data` before the outcome is saved.

| Owns | Reads / receives | Produces |
|---|---|---|
| Registry calls; the call log | PAN, DOB, OTP | `response_data[time] = answer` (KRA `resdtls` parsed; CKYC without files) |

- KRA: `KycVerify#cvl_kra_lookup` logs the inquiry and the fetch in its `ensure`, so both are on the object before `CkycKraService#get_kra_data` saves.
- CKYC: `KycVerify#ckyc_call` logs each step; the search is saved before the OTP step.

**Worked examples:** H1, H2 (the entries they read).

**FAQ**

| Question | Answer |
|---|---|
| Is anything new logged? | No |

### ③ Date reader

Finds the two dates of the fetch that produced the row's answer, and parses them.

| Owns | Reads / receives | Produces |
|---|---|---|
| Which entry, which record, date parsing | `status`, `source`, `api_version`, `external_identifier`, `response_data` | `{ updated: Date or nil, created: Date or nil }` |

```mermaid
flowchart TD
    S{"status Success<br/>and answer present?"} -- "no" --> N["no dates"]
    S -- "yes" --> T{"which registry?"}
    T -- "KRA" --> K["newest entry with<br/>resdtls.APP_PAN_INQ"]
    K --> K2["APP_MODDT, APP_ENTRYDT"]
    T -- "CKYC 1.0" --> C["ckyc_search_candidates"]
    C --> C2{"candidate matching<br/>external_identifier?"}
    C2 -- "yes" --> C3["its updated_date, kyc_date"]
    C2 -- "no, one only" --> C3
    C2 -- "no, several" --> N
    T -- "CKYC 2.0" --> N
    K2 --> P["registry_date each"]
    C3 --> P
```

`KycData.registry_date(text)`:

| Input | Output |
|---|---|
| `01-11-2025 08:10:00` | 2025-11-01 |
| `16/10/2026 12:40:00` | 2026-10-16 |
| `07-06-2022` | 2022-06-07 |
| `""`, `nil` | nil |
| `01/01/1900`, `00-00-0000` | nil (placeholder) |
| `31-02-2025`, `********` | nil (unreadable) |

**Worked examples:** H1, H2, E1, E2, E7, E8, X1, X2, X3, X4.

**FAQ**

| Question | Answer |
|---|---|
| Why the newest inquiry? | On success it is always this run's (D3) |
| Several CKYC candidates and none matches? | No dates; cannot happen after a valid pick, which sets `external_identifier` |

### ④ Saved dates

Two columns on the lookup row, kept in step with its answer.

| Owns | Reads / receives | Produces |
|---|---|---|
| `registry_updated_on`, `registry_created_on`; `copy_registry_dates` | ③'s result on each save that changes `response` | Two stored dates |

- Order: `reset_fetched_data` (may set `response = nil`) runs first, then `copy_registry_dates`.
- KRA reuse inside the window and a failed CKYC download don't change `response`: the dates stay.
- No form field, no strong param: users cannot set them.

**Worked examples:** H1, E3, E4, E5, E6, E16, X1, X2.

**FAQ**

| Question | Answer |
|---|---|
| `persist_call_log!` uses `update_columns`; does it touch the dates? | No; it saves only the log and never changes `response` |
| Does it fire `sync_investor_kyc_registry_fields` more often? | No; that already runs after every save |

### ⑤ KYC Data page

Two rows in `kyc_datas/_show.html.erb`, after **CKYC Number** / **KRA status**.

| Owns | Reads / receives | Produces |
|---|---|---|
| Labels, tooltip, "Not available" | The row's two columns | Two table rows (`data-testid` `registry-updated-on`, `registry-created-on`) |

- Date shown with `l(date)` like the page's DOB.
- No query added.

**Worked examples:** H1, E1.

**FAQ**

| Question | Answer |
|---|---|
| Shown for CKYC 2.0 rows? | Yes, as Not available |

### ⑥ Excel download

| Owns | Reads / receives | Produces |
|---|---|---|
| Which columns, which row per KYC | Sheet's KYC scope; entity permissions | Two columns per sheet, `dd-mmm-yyyy` date cells |

```mermaid
flowchart LR
    P["permissions:<br/>ckyc? kra?"] --> H["headers at the end,<br/>after custom fields"]
    Q1["pluck id, PAN<br/>of the sheet's KYCs"] --> M["newest row per<br/>KYC and source,<br/>same PAN"]
    Q2["pluck investor_kyc_id,<br/>source, PAN, date"] --> M
    M --> R["cell per row<br/>(hash lookup)"]
```

**Worked examples:** H3, E9, E10, E11, E12, E13, E14, E15.

**FAQ**

| Question | Answer |
|---|---|
| Why per sheet, not once? | Each sheet has its own scope (`individual` / `non_individual`), as today |
| Investor users? | Columns follow their own entity's switches, normally off |

### ⑦ Backfill script

A hand-run script in `docs/operations/kyc_registry_dates_backfill.md`.

| Owns | Reads / receives | Produces |
|---|---|---|
| Dry run and run | `KycData` rows with an answer | Counts; with `EXECUTE=1`, the two columns via `update_columns` |

- `find_each` over `KycData.where.not(response: nil)`; per row, compares ③'s result with the columns.
- Dry run prints `seen`, `would_change` per source; run prints `changed`, `failed`. A row failing is counted and logged; the loop goes on.
- `update_columns`: no callbacks, `updated_at` unchanged (the KRA reuse window reads it).
- Safe to run twice.

**Worked examples:** H4, E17.

**FAQ**

| Question | Answer |
|---|---|
| Digio-era rows? | Their logs have no CVL inquiry / CERSAI search shape: no dates, counted as unchanged |

---

## 4. Reference

### Class diagram

```mermaid
classDiagram
    namespace investor_kycs {
        class KycData {
            <<Model>>
            +date registry_updated_on
            +date registry_created_on
            +registry_dates_from_log() Hash
            +registry_date(text)$ Date
            -copy_registry_dates()
            -latest_kra_inquiry() Hash
        }
        class InvestorKyc {
            <<Model>>
            +registry_updated_on(kyc_scope, sources)$ Hash
        }
    }
    InvestorKyc "1" --> "*" KycData : kyc_datas
```

### Data model and schema changes

```mermaid
erDiagram
    investor_kycs ||--o{ kyc_data : "kyc_datas"
    investor_kycs {
        bigint id PK
        string PAN
    }
    kyc_data {
        bigint id PK
        bigint investor_kyc_id FK
        string source "kra | ckyc"
        string PAN
        string status
        json response
        json response_data
        date registry_updated_on "NEW"
        date registry_created_on "NEW"
    }
```

**Indexes:** none new; the Excel filters `kyc_data` on the existing `index_kyc_data_on_investor_kyc_id`.

**Schema changes**

**`kyc_data`** (changed): holds the registry's dates of the fetched record so pages and the Excel need not read the stored answers.

| Column / index | What changed | Why it's needed |
|---|---|---|
| `registry_updated_on` | Added: date, null | Last change at the registry (KRA `APP_MODDT`, CKYC `UPDATED_DATE`) |
| `registry_created_on` | Added: date, null | Creation at the registry (KRA `APP_ENTRYDT`, CKYC `KYC_DATE`) |

**Changes to existing models:** (flagged for approval)
- `KycData`: one `before_save`, two public readers, two private helpers.
- `InvestorKyc`: one class method beside `last_aml_report_generated_at`.

### Component contracts

| From → To | Contract | Direction rule |
|---|---|---|
| ① → ② | `exchanges` → `store_kyc_data(kyc_data, response, request:)` | unchanged |
| ② → ③ | `response_data` hash; KRA `resdtls.APP_PAN_INQ` hash; CKYC `search_response` / `search_results` | ③ only reads |
| ③ → ④ | `{ updated: Date?, created: Date? }` | ④ assigns both, always together |
| ⑦ → ③ | same call as ④ | ⑦ writes with `update_columns` only |
| ④ → ⑤ | two columns | read only |
| ④ → ⑥ | `{ "ckyc" => { kyc_id => Date? }, "kra" => {...} }` | read only |

### Notifications

None. The change adds dates to a page and a download. No email, in-app alert or WhatsApp is sent, added, changed or suppressed for investors or internal users; the lookups' existing support emails are untouched.

### Cross-cutting concerns

#### Transactions and queries

- The dates are written in the same `UPDATE` as the answer; no new transaction.
- Excel: two queries per sheet, no per-row query.

#### Exception handling and monitoring

N/A — the reader returns nil for anything unreadable; nothing new can fail a lookup. The backfill logs and counts failed rows.

#### Architecture and design patterns

| # | Pattern | How this design applies it | Existing example reused | Where |
|---|---|---|---|---|
| 1 | Pack boundaries | All inside `core/investor_kycs` | — | ③ ④ ⑤ ⑥ |
| 2 | Thin controllers, skinny models | No controller change; small model readers | `KycData#ckyc_search_candidates` | ③ ④ |
| 3 | Single responsibility | Reader reads, callback stores, views show | — | ③ ④ |
| 4 | Reuse before you add | Search candidates, PAN normaliser, AML export pattern | `ckyc_search_candidates`, `last_aml_report_generated_at` | ③ ⑥ |
| 5 | Configuration as data | not needed — follows existing `enable_ckyc` / `enable_kra` | entity permissions | ⑥ |
| 6 | Explicit state machines | not needed — derived from `response` ([Lifecycles](#lifecycles)) | — | ④ |
| 7 | Append-only audit records | not needed — the call log already is | `response_data` | ② |
| 8 | Background work | not needed — in-memory on save; Excel two queries | — | — |
| 9 | Notifications | not needed — none | — | — |
| 10 | UI | Two table rows; ⓘ tooltip like the Phone row | `kyc_datas/_show` | ⑤ |
| 11 | Queries and data | `pluck` into hashes; no N+1 | AML column | ⑥ |
| 12 | AI | not needed | — | — |
| 13 | Rollout | Follows each entity's CKYC / KRA switch; backfill per region | — | ⑥ ⑦ |
| 14 | YAGNI / DRY | One reader for callback and backfill; no status date | — | ③ |

#### Performance

- Volume: prod IN, 24 Dec 2026: 27 lookup rows; 52 KYCs in the largest CKYC/KRA fund. Design for thousands.
- The callback walks one row's log in memory, on lookup saves only.

**Query budget**

| Page / frame / job | Rows shown or processed | Queries (budget, independent of rows) | Preloads / grouped queries | Per-row lookups avoided |
|---|---|---|---|---|
| KYC Data page | 1 lookup row | +0 | columns on the loaded row | JSON walk of the log |
| KYC list Excel (per sheet) | 10-1,000 KYCs | +2 | `pluck(:id, :PAN)`; `pluck(investor_kyc_id, source, PAN, registry_updated_on)` | `kyc.kra_data` / `ckyc_data` per row |
| Backfill script | all rows with an answer | 1 per 1,000 + 1 write per changed row | `find_each` | — |

#### Security

| # | Item | How this design meets it | Where | Test |
|---|---|---|---|---|
| 1 | Authorization (Pundit) | No new action; page and download keep their `authorize` | `KycDatasController#show`, `InvestorKycsController#index` | existing |
| 2 | Tenant isolation | Excel reads only rows of the already policy-scoped KYC list | ⑥ | E12 |
| 3 | Mass assignment | Dates not permitted; set only by the callback | ④ | E4 |
| 4 | No code from data | No dynamic calls | — | — |
| 5 | Injection | `pluck` with bound ids; no interpolation | ⑥ | — |
| 6 | Background jobs | N/A — no jobs | — | — |
| 7 | Files and documents | N/A — no uploads | — | — |
| 8 | AI / LLM | N/A — no AI | — | — |
| 9 | Webhooks, tokens, links | N/A — none | — | — |
| 10 | Rate limiting and cost | No registry calls added | — | — |
| 11 | Audit and logging | Dates are derived; `kyc_data` changes already logged as today; no PII logged | ④ ⑦ | — |
| 12 | Verification | Brakeman clean; no new controller action, so no new `features/security/` scenario | — | — |
| 13 | Stored paths and merge fields | N/A — no user paths | — | — |
| 14 | File names from data | N/A | — | — |
| 15 | Hosts and URLs | N/A | — | — |
| 16 | Enforce at the endpoint | Columns follow the same permissions the lookups use | ⑥ | E9, E10 |
| 17 | Impersonation | N/A — nothing credential-related | — | — |
| 18 | Second person on money | N/A — no money | — | — |
| 19 | Verification flags | Dates are not verification flags and not editable | ④ | — |
| 20 | Security events | N/A — the existing export event (if any) is unchanged | — | — |
| 21 | PII and secrets | Registry dates of a record, not personal data; no new secret | ④ | — |
| 22 | Emails that carry access | N/A — no emails | — | — |
| 23 | Front end | Dates rendered escaped by ERB | ⑤ | — |
| 24 | Inbound and switch-on | N/A — no flag | — | — |

### Worked examples

**ID legend:** **H** = Happy path · **E** = Edge case · **X** = Error (exception) case.

**Shared setup:**

| Record | Name | Key data |
|---|---|---|
| Entity | Urban (Investment Fund) | CKYC and KRA on, tested CVL and CERSAI connections (faked) |
| Investor / KYC | Investor 1 | Individual, PAN ABCDE1234F, DOB 16/08/1985 |
| KRA inquiry | (CVL fake) | status 107, `APP_ENTRYDT` 14-02-2008 00:00:00, `APP_MODDT` 01-11-2025 08:10:00, `APP_STATUSDT` 16-10-2026 12:40:00 |
| CKYC search | (CERSAI fake) | INHELN17011111, `KYC_DATE` 19-01-2017, `UPDATED_DATE` 07-06-2022 |

Features: **A** = `features/kyc/kyc_registry_dates.feature` (new) · **B** = `features/kyc/investor_kyc_xlsx_export.feature` (extended).

#### Happy Path

| # | Scenario | Given | When | Then | Spec scenario | Feature |
|---|---|---|---|---|---|---|
| H1 | KRA modified record | Shared KRA inquiry | KRA step opened | Row: 2025-11-01 / 2008-02-14; page shows 01/11/2025, 14/02/2008 (not 16/10/2026) | Modified record; Both dates known | A |
| H2 | CKYC one record | Shared CKYC search | search, OTP, download | Row: 2022-06-07 / 2017-01-19 | One record found | A |
| H3 | Excel, both on | H1 and H2 rows | IndividualKyc Excel | CKYC Last Updated 07-Jun-2022, KRA Last Updated 01-Nov-2025, as the last two columns | Both registries on | B |
| H4 | Backfill an older KRA row | Successful KRA row, columns empty, inquiry logged with `APP_MODDT` 18-09-2024 19:03:51 | doc script: dry run, then `EXECUTE=1` | dry run `would_change=1`, nothing saved; run `changed=1`, 2024-09-18 saved; status, response, updated_at unchanged | Older KRA record | A |

#### Edge Cases

| # | Scenario | Given | When | Then | Spec scenario | Feature |
|---|---|---|---|---|---|---|
| E1 | KRA never modified | `APP_MODDT` "", `APP_ENTRYDT` 21-03-2016 08:38:08 | KRA step | Updated nil / created 2016-03-21; page "Not available" and 21/03/2016 | Never modified (both) | A |
| E2 | CKYC several records | Two candidates, second has 02-01-2020 / 03-01-2020 | user picks second; download | Second's dates | Several records found | A |
| E3 | KRA reuse window | H1 done | KRA step again within 10 min | No CVL call; same dates | — (reuse rule) | A |
| E4 | PAN corrected | H1 done | PAN changed to ABCDE1234G | Both nil | PAN corrected | A |
| E5 | DOB corrected | H1 done | DOB changed | Both nil | PAN corrected (same rule) | A |
| E6 | Newer date on re-fetch | H1 done; inquiry now `APP_MODDT` 05-12-2026 10:00:00 | forced re-fetch | Updated 2026-12-05 | Re-fetch after the investor updated their record | A |
| E7 | Placeholder dates | `APP_MODDT` 00-00-0000 00:00:00, `APP_ENTRYDT` 01-01-1900 00:00:00 | KRA step | Both nil | Modified record (placeholder rule) | A |
| E8 | Slash format | `APP_MODDT` 16/10/2026 12:40:00 | KRA step | 2026-10-16 | Modified record (separator rule) | A |
| E9 | Excel, only KRA on | KRA on, CKYC off | Excel | KRA column only | Only KRA on | B |
| E10 | Excel, neither on | both off | Excel | neither column | Neither on | B |
| E11 | Excel, no lookup / no date | KYC 2 never looked up; KYC 3 KRA row with no date | Excel | Empty cells | No date | B |
| E12 | Excel, lookup for an old PAN | KRA row for ABCDE9999Z on a KYC now ABCDE1234F | Excel | Empty cell | Lookup for an old PAN | B |
| E13 | Excel, custom fields and AML on | AML on, custom field Notes, H3 data | Excel | The two columns come after Notes, last; Last AML Report Generated and Notes keep their places | Both registries on (placement) | B |
| E14 | Excel, NonIndividual sheet | company KYC with a KRA date | NonIndividualKyc Excel | KRA Last Updated filled | Both registries on (both sheets) | B |
| E15 | Excel query budget | 20 KYCs with CKYC and KRA rows | Excel | Same query count as with 2 KYCs | Both registries on (fixed queries) | B |
| E16 | CKYC download fails later | H2 done | new download refused | Dates unchanged | Failed CKYC download keeps the earlier record | A |
| E17 | Backfill twice | H4 done | doc script dry run again | `would_change=0` | Older KRA record (idempotent) | A |

#### Error Cases

| # | Scenario | Given | When | Then (what the user sees, who is alerted) | Spec scenario | Feature |
|---|---|---|---|---|---|---|
| X1 | KRA not validated | inquiry with dates, status 103 (On Hold) | KRA step | Failed; both nil; page Not available | Record found but not validated | A |
| X2 | KRA refused after success | H1 done; CVL refuses (account) | forced re-fetch | Both nil; older inquiry not read | KRA refused after an earlier success | A |
| X3 | CKYC 2.0 row | `api_version 2` row saved with a record | save | Both nil | One record found (1.0 only) | A |
| X4 | Unreadable date | `APP_MODDT` 31-02-2025 00:00:00 | KRA step | Updated nil, created set; lookup succeeds | Modified record (unreadable = none) | A |

### Testing

- Cucumber only. Feature A reuses the CVL and CERSAI fakes (`@kra-http`, `@ckyc-http`) and the KRA / CKYC lookup steps; the CVL fake gains settable inquiry fields. Feature B reuses the export steps (Roo).
- New steps: `features/step_definitions/kyc/kyc_registry_dates_steps.rb`.
- Every scenario carries a comment with its ID; code comments name the IDs they implement.

### Risks and open questions

- Two KRA rows run in the same second share a log key prefix → keys get `#2`; sorting by key string stays in order for up to 9 entries per second (existing behaviour of `pending_otp_request_id`).
- A CKYC search after a download, without a new download → `response` is unchanged, dates stay; correct.
- Digio-era rows → no dates after backfill; shown as Not available.

| # | Open question | Current thinking | Status |
|---|---|---|---|
| 1 | Excel position | At the far right, after the custom-field columns | Resolved 24 Dec 2026 (user) |
| 2 | Show CKYC's created date too? | Yes, same two rows for both registries | Resolved 24 Dec 2026 (user) |
| 3 | Where the backfill script lives | `docs/operations/kyc_registry_dates_backfill.md`, as the status backfill | Resolved 24 Dec 2026 (user) |

### Post-deploy steps

| Step id | Environment | What to do (exact command) | Why | Done when |
|---|---|---|---|---|
| registry-dates-dry-run | production | Save the script from `docs/operations/kyc_registry_dates_backfill.md` as `/tmp/kyc_registry_dates_backfill.rb`; `bin/rails runner /tmp/kyc_registry_dates_backfill.rb` | Counts rows that would get dates; writes nothing | Counts printed |
| registry-dates-run | production | `EXECUTE=1 bin/rails runner /tmp/kyc_registry_dates_backfill.rb`, then the dry run again | Fills older rows | Second dry run shows `would_change=0` |
| registry-dates-spot-check | production | Open one older KRA Data page | Confirms dates show | Dates or Not available as expected |

**FAQ**

| Question | Answer |
|---|---|
| Where do I start reviewing? | [D3](#d3-only-a-success-save-gets-dates) and card [③](#-date-reader): picking the right log entry is the only subtle part |
| Why is the migration safe? | Two nullable columns, no default, no backfill in the migration |
