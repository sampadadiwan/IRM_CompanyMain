# KRA Lookup — Phase 1 (fix and harden) — Proposal

> **Audience:** Business team, product, QA, support — non-technical.
> **Companion document:** [Design](design.md)
> **New to this? Start with the [Workflow Journey](#workflow-journey)** — every action, in order, from start to the outcome.

> **Planning phase — no code changes.** This document proposes and explains the change. Do not
> edit application code while writing it; implementation happens later, in the tasks phase.

---

## Why

- The KRA lookup pre-fills an investor's KYC (name, addresses) from the KRA registry, through our vendor Digio.
- Checked against Digio's own API documentation, our lookup sends the **date of birth month-first** (08/16/1985) where Digio expects **day-first** (16/08/1985). Every investor whose birth day and month differ gets "date of birth doesn't match" or "not found" — almost everyone.
- When KRA does answer, the address comes back **without the pincode** and with **codes instead of names** ("FARIDABAD, 006, 101"), so the address never matches and junk can be copied into the KYC.
- The screens around the lookup have dead ends and repeat paid calls: no way to fix a wrong date of birth where the error is shown, a browser refresh or Back calls KRA again, Back + Next on a new KYC creates a **second KYC**, double-clicks send two requests, and a fund user cannot use KRA data on a KYC whose name is already filled.

```mermaid
flowchart LR
    A["Investor DOB 16 Aug 1985"] --> B["We send 08/16/1985"]
    B --> C["KRA reads month 16 or 8 Jan-Dec swap"]
    C --> D["'Date of birth doesn't match'"]
    D --> E["User re-checks a DOB that was right"]
    classDef bad fill:#fdecea,stroke:#c62828,color:#000
    class B,C,D,E bad
```

## What Changes

- KRA lookups send the date of birth the way Digio documents it, so correct details now find the investor's record.
- KRA addresses arrive complete — with pincode and state/country names — and compare cleanly against the KYC.
- KRA error messages say what actually went wrong (wrong date of birth, invalid PAN, PAN not held by this KRA, KRA down) instead of a generic "not found".
- **Date of birth becomes mandatory** on the lookup form whenever KRA is switched on (skipping the lookup still works without it).
- When CKYC is **not** switched on, the KRA result screen becomes the review screen: the user picks, field by field, the KYC's current value or KRA's. No CKYC wording, buttons or columns appear anywhere.
- A failed lookup shows the PAN and date of birth right there, editable. **Try again** only works once something has changed — unless KRA itself was down, or the last answer is old enough (10 minutes for a found record, 6 hours for a failure). Support can force a fresh lookup from the page in debug mode.
- Refreshing or going Back never calls KRA again for the same PAN and date of birth; it shows the answer already received.
- Back then Next on a new KYC updates the KYC already created instead of making a second one.
- Buttons are disabled while a request is running, so a double-click sends one request.
- A fund user can use KRA data on a KYC that already has a name and addresses (they pick which fields). Investors still cannot overwrite details they have filled in.
- Screen tidy-up: one main action per screen, a proper button row and a **Review & use** button on the KRA data page, and **Fetch KRA data** / **Cancel** on the KRA data form.
- **CKYC is unchanged in this phase.** CKYC moves to Phase 2 (CKYC 2.0); this phase documents that plan and what each client needs for it.

### Key concepts

```mermaid
flowchart LR
    KYC["Investor KYC"] -- "PAN + date of birth" --> LK["KRA lookup"]
    LK -- "asks" --> KRA[("KRA registry via Digio")]
    KRA -- "answer" --> ANS["KRA answer (stored)"]
    ANS -- "status Validated?" --> RV["Field review"]
    RV -- "Use selected" --> KYC
    ANS -. "same PAN + DOB" .-> RU["Shown again, no new call"]
```

| Concept | What it means for you | Example |
|---|---|---|
| KRA | The registry that holds an investor's existing KYC, run by agencies like CVL | Rahul's KYC from his mutual fund account |
| KRA lookup | Asking KRA for the investor's record using PAN + date of birth | PAN ABCDE1234F, DOB 16/08/1985 |
| KRA answer | What KRA sent back, kept against the KYC | Name, two addresses, email, phone, status |
| Validated | The only KRA status whose details may be used | Status "Validated", code 007 |
| Field review | A table: for each field, keep the KYC's value or take KRA's | Name: keep "Rahul Mehta" or take "RAHUL K MEHTA" |
| Try again | Asking KRA once more for the same KYC | After fixing the DOB to 16/08/1985 |
| Continue without KRA data | Going to the full KYC form and typing details by hand | When the investor has no KRA record |

**Validated**
- What: KRA's own status meaning the record is verified and usable.
- Why: other statuses (On Hold, Rejected, Under Process) mean KRA itself does not stand behind the data.
- Not covered: we do not help the investor fix a non-Validated status — they do that with their KRA.
- Example: "KRA has a record for PAN ABCDE1234F, but its status is On Hold, code 003."

**Try again rule**
- What: Try again with an unchanged PAN and date of birth is refused when the last answer was caused by those inputs.
- Why: each lookup is a paid call, and the same inputs give the same answer.
- Allowed anyway when: KRA was down last time, or the last answer is old enough — 6 hours for a failure (the investor may have fixed their record since), 10 minutes for a found record.
- Support override: a **Force re-fetch** button, shown only to support users when the page is opened with `debug=true`, always asks KRA.
- Example: "Not found" at 10:00 → Try again is greyed until the DOB or PAN is changed.

### Flow Diagram

Before — the KRA lookup today (KRA on, CKYC off):

```mermaid
flowchart TD
    A["Lookup form: PAN, DOB optional"] --> B["KRA asked - DOB sent month-first"]
    B --> C{"Found?"}
    C -- "no (most investors)" --> D["Error + Re-fetch with SAME details"]
    D --> B
    C -- "yes" --> E["Full KRA dump + Select KRA Data"]
    E --> F{"Name already filled?"}
    F -- "yes" --> G["Select greyed out - dead end"]
    F -- "no" --> H["Everything copied, incl. 'FARIDABAD, 006, 101'"]
    A -. "Back + Next" .-> X["Second KYC created"]
    classDef bad fill:#fdecea,stroke:#c62828,color:#000
    class B,D,G,H,X bad
```

After — the KRA lookup in Phase 1:

```mermaid
flowchart TD
    A["Lookup form: PAN + DOB required"] --> B["KRA asked - DOB day-first"]
    B --> C{"Answer"}
    C -- "Validated" --> E["Field review: keep current or take KRA"]
    E --> H["Use selected - only picked fields change"]
    C -- "not found / DOB mismatch" --> D["Message + editable PAN and DOB"]
    D -- "something changed" --> B
    C -- "KRA down" --> K["Try again allowed"]
    K --> B
    C -- "On Hold / Rejected" --> R["Status explained - continue without"]
    A -. "Back + Next" .-> Y["Same KYC updated"]
    classDef new fill:#d4edda,stroke:#2e7d32,color:#000
    class B,E,H,D,K,Y new
```

---

## Workflow Journey

### Who is involved

| Person | Role | What they do in the journey |
|---|---|---|
| Meera | Fund operations user (KYC access) | Creates Rahul's KYC, runs the KRA lookup, picks fields |
| Rahul | Investor | Fills his own KYC from the emailed link (same lookup screens) |
| Arjun | Platform admin | Switches KRA on for the fund manager |

### The journey on one page

```mermaid
flowchart TD
    subgraph P0["Before you start (exists today)"]
        Z1["KRA switched on for the fund manager"]
        Z2["Digio account has KRA credentials"]
    end
    subgraph PB["Part B - every time a KYC is filled"]
        B1["B1 New KYC - Individual"] --> B2["B2 Enter PAN + DOB, Next"]
        B2 --> B3{"B3 KRA answer"}
        B3 -- "Validated" --> B4["B4 Pick fields, Use selected"]
        B3 -- "DOB mismatch / not found" --> B5["B5 Fix DOB or PAN, Try again"]
        B5 --> B3
        B3 -- "KRA down" --> B6["B6 Try again later"]
        B6 --> B3
        B3 -- "On Hold / none" --> B7["B7 Continue without KRA data"]
        B4 --> B8["B8 Complete the KYC form"]
        B7 --> B8
    end
    subgraph PC["Part C - if something changes later"]
        C1["C1 KYC page > Review KRA data"] --> C2["C2 Re-fetch or Review & use"]
        C2 --> B4
    end
    P0 --> B1
    B8 --> C1
    classDef once fill:#e3f2fd,stroke:#1565c0,color:#000
    classDef every fill:#d4edda,stroke:#2e7d32,color:#000
    classDef later fill:#fff3cd,stroke:#b58105,color:#000
    class Z1,Z2 once
    class B1,B2,B3,B4,B5,B6,B7,B8 every
    class C1,C2 later
```

### Before you start

| Needed | Why | Where it comes from |
|---|---|---|
| KRA switched on | Shows the lookup step | Platform admin › entity permissions |
| FI code on the fund manager | Not needed for KRA (only CKYC sends it) | Platform admin › entity settings |
| KRA credentials on our Digio account | Digio asks KRA on our behalf | Digio support (see ckyc_kra_explained.md) |
| Investor's PAN and date of birth | The two lookup keys | The investor |

### Part B — every time

| Step | Who | Where | Action | What the system does | What you see |
|---|---|---|---|---|---|
| B1 | Meera | Stakeholder › KYC › New KYC › Individual | Opens a new KYC | Shows the lookup form | Steps: Details › KRA › Review › Complete KYC |
| B2 | Meera | Lookup form › Next | Enters PAN ABCDE1234F, DOB 16/08/1985 | Checks both, saves the KYC, asks KRA (button disabled while running) | "KRA lookup" screen |
| B2a | Meera | Lookup form › Next | Leaves DOB blank | Refuses before saving | "Date of birth is required for KRA" under the field |
| B3 | — | — | — | KRA answers "Validated" | "KRA record found" + field review |
| B4 | Meera | KRA lookup › Use selected | Keeps her typed name, takes KRA's addresses | Copies only the picked fields; saves KRA email/phone to their KRA fields | Full KYC form, addresses filled |
| B5 | Meera | KRA lookup › Try again | Corrects DOB 16/08/1958 → 16/08/1985 | Updates the KYC's DOB, asks KRA again | Field review |
| B5a | Meera | KRA lookup › Try again | Clicks without changing anything | Nothing sent | Button greyed: "Change the PAN or date of birth to try again" |
| B6 | Meera | KRA lookup › Try again | After "KRA isn't responding" | Asks again with the same details | Answer or the same message |
| B7 | Meera | KRA lookup › Continue without KRA data | Status On Hold | Nothing copied | Full KYC form |
| B8 | Meera | KYC form › Save | Completes the KYC | Normal KYC save | KYC page |

### Part C — if something changes later

| Step | Who | Where | Action | What the system does | What you see |
|---|---|---|---|---|---|
| C1 | Meera | KYC page › menu › Review KRA data | Opens the review | Shows the stored KRA answer | Field review, current values selected |
| C2 | Meera | KRA data page › Re-fetch | Asks KRA again | Same Try again rule | Updated answer |
| C3 | Meera | Field review › Use selected | Takes KRA's new address only | Name untouched | KYC updated |

### What you see

```
+-- New KYC ---------------------------------------------------------------+
| (1) Details  >  (2) KRA  >  (3) Review  >  (4) Complete KYC              |
+--------------------------------------------------------------------------+
| KRA lookup                                                               |
| [ok] KRA record found - status Validated                                 |
|                                                                          |
| Choose each field                                                        |
| Field               | Current KYC         | KRA                          |
| Name                | (o) Rahul Mehta     | ( ) Rahul K Mehta        [!] |
| Permanent address   | ( ) empty           | (o) 12 Lake View, Andheri,   |
|                     |                     |     Mumbai, Maharashtra,     |
|                     |                     |     India - 400053           |
| Correspondence addr | ( ) empty           | (o) same as above            |
| Also saved: KRA Email rahul@example.com, KRA Phone 9820012345            |
|                                                                          |
| > All KRA details (status, date of birth match, KRA agency)              |
|                                                                          |
| [< Back]                      [Continue without KRA data] [Use selected] |
+--------------------------------------------------------------------------+
```

- Address shown = line 1 + line 2 + city + state name + country name + pincode ("12 Lake View, Andheri, Mumbai, Maharashtra, India - 400053").
- Default pick: a filled field keeps the KYC's value; an empty field takes KRA's.

### What goes wrong

```
+-- KRA lookup ------------------------------------------------------------+
| [!] KRA found PAN ABCDE1234F, but the date of birth doesn't match.       |
|     Check it with the investor.  (KRA said: ERR-90013 INVALID DATE OF    |
|     BIRTH / INCORPORATION DATE)                                          |
|                                                                          |
| PAN            [ABCDE1234F ]                                             |
| Date of birth  [16/08/1958 ]                                             |
| [< Back]          [Continue without KRA data]  [Try again] (greyed)      |
+--------------------------------------------------------------------------+
```

- Meera typed 1958 instead of 1985.
- Try again stays greyed until she edits the date; she changes it to 16/08/1985 and Try again becomes active.
- KRA now returns the record and the field review appears.

### Summary: the minimum actions

| # | Action | Who | How often |
|---|---|---|---|
| 1 | Switch KRA on | Arjun | Once per fund manager |
| 2 | Enter PAN + DOB, Next | Meera or Rahul | Every KYC |
| 3 | Pick fields, Use selected (or Continue without) | Meera or Rahul | Every KYC |

---

## User Stories

### US-1: Correct details find the KRA record

**As a** fund operations user, **I want** a correct PAN and date of birth to find the investor in KRA, **so that** I don't retype details KRA already holds.

**Acceptance criteria:**
- DOB 16/08/1985 (day > 12) finds a Validated record.
- DOB 05/03/1990 (day ≤ 12) is sent as 5 March, not 3 May.
- A company KYC sends its date of incorporation in the same day-first form.

### US-2: Complete, readable addresses

**As a** fund operations user, **I want** KRA addresses with pincode and state/country names, **so that** they match the KYC and are safe to copy.

**Acceptance criteria:**
- Address includes address line 3 when KRA returns it, and the pincode.
- State and country show as names ("Maharashtra", "India"), not codes ("006", "101").
- A KRA address that equals the KYC's (ignoring case and punctuation) shows "Match".

### US-3: Pick fields from KRA when CKYC is off

**As a** fund operations user at a fund manager without CKYC, **I want** to choose per field between the KYC and KRA, **so that** I keep what is right and take only what helps.

**Acceptance criteria:**
- The KRA lookup screen shows "Choose each field" with columns Current KYC and KRA only.
- No text, button, step or column mentions CKYC.
- **Use selected** changes only fields where KRA was picked.
- The full KRA details are available under a collapsed "All KRA details".

### US-4: Fix and retry where the error is shown

**As a** fund operations user, **I want** to correct the PAN or date of birth on the error screen, **so that** I don't start over or pay for the same failed lookup.

**Acceptance criteria:**
- PAN and date of birth are editable on the failure screen.
- **Try again** is disabled until one of them changes, after "not found", "date of birth doesn't match", "invalid PAN" or a non-Validated status.
- After "KRA isn't responding", Try again is enabled with unchanged details.
- With unchanged details and a failure older than 6 hours, Try again is enabled.
- A support user opening the page with `debug=true` sees **Force re-fetch**, which always asks KRA; nobody else sees it, and a forced request from anyone else is ignored.
- A corrected value is saved on the KYC before KRA is asked.

### US-5: Safe refresh, Back and double-click

**As a** user, **I want** refresh, Back and double-clicks not to create duplicates or extra paid calls.

**Acceptance criteria:**
- Refreshing the KRA lookup screen shows the stored answer; KRA is not called.
- Back to the lookup form of a new KYC, then Next, updates the same KYC; the investor still has one KYC.
- Next, Try again, Use selected and Re-fetch disable themselves while their request runs.
- A **< Back** button on the KRA lookup screen returns to the lookup form for this KYC.

### US-6: Fund users can use KRA on a filled-in KYC

**As a** fund operations user, **I want** to apply KRA data to a KYC that already has a name and addresses, **so that** I can update it after the investor's KRA record changes.

**Acceptance criteria:**
- The field review is enabled for fund users even when name and addresses are filled.
- For an investor whose name and addresses are filled, the review is shown read-only with "Your name and addresses are already filled in…".
- The KYC page menu shows **Review KRA data** when KRA is on and a KRA answer exists (today only shown when both CKYC and KRA are on).

### US-7: Only Validated data is usable

**As a** compliance-minded fund manager, **I want** only Validated KRA records to pre-fill a KYC.

**Acceptance criteria:**
- Status code 007 (Validated) shows the field review.
- Any other status shows "KRA has a record for PAN …, but its status is <status>, code <code>…" and no field review.

---

## UI Behavior

### Lookup form (New KYC, or the investor's KYC link)

```
+-- Look up KRA -----------------------------------------------------------+
| Investor        [Rahul Mehta              v]                             |
| PAN             [ABCDE1234F]                                             |
| Date of birth*  [16/08/1985]   Required for KRA                          |
|                                                                          |
| [Next ->]   [Continue without KRA]                                       |
+--------------------------------------------------------------------------+
```

**Behavior notes:**
- The skip button names only the registries switched on ("Continue without KRA" when CKYC is off).
- Date of birth is required when KRA is on and a PAN is entered; "Continue without KRA" skips the check.
- Next disables itself and shows a spinner while saving and asking KRA.

### KRA lookup screen

- Success, CKYC off: field review (mockup in [What you see](#what-you-see)).
- Success, CKYC on: unchanged from today (continue to CKYC; comparison happens on the review screen).
- Failure: message, editable PAN and DOB, Try again by the rule above (mockup in [What goes wrong](#what-goes-wrong)).
- DOB missing (older KYCs): the same editable form, so the DOB can be added here.
- Buttons, left to right: **< Back** (link), **Continue without KRA data** (secondary), one primary action (**Use selected** or **Try again**).

### KRA data page (KYC page › View KRA data)

```
+-- KRA Data: Rahul K Mehta -----------------------------------------------+
| PAN ABCDE1234F [Match]   DOB 16/08/1985 [Match]   Status Validated       |
| Permanent address  12 Lake View, Andheri, Mumbai, Maharashtra,           |
|                    India - 400053 [No Match]                             |
| ...                                                                      |
| [< Back to KYC]          [Delete] [Edit] [Re-fetch] [Review & use]       |
+--------------------------------------------------------------------------+
```

**Behavior notes:**
- All buttons sit on one row; **Review & use** opens the field review.
- Re-fetch follows the Try again rule: inside the window it shows the stored answer with the reason (also in its tooltip) instead of asking KRA again.

### KRA data form (KYC page › Fetch KRA Data / Edit)

- Submit button reads **Fetch KRA data** (it asks KRA; it is not a plain save).
- **Cancel** returns to the KYC page.
- Date of birth marked required; errors shown under each field, like the lookup form.

---

## What This Feature Does NOT Cover

| Excluded | Covered In |
|---|---|
| CKYC (search, OTP, download) and its move to CKYC 2.0 | Phase 2 |
| FaceAuth / physical consent for CKYC | Phase 2 or later |
| Uploading or modifying records in KRA | Not planned |
| Helping the investor fix a non-Validated KRA status | Investor, with their KRA |
| KRA images and documents | Not planned (data only) |
| Bulk KRA lookups from imports | Not planned |

---

## Validation Rules

| Field | Rule | Default |
|---|---|---|
| PAN | 5 letters, 4 digits, 1 letter; spaces removed, upper-cased | — |
| Date of birth / incorporation | Required when KRA is on and a PAN is given; not in the future | Blank |
| Try again / Re-fetch | Refused if PAN and DOB unchanged, KRA was not down, and the answer is < 10 min old (found) or < 6 h old (failure) | — |
| Force re-fetch | Support users only, page opened with `debug=true` | Hidden |
| Use selected | Fund users always; investors only when name and addresses are empty | Keep current value for filled fields |

---

## Behavior Rules

| Scenario | What User Sees |
|---|---|
| Validated record | Field review (CKYC off) or "Continue to CKYC" (CKYC on) |
| PAN not in KRA | "No KRA record was found for PAN … with this date of birth…" + editable fields |
| DOB wrong | "KRA found PAN …, but the date of birth doesn't match…" |
| PAN format rejected by KRA | "KRA says PAN … isn't a valid PAN. Check it with the investor." |
| PAN held by another KRA without fetch rights | "KRA couldn't share this PAN's record…" + continue without |
| Status On Hold / Rejected / Under Process | Status and code explained, no field review |
| KRA down / timeout | "The KRA registry isn't responding right now…" + Try again enabled |
| Refresh or Back on the KRA screen | Stored answer shown, no new call |
| Back + Next on a new KYC | Same KYC updated, no duplicate; the form says "You started a KYC for this investor at …; Next continues it" with "Start a separate KYC instead" |
| Double-click on any action | One request |
| Verified KYC | Review shown read-only, "This KYC is verified…" (unchanged) |

---

## Resolved Design Decisions

| # | Decision | Resolution |
|---|---|---|
| 1 | Which KRA statuses may pre-fill? | Only Validated (code 007) |
| 2 | Is date of birth mandatory? | Yes when KRA is on and a PAN is given |
| 3 | Re-fetch with unchanged details? | Refused unless KRA was down, or the answer is older than 10 min (found) / 6 h (failure); support can force it in debug mode |
| 4 | Fund user on a filled-in KYC? | Allowed through field review; investors still locked |
| 5 | CKYC off — what does the KRA screen show? | Field review; no CKYC panel or wording |
| 6 | Where to remember a new KYC for Back + Next? | The user's browser session — no database change |
| 7 | CKYC in this phase? | Untouched; Phase 2 = CKYC 2.0, plan documented |
| 8 | KRA endpoint name | `download_pan` only: `get_pan_details` now answers "API discontinued". Staging uses live Digio for KRA |

---

## Capabilities

### New Capabilities

- `kyc/kra-lookup`: looking up an investor's KRA record from a KYC — request format, reading the answer, which statuses are usable, error messages, retry and reuse rules, and the lookup and review screens (including duplicate and double-submit protection).

### Modified Capabilities

<!-- None: no existing spec covers CKYC/KRA. -->

---

## Impact

- The KYC lookup screens: lookup form, KRA lookup screen, review screen, KRA data page and form.
- The KYC page's action menu (Review KRA data link).
- The connection to Digio for KRA (request and answer handling only; same account and credentials).
- The CKYC/KRA explainer document (Phase 2 plan, per-client checklist, staff override rule).
- No database changes, no data migration, no new settings.

---

## Benefits

1. Investors with correct details are found in KRA — today most are not.
2. Addresses are complete and readable, so fewer manual corrections.
3. Errors say what to fix, and the fix happens on the same screen.
4. No duplicate KYCs or repeat paid lookups from Back, refresh or double-clicks.
5. Fund users can refresh a KYC from KRA without wiping their own edits.

---

## FAQ

| Question | Answer |
|---|---|
| Who can run a KRA lookup? | Same as today: fund users with KYC access, and the investor through their KYC link |
| Does this change billing? | It reduces paid lookups: no repeats on refresh, Back, double-click or unchanged retries |
| What happens to KRA answers already stored? | Kept; addresses read the same way on old and new answers |
| Do investors need to do anything? | No; their lookup screens get the same fixes |
| Is CKYC affected? | No. CKYC keeps working as today until Phase 2 |
| Is the date of birth now required for every KYC? | Only for a KRA lookup; "Continue without KRA" still works without it |
| What if Digio changes the KRA endpoint? | It already did: `get_pan_details` is discontinued, so we call the documented `download_pan` — see [design](design.md) D8 |

---

## Design Principle for the Next Phase

- Reuse the existing pieces: the "Choose each field" table, the lookup form's validation, the stored KRA answer row and its history, and the session pattern already used for "Continue without".
- Risk: the Try again rule — keep it one small decision on the stored answer (inputs changed? last outcome? age?), not a new state machine.
- Risk: the duplicate-KYC fix — a token in the session, no new table or column.
- Risk: double-submit — one small reusable button controller, not per-screen scripts.
- Keep CKYC code paths untouched; CKYC-on screens behave exactly as today.
