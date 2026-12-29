# KYC registry status filters — Proposal

> **Audience:** Business team, product, QA, support — non-technical.
> **Companion document:** [Design](design.md)
> **New to this? Start with the [Workflow Journey](#workflow-journey)** — every action, in order, from start to the outcome.

> **Planning phase — no code changes.** This document proposes and explains the change.

---

## Why

- The KYC list can only be filtered by CapHive's own fields (verified, AML status, expiry...). It cannot answer **"which of our KYCs are Validated at KRA?"** or **"which have no CKYC record?"**.
- CKYC and KRA already answer these questions for every KYC that was looked up, but the answer sits on the lookup page of each KYC. Nobody can list, filter or save a report over it.
- The company already has a way to filter on extra fields (a custom field with **Show in filter** ticked) and a way to keep a filter as a report (the heart on the filter panel). The registry answers just are not stored where those can reach them.
- Even with the fields, "show me every KYC that is not validated at KRA" means building a filter by hand each time. The **New KYC** menu already has one-click shortcuts for send status; registry status has none.
- Today only the registry's email and phone are copied onto the KYC, and only when someone picks "Select CKYC / KRA data". A status needs to be there after **every** lookup, including failed and half-finished ones.

## What Changes

- Every KYC gets four registry fields, filled in by the system after each CKYC or KRA lookup:
  - **CKYC Status** and **CKYC Number**
  - **KRA Status** and **KRA Number** (the application number KRA gives the record)
- The four fields appear on the KYC form type with **Show in filter** already ticked, so they show in the KYC list filter and can be saved as a report with the heart.
- Values are the registry's own words, stored as given. Nothing is translated, grouped or hidden, so a status CKYC or KRA invents tomorrow is filterable the day it appears.
- Fields are read-only: only a lookup writes them.
- The **New KYC** menu on the KYC list gets two submenus, **CKYC** and **KRA**, each with three one-click shortcuts: **Success**, **Not done** and **Failed**.
- "Not done" means everything that is not success, **including KYCs never looked up**. A plain "does not contain" filter would drop those blank ones, so the shortcuts use their own named filters instead of text conditions.
- A fund with no KYC form type gets a default one (Individual and Non-Individual) so the fields have somewhere to live.
- KYCs looked up before this change are filled in by a one-off script (a separate document; you run it, not the app).
- **BREAKING (dark feature only):** the unused CKYC 2.0 list filter (`CKYC: Not registered` shortcut, the CKYC column and its filter) is removed. It only appeared when CKYC 2.0 was switched on, which it is not.

### Key concepts

```mermaid
flowchart LR
    R["Registry answer<br/>(CKYC or KRA lookup)"] -->|"copied after every lookup"| F["Registry fields on the KYC<br/>status + number"]
    F -->|"Show in filter ticked"| L["KYC list filter"]
    L -->|"heart"| S["Saved report"]
```

| Concept | What it means for you | Example |
|---|---|---|
| Registry fields | Four read-only fields on the KYC holding what CKYC and KRA last said | KRA Status = Validated (held by NDML) |
| CKYC Status | The outcome of the latest CKYC lookup, as CapHive records it | Success, Not Found, OTP Sent |
| KRA Status | What KRA says about the record, in KRA's words | Registered (held by NDML) |
| KRA Number | The application number on the KRA record | 1234567890 |
| Show in filter | A tick on a field that makes it available in the filter panel | already ticked for these four |
| Blank | The KYC has not been looked up (or the answer was cleared) | filter with "is blank" |
| Shortcut | A menu item under New KYC that opens the KYC list already filtered | New KYC › KRA › Not done |
| Bucket | One of three groups a status falls into: Done, Failed, or Not done | "Registered (held by NDML)" is Not done |

- **Why CKYC Status is CapHive's word, KRA Status is the registry's**
  - CKYC 1.0 returns a record or nothing. It has no status of its own, so the status is what CapHive logged for the lookup.
  - KRA returns a status for every record, even one that is not validated. That is shown as it comes.
  - Example: KRA says "Registered (held by NDML)" — shown exactly so.
- **The three buckets**
  - **Success:** CKYC "Success". KRA "Validated" (any holder). A KRA "Registered" record is **not** done: it still needs validating.
  - **Failed:** the lookup went wrong. CKYC: Failed, Send OTP Failed, OTP Failed, Face Check Failed, Unavailable. KRA: Failed, Not Configured, Unavailable.
  - **Not done:** everything except Done, including blank. So Failed KYCs are also in Not done.
  - Example: a KYC with KRA "Registered (held by NDML)" is in Not done only; one with KRA "Failed" is in both Not done and Failed.
- **What this does NOT do**
  - It does not decide whether a KYC is acceptable. It only makes the answer filterable.
  - It does not offer a dropdown of statuses: you type the word (use "contains", e.g. Validated matches "Validated (held by NDML)").

### Flow Diagram

**Before:** the answer lives only on each KYC's lookup page.

```mermaid
flowchart LR
    A["Open KYC list"] --> B["Cannot filter by CKYC / KRA"]
    B --> C["Open each KYC, then its CKYC / KRA page"]
    C --> D["Note status by hand"]
    classDef manual fill:#fdecea,stroke:#c62828,color:#000
    class B,C,D manual
```

**After:** filter, and keep the filter as a report.

```mermaid
flowchart LR
    A["Open KYC list"] --> B["Filter: KRA Status contains Validated<br/>or New KYC › KRA › Done"]
    B --> C["Matching KYCs listed"]
    C --> D["Heart: save as a report"]
    classDef new fill:#d4edda,stroke:#2e7d32,color:#000
    class B,C,D new
```

---

## Workflow Journey

### Who is involved

| Person | Role | What they do in the journey |
|---|---|---|
| Meera | Fund admin | Looks up CKYC / KRA, filters the KYC list, saves reports |
| Dev (support) | CapHive team | Runs the one-off script for KYCs looked up earlier |

### The journey on one page

```mermaid
flowchart TD
    subgraph P0["Before you start (exists today)"]
        Z1["KYCs with a PAN; some already looked up"]
    end
    subgraph PA["Part A — once (rollout)"]
        A1["A1 Release goes live"] --> A2["A2 Dev runs the script for KYCs looked up before"]
        A2 --> A3["A3 Fields and values now exist on those KYCs"]
    end
    subgraph PB["Part B — every time"]
        B1["B1 Meera looks up CKYC or KRA on a KYC"] --> B2["B2 System copies status and number to the KYC"]
        B2 --> B3["B3 Meera opens KYC list and filters"]
        B3 --> B4{"Right list?"}
        B4 -- "no" --> B3
        B4 -- "yes" --> B5["B5 Meera saves it with the heart"]
    end
    P0 --> A1
    A3 --> B1
    classDef once fill:#e3f2fd,stroke:#1565c0,color:#000
    classDef every fill:#d4edda,stroke:#2e7d32,color:#000
    class A1,A2,A3 once
    class B1,B2,B3,B4,B5 every
```

### Before you start

| Needed | Why | Where it comes from |
|---|---|---|
| KYC with a PAN | Lookups run on the PAN | Existing |
| CKYC / KRA set up for the fund | Without it there is no lookup | Existing (fund setup) |
| A KYC form type for the fund | Fields live on it | Created automatically if missing |

### Part A — once (rollout)

| Step | Who | Where | Action | What the system does | What you see |
|---|---|---|---|---|---|
| A1 | Dev | Release | Deploy | New KYCs and later lookups write the fields | Nothing yet on old KYCs |
| A2 | Dev | Server | Run the script from the docs | Reads each KYC's stored CKYC / KRA answers and fills the four fields | Count of KYCs filled, per fund |
| A3 | Meera | KYC list › Filter | Open the filter | Offers the four fields | CKYC Status, KRA Status, CKYC Number, KRA Number in the list |

### Part B — every time

| Step | Who | Where | Action | What the system does | What you see |
|---|---|---|---|---|---|
| B1 | Meera | KYC › Fetch KRA Data | Fetch | KRA answers | Normal KRA result page |
| B2 | — | background | — | Copies KRA Status and KRA Number onto the KYC | Fields show on the KYC page |
| B3 | Meera | KYC list › Filter | KRA Status — contains — Validated | Lists matching KYCs | The list, with a filter badge |
| B5 | Meera | Filter › heart | Save | Stores the filter as a report | Heart filled in |
| B6 | Meera | KYC list › New KYC › KRA › Not done | Click the shortcut | Lists KYCs not validated at KRA, including never looked up | List with a filter badge; heart can save it |

### What you see

```
KYC page (read-only block)                   Filter
+--------------------------------+           +---------------------------------------+
| KRA Status   Validated (held   |           | KRA Status | contains | Validated     |
|              by NDML)          |           | CKYC Status| is blank |               |
| KRA Number   1234567890        |           +---------------------------------------+
| CKYC Status  Not Found         |              3 filters applied   [heart]
| CKYC Number  (blank)           |
+--------------------------------+

New KYC menu
+------------------------+
| Send Status: ...       |
|------------------------|
| CKYC             >     |--> Success
| KRA              >     |    Not done
|------------------------|    Failed
| Onboarding Agent: ...  |
+------------------------+
```

### What goes wrong

- Meera opens **New KYC › KRA › Done** expecting everyone at KRA, and a KYC with "Registered (held by NDML)" is missing.
  - Why: Done means Validated only; Registered is not validated yet.
  - Fix: use **New KYC › KRA › Not done**, or filter KRA Status contains Registered.
- Meera filters **KRA Status equals Validated** and gets none, though KRAs show "Validated (held by NDML)".
  - Why: "equals" needs the exact words, and NDML-held records carry "(held by NDML)".
  - Fix: use **contains**.
- A KYC was looked up last year and is not in the filter.
  - Why: the script (A2) has not run for it.
  - Fix: Dev runs the script; it is safe to run twice.

### Summary: the minimum actions

| # | Action | Who | How often |
|---|---|---|---|
| 1 | Run the one-off script | Dev | Once, after release |
| 2 | Filter the KYC list on the new fields | Meera | As needed |
| 3 | Save the filter with the heart | Meera | Once per report |

---

## User Stories

### US-1: See registry status on the KYC
**As a** fund admin, **I want** each KYC to show what CKYC and KRA last said, **So that** I do not open the lookup page to find out.

**Acceptance criteria:**
- After a KRA lookup the KYC shows KRA Status and KRA Number.
- After a CKYC lookup the KYC shows CKYC Status, and CKYC Number once the record is downloaded.
- The fields cannot be edited by hand.

### US-2: Filter and save by registry status
**As a** fund admin, **I want** to filter the KYC list by CKYC and KRA status and keep it as a report, **So that** I can chase the KYCs that need action.

**Acceptance criteria:**
- The four fields are in the filter panel with no setup by the fund.
- "contains", "equals" and "is blank" all work.
- The heart saves the filter and reopens it later.

### US-3: Values stay true
**As a** fund admin, **I want** the fields to change when a lookup changes, **So that** the list never shows an old answer.

**Acceptance criteria:**
- A second lookup replaces the values.
- Changing the PAN or date (which clears the lookup) clears the fields.
- A KYC with no lookup has blank fields.

### US-4: Works for funds with no KYC form type
**As a** fund admin, **I want** it to work without configuring forms, **So that** I do not need support.

**Acceptance criteria:**
- A fund with no KYC form type gets one on its first lookup (Individual or Non-Individual to match the KYC).
- A fund that has one keeps it; the four fields are added to it.

### US-5: One-click lists in the New KYC menu
**As a** fund admin, **I want** shortcuts for "done", "not done" and "failed" per registry, **So that** I get the usual lists without building a filter.

**Acceptance criteria:**
- **New KYC** has a **CKYC** and a **KRA** submenu, each with Success, Not done, Failed.
- **Not done** includes KYCs never looked up.
- A shortcut result can be saved with the heart, like any filter.
- A fund without CKYC does not see the CKYC submenu; without KRA, not the KRA submenu.
- Investors do not see these shortcuts (the menu is for the fund's team).

---

## UI Behavior

### KYC list filter

```
+----------------------------------------------------------+
| Filter                                  3 filters applied |
| [KRA Status v] [contains v] [Validated       ]   (x)      |
| [CKYC Status v] [equals v]  [Success         ]   (x)      |
| [CKYC Number v] [is blank v]                     (x)      |
+----------------------------------------------------------+
```

### New KYC menu (KYC list)

```
+---------------------------------+
| Individual / Non Individual ... |
| Report                          |
| View All Custom Notifications   |
| ...                             |
| Send Status: Verified           |
|---------------------------------|
| CKYC                          > | Success
| KRA                           > | Not done
|---------------------------------|  Failed
| Onboarding Agent: Completed     |
+---------------------------------+
```

**Behavior notes:**
- The CKYC and KRA submenus sit between the "Send Status" links and the "Onboarding Agent" links, and open to the side like the submenus on the fund page.
- The CKYC submenu shows when the fund has CKYC switched on; the KRA submenu when it has KRA switched on.
- Each shortcut opens the KYC list with a filter badge (1 filter applied); it behaves as the other shortcuts do and can be saved with the heart.
- The four fields sit with the other custom fields in the attribute list.
- Values are typed, not picked: there is no dropdown.
- On the KYC page and form the fields show as read-only text.

---

## What This Feature Does NOT Cover

| Excluded | Covered In |
|---|---|
| A dropdown of known statuses | Not planned (values are as the registry gives them) |
| Grouping or renaming statuses | Not planned |
| Separating KRA "no record" from "call failed" (both read Failed) | Later, if needed |
| Re-pointing the removed "CKYC: Not registered" shortcut | Not done: CKYC "Not Found" KYCs are in CKYC › Not done; a "Not Found" only shortcut is later if asked |
| Shortcuts for other statuses (Registered, Under Process, OTP Sent...) | Use the filter panel (contains) |
| Showing the number of KYCs in each shortcut | Not planned |
| CKYC 2.0 identity statuses | Removed with CKYC 2.0 list filter |
| KRA holder as its own field (it stays inside the status text) | Not planned |
| Changing what a lookup does | Unchanged |

---

## Validation Rules

| Field | Rule | Default |
|---|---|---|
| CKYC Status | Text, read-only, shown in filter | blank |
| KRA Status | Text, read-only, shown in filter | blank |
| CKYC Number | Text, read-only, shown in filter | blank |
| KRA Number | Text, read-only, shown in filter | blank |

---

## Behavior Rules

| Scenario | What User Sees |
|---|---|
| KRA record found, validated, held by NDML | KRA Status "Validated (held by NDML)", KRA Number filled |
| KRA record registered but not validated | KRA Status "Registered (held by NDML)", KRA Number filled |
| KRA no record, error, not set up, or unavailable | KRA Status "Failed" / "Not Configured" / "Unavailable", KRA Number blank |
| CKYC record downloaded | CKYC Status "Success", CKYC Number filled |
| CKYC no record for the PAN | CKYC Status "Not Found", CKYC Number blank |
| CKYC OTP sent, not yet entered | CKYC Status "OTP Sent", CKYC Number blank |
| Never looked up | All four blank |
| PAN or date changed, clearing the lookup | All four of that source blank |
| Registry returns a status never seen before | Shown as is; filterable. In shortcuts it is Not done (never Done or Failed) |
| KRA Validated (held by NDML) | New KYC › KRA › Done |
| KRA Registered (held by NDML) | KRA › Not done only |
| KRA Failed, Not Configured, Unavailable | KRA › Failed and KRA › Not done |
| CKYC Success | CKYC › Done |
| CKYC Not Found, OTP Sent, Multiple Found | CKYC › Not done only |
| CKYC Failed, Send OTP Failed, OTP Failed, Face Check Failed, Unavailable | CKYC › Failed and CKYC › Not done |
| Never looked up (blank) | Not done for both registries |

---

## Resolved Design Decisions

| # | Decision | Resolution |
|---|---|---|
| 1 | When are the fields written? | After every lookup save, not only on "Select data" |
| 2 | KRA vs CKYC naming | `kra_app_no` is labelled "KRA Number" |
| 3 | Statuses as given or cleaned up? | As given; "held by NDML" stays in the text; filter with contains |
| 4 | "Not looked up" | Blank; filter "is blank" |
| 5 | CKYC 2.0 `ckyc_status_eq` filter | Removed (it would clash with the new field's filter) |
| 6 | No KYC form type | Create a default Individual / Non-Individual one |
| 7 | KYCs looked up before release | One-off script in a document, run by Dev |
| 8 | Editable by hand? | No, read-only |
| 9 | Shortcuts in New KYC, per registry | Success, Not done, Failed under CKYC and KRA submenus |
| 10 | How shortcuts filter | Named filters, not text conditions: "does not contain" would drop KYCs with a blank status |
| 11 | KRA "Done" | Validated only (any holder). Registered is Not done |
| 12 | Not done | Everything except Done, including blank and Failed |
| 13 | Unknown new statuses in shortcuts | Not done (a safe default; filter panel still finds them by text) |
| 14 | KRA "Failed" (no record vs error) | One bucket, Failed; cannot be told apart from the data |

---

## Capabilities

### New Capabilities
- `kyc/registry-status-filters`: the four registry fields, when they are written, the filter and saved-report behaviour, the New KYC menu shortcuts (done, not done, failed per registry), the default form type and the removal of the CKYC 2.0 list filter.

### Modified Capabilities

<!-- None: no existing spec covers the KYC list filter or registry fields. -->

---

## Impact

- KYC list filter, the **New KYC** menu (two submenus) and the KYC page / form (four new read-only fields).
- CKYC and KRA lookups (they now also update the KYC's fields).
- KYC form types (a default one is created when none exists).
- CKYC 2.0 list column, filter and shortcut link (removed, dark today).
- A one-off backfill document for support.

---

## Benefits

1. Filter and report on CKYC and KRA status across all KYCs in seconds.
2. A saved report per fund ("KRA not validated", "no CKYC record") without engineering help.
3. New registry statuses appear in filters on day one.
4. KYC page shows the registry numbers beside the investor's details.
5. One click from the New KYC menu to "who is not validated at KRA" or "whose CKYC failed", never-looked-up KYCs included.

---

## FAQ

| Question | Answer |
|---|---|
| Who can use this? | Anyone who can use the KYC list filter |
| What happens to existing KYCs? | Blank until their next lookup, or until the one-off script runs |
| Do funds have to set up custom fields? | No; the fields come with the change |
| Can a fund hide or rename them? | Yes, as with any custom field, on the form type screen |
| Why must I use "contains"? | KRA's text includes who holds the record, e.g. "(held by NDML)" |
| Why is a Registered KRA record "Not done"? | Registered means KRA holds the record but has not validated it; only Validated can be relied on, as elsewhere in CapHive |
| Why do Failed KYCs also appear in Not done? | Not done means everything except success, so you can chase them all from one list |
| Do the shortcuts count never-looked-up KYCs? | Yes, in Not done |
| Does this send notifications or change billing? | No |
| Does it change what CKYC / KRA lookups do? | No |

---

## Design Principle for the Next Phase

- Reuse the existing registry custom-field helper and the existing filter registration; add no new tables.
- No status mapping or lists in code: the value is copied, so unknown statuses keep working.
- One place decides "what status to show" per registry; the sync, the script and the page all use it.
- Risk: writing to a KYC from a lookup must not run the KYC's full save (verified lock, reindex); design addresses it.
- Risk: the shortcut buckets must stay one definition in one place, used by the shortcuts and the tests, so a new status is changed once.
