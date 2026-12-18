# CKYC / KRA data form fixes — Proposal

> **Audience:** Business team, product, QA, support — non-technical.
> **Companion document:** [Design](design.md)
> **New to this? Start with the [Workflow Journey](#workflow-journey)** — every action, in order, from start to the outcome.

> **Planning phase — no code changes.** This document proposes and explains the change.

---

## Why

- A blue box above the CKYC fields takes up space to say "Saving fetches the CKYC record again (a new OTP is sent to the mobile)". It belongs in a small ⓘ beside the Save button.
- When a **company's** CKYC fails on a mistyped date of incorporation, "Re-fetch CKYC Data" opens the **individual's** form: PAN and mobile. There is no field for the date that is wrong.
- A date corrected on this form is not saved to the KYC. The next lookup copies the old date back, and the record that was just downloaded is cleared. KRA has this problem today with the date of birth.
- A **verified** KYC's PAN can be changed through this form today, although the KYC page itself refuses that. The KYC stays marked verified.

## What Changes

- The blue box goes. The same words move into an ⓘ tooltip beside the submit button, on both the CKYC and the KRA form.
- The CKYC submit button says what it does: **Save & send OTP** for a person, **Save & fetch CKYC** for a company.
- A company's CKYC form asks for **PAN + date of incorporation**, with no mobile and no mention of an OTP. This applies to Re-fetch / Edit and to "New CKYC Data".
- A date corrected on the form (date of incorporation for CKYC, date of birth or incorporation for KRA) is saved to the KYC, the way a corrected PAN already is.
- On a **verified** KYC, neither this form nor the lookup form can change the PAN or the date. The KYC has to be marked unverified first.

### Key concepts

```mermaid
flowchart TB
    K["KYC<br/>the investor's details in CapHive"]
    D["CKYC / KRA data<br/>what we ask the registry with,<br/>and what it answered"]
    F["Data form<br/>where the question is corrected"]
    V["Verified<br/>the fund has signed off the KYC"]
    K -- "PAN and date are copied in" --> D
    F -- "corrects" --> D
    F -- "corrected PAN and date go back" --> K
    V -- "locks PAN and date" --> K
```

| Concept | What it means for you | Example |
|---|---|---|
| KYC | The investor's record in CapHive | Kumar Traders Pvt Ltd |
| CKYC / KRA data | One lookup's inputs and the registry's answer | PAN AAACK1234F, incorporated 24/03/1987 |
| Data form | The page behind Re-fetch, Edit and New CKYC/KRA Data | "CKYC Data" with a Save button |
| Company KYC | A non-individual KYC (company, LLP, trust, fund) | Kumar Traders Pvt Ltd |
| Verified | The fund has approved the KYC's details | Green "Verified" on the KYC page |

- **How CKYC checks who is asking**
  - A person: an OTP to their registered mobile.
  - A company: its date of incorporation. No OTP exists for a company.
  - Example: Kumar Traders is downloaded with PAN AAACK1234F + 24/03/1987.
- **What verified locks here**
  - PAN, and the date of birth or incorporation.
  - It does not stop re-fetching with the same PAN and date, or correcting a person's mobile for an OTP.

### Flow Diagram

**Before:** a company with a mistyped date of incorporation goes round in a loop.

```mermaid
flowchart TD
    A["Company CKYC fails:<br/>date of incorporation doesn't match"] --> B["Click Re-fetch CKYC Data"]
    B --> C["Form asks for PAN and mobile"]
    C --> D["Click Save"]
    D --> E["CKYC asked again<br/>with the same wrong date"]
    E --> A
    classDef manual fill:#fdecea,stroke:#c62828,color:#000
    class C,E manual
```

**After:** the date is corrected once, in place, and kept.

```mermaid
flowchart TD
    A["Company CKYC fails:<br/>date of incorporation doesn't match"] --> B["Click Re-fetch CKYC Data"]
    B --> C["Form asks for PAN and<br/>date of incorporation"]
    C --> V{"KYC verified<br/>and value changed?"}
    V -- "yes" --> R["Refused: mark the<br/>KYC unverified first"]
    V -- "no" --> D["Click Save & fetch CKYC"]
    D --> K["Date saved on the KYC too"]
    K --> E["Record downloaded"]
    classDef new fill:#d4edda,stroke:#2e7d32,color:#000
    class C,V,R,K new
```

---

## Workflow Journey

### Who is involved

| Person | Role | What they do in the journey |
|---|---|---|
| Meera | Fund employee with KYC access | Fixes the date and fetches CKYC |
| Arjun | Fund employee with KYC approval | Marks a verified KYC unverified when a PAN or date must change |

### The journey on one page

```mermaid
flowchart TD
    subgraph P0["Before you start (exists today)"]
        Z1["Company KYC with PAN and<br/>a mistyped date of incorporation"]
    end
    subgraph PB["Part A — every time a date is wrong"]
        B1["A1 Meera runs CKYC"] --> B2{"A2 Date matches?"}
        B2 -- "no" --> B3["A3 Meera clicks<br/>Re-fetch CKYC Data"]
        B3 --> B4["A4 Corrects the date,<br/>clicks Save & fetch CKYC"]
        B4 --> B2
        B2 -- "yes" --> B5["A5 Record downloaded,<br/>KYC has the right date"]
    end
    subgraph PC["Part B — if the KYC is already verified"]
        C1["B1 Arjun marks<br/>the KYC unverified"] --> C2["B2 Meera repeats A3 to A5"]
        C2 --> C3["B3 Arjun verifies<br/>the KYC again"]
    end
    Z1 --> B1
    B3 -- "KYC is verified" --> C1
    classDef every fill:#d4edda,stroke:#2e7d32,color:#000
    classDef later fill:#e3f2fd,stroke:#1565c0,color:#000
    class B1,B2,B3,B4,B5 every
    class C1,C2,C3 later
```

### Before you start

| Needed | Why | Where it comes from |
|---|---|---|
| CKYC turned on for the fund | The lookup calls CERSAI | Already set up by CapHive |
| A company KYC with a PAN | What is searched | KYCs › New KYC › Non Individual |

### Part A — every time a date is wrong

| Step | Who | Where | Action | What the system does | What you see |
|---|---|---|---|---|---|
| A1 | Meera | KYC › lookup | Runs CKYC | Searches by PAN, downloads with the date | — |
| A2 | — | Review page | — | CERSAI refuses the date | "The date of incorporation doesn't match CKYC's record for PAN AAACK1234F. Check it against the company's documents, correct it and try again." |
| A3 | Meera | Review page › Re-fetch CKYC Data | Clicks | Opens the company form | PAN + Date of incorporation |
| A4 | Meera | CKYC Data › Save & fetch CKYC | Changes 14/03 to 24/03, clicks | Saves the date on the KYC and the lookup, asks CERSAI again | Busy button |
| A5 | — | Review page | — | Downloads the record | "CKYC Data found for PAN: AAACK1234F" |

### Part B — if the KYC is already verified

| Step | Who | Where | Action | What the system does | What you see |
|---|---|---|---|---|---|
| B1 | Arjun | KYC page › Unverify | Marks unverified | Unlocks the PAN and date | KYC shows unverified |
| B2 | Meera | As A3 to A5 | Corrects and fetches | As Part A | As Part A |
| B3 | Arjun | KYC page › Verify | Verifies again | Locks the PAN and date again | KYC shows verified |

### What you see

```
+--------------------------------------------+
|  CKYC Data                                 |
|                                            |
|  Investor kyc                              |
|  [ Kumar Traders Pvt Ltd                 ] |
|                                            |
|  PAN (i)                                   |
|  [ AAACK1234F                            ] |
|                                            |
|  Date of incorporation * (i)               |
|  [ 24/03/1987                            ] |
|  Required for CKYC. No OTP is needed.      |
|                                            |
|  [ Save & fetch CKYC ]  (i)                |
+--------------------------------------------+
```

### What goes wrong

- Meera opens the same form for a KYC that Arjun has already verified.
- PAN and Date of incorporation are read-only, with: "This KYC is verified, so its PAN and date of incorporation can't be changed. The KYC has to be marked unverified first."
- She asks Arjun to unverify it (B1), then corrects the date.

### Summary: the minimum actions

| # | Action | Who | How often |
|---|---|---|---|
| 1 | Click Re-fetch CKYC Data | Meera | Per wrong date |
| 2 | Correct the date, click Save & fetch CKYC | Meera | Per wrong date |
| 3 | Unverify, then verify again | Arjun | Only if the KYC was verified |

---

## User Stories

### US-1: Less noise on the data form

**As a** fund user or investor,
**I want** the explanation of what Save does beside the Save button,
**So that** the form starts with its fields.

**Acceptance criteria:**
- No blue box on the CKYC or KRA data form.
- An ⓘ beside the submit button shows the explanation on hover, focus or tap.
- A person's CKYC button reads "Save & send OTP".

### US-2: Fix a company's date of incorporation

**As a** fund user,
**I want** the company's CKYC form to ask for the date of incorporation,
**So that** I can fix a typo and get the record.

**Acceptance criteria:**
- Re-fetch, Edit and New CKYC Data show PAN + Date of incorporation and no mobile.
- The date is pre-filled from the KYC.
- The button reads "Save & fetch CKYC" and no text mentions an OTP being sent.
- After a successful save the KYC shows the corrected date.

### US-3: A corrected date stays corrected

**As a** fund user,
**I want** the date I correct to be the KYC's date,
**So that** the next lookup doesn't bring the typo back.

**Acceptance criteria:**
- Correcting a KRA date of birth from 16/08/1958 to 16/08/1985 changes the KYC's date of birth.
- Running the lookup again afterwards uses 16/08/1985.

### US-4: A verified KYC keeps its PAN and date

**As a** fund that has verified a KYC,
**I want** its PAN and date of birth or incorporation locked,
**So that** what was verified is what stays on record.

**Acceptance criteria:**
- The data form shows both read-only on a verified KYC, with the reason.
- A changed value is refused on the server too, including a direct or API request, and nothing is saved or sent to the registry.
- This applies to fund users, the investor and support alike.

---

## UI Behavior

### CKYC Data form — person

```
BEFORE                                  AFTER
+-----------------------------+         +-----------------------------+
| Investor kyc [Rahul Mehta ] |         | Investor kyc [Rahul Mehta ] |
| +-------------------------+ |         |                             |
| | (i) Saving fetches the  | |         | PAN (i)     [ABCDE1234F   ] |
| | CKYC record again ...   | |         | Mobile (i)  [+91 9820012345]|
| +-------------------------+ |         |                             |
| PAN (i)     [ABCDE1234F   ] |         | [ Save & send OTP ]  (i)    |
| Mobile (i)  [+91 9820012345]|         +-----------------------------+
| [ Save ]                    |
+-----------------------------+
```

**Behavior notes:**
- The ⓘ beside the button appears when editing existing data, as the blue box did. A new record has none.
- The text behind the ⓘ:

| Form | Tooltip text |
|---|---|
| CKYC, person | Saving fetches the CKYC record again (a new OTP is sent to the mobile). Changing the PAN or mobile clears the data fetched earlier. |
| CKYC, company | Saving fetches the CKYC record again, checked against the date of incorporation (no OTP is sent). Changing the PAN or date of incorporation clears the data fetched earlier. |
| KRA, person | Saving fetches the KRA record again. Changing the PAN or date of birth clears the data fetched earlier. |
| KRA, company | Saving fetches the KRA record again. Changing the PAN or date of incorporation clears the data fetched earlier. |

### Review page — Re-fetch button tooltip

| Lookup | Tooltip |
|---|---|
| CKYC, person | Check the PAN and mobile and fetch CKYC again |
| CKYC, company | Check the PAN and date of incorporation and fetch CKYC again |
| KRA, person | Check the PAN and date of birth and fetch KRA again |
| KRA, company | Check the PAN and date of incorporation and fetch KRA again |

---

## What This Feature Does NOT Cover

| Excluded | Covered In |
|---|---|
| Other fields of a verified KYC (name, addresses, bank details) that the lookup endpoint accepts on a direct request | Not in this change; needs its own decision |
| PANs already changed on verified KYCs in the past | Not in this change; no data is touched |
| Re-running PAN verification after a PAN or date is corrected | Unchanged |
| CKYC 2.0's consent and OTP flow (not live) | CKYC 2.0 changes |
| The OTP entry page and the record chooser | Unchanged |

---

## Validation Rules

| Field | Rule | Default |
|---|---|---|
| Date of incorporation (company CKYC form) | Required: "Date of incorporation is required: CKYC checks it against the company's record." | The KYC's date |
| Date of birth / incorporation (CKYC or KRA form) | Not in the future: "Date of birth can't be in the future" / "Date of incorporation can't be in the future" | The saved date |
| Mobile (company CKYC form) | Not shown, not required | — |
| PAN and date, verified KYC | Can't change: "This KYC is verified, so its PAN and date of birth can't be changed. The KYC has to be marked unverified first." | Read-only |

- The verified message names the fields the form has: "its PAN" (person's CKYC), "its PAN and date of birth" (person's KRA), "its PAN and date of incorporation" (company).

---

## Behavior Rules

| Scenario | What User Sees |
|---|---|
| Company CKYC, wrong date, Re-fetch | PAN + Date of incorporation form |
| Company saves the right date | "CKYC Data found for PAN: AAACK1234F" |
| Company saves another wrong date | Same form again, "The date of incorporation doesn't match CKYC's record for PAN AAACK1234F. Check it against the company's documents, correct it and try again." |
| Company save with the date cleared | "Date of incorporation is required: CKYC checks it against the company's record." |
| Verified KYC, PAN or date changed | Refused with the verified message; the registry is not called |
| Verified KYC, saved with nothing changed | Fetches as today |
| Verified KYC, person corrects the mobile only | OTP is sent as today |
| Data row is for a different PAN than the KYC's, date changed | The row's date changes; the KYC's date does not |

---

## Resolved Design Decisions

| # | Decision | Resolution |
|---|---|---|
| 1 | Where does a corrected date live? | On the KYC as well, like the PAN |
| 2 | Verified KYC | PAN and date locked on this form and on the lookup form, for everyone |
| 3 | What does the button say once the box is hidden? | "Save & send OTP" / "Save & fetch CKYC"; KRA keeps "Fetch KRA data" |
| 4 | Does KRA get the icon too? | Yes, it is the same box |

---

## Capabilities

### New Capabilities

- `kyc/registry-data-form`: the form for correcting what CKYC or KRA is asked with — its fields per KYC type, what a correction does to the KYC, and the verified-KYC lock.

### Modified Capabilities

- None. `kyc/kra-lookup` keeps its requirements (the KRA button still reads "Fetch KRA data").

---

## Impact

- CKYC Data and KRA Data edit / new pages.
- The CKYC–KRA review page (one tooltip).
- The KYC lookup form's save, for verified KYCs only.
- One CKYC error message ("correct it on the KYC" becomes "correct it").
- No new registry calls, no database changes, no emails.

---

## Benefits

1. A company's mistyped date of incorporation is fixed in two clicks.
2. A correction is made once and survives the next lookup.
3. A verified KYC's PAN and date can't drift from what was verified.
4. The data form is shorter, and its button says when an SMS will go out.

---

## FAQ

| Question | Answer |
|---|---|
| Who can use this? | Whoever can use these forms today: fund users with KYC access, the investor on their own KYC, the investor from their KYC email link until it is submitted. |
| Could a wrong date be fixed before this? | Yes, by editing the date on the KYC itself and running the lookup again. Not from the page Re-fetch opens. |
| What happens to existing data? | Nothing. There is no migration or backfill. |
| Are more OTPs or paid calls made? | No. A refused change makes none. |
| Does this change notifications? | No. |

---

## Design Principle for the Next Phase

- The verified check has two entry points (data form, lookup form). It must be one rule in one place, called from both.
- The check must run **before** the CKYC/KRA row is saved, because saving a changed PAN or date clears the downloaded record.
