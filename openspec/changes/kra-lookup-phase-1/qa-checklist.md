# KRA Lookup — Phase 1 — Manual QA Checklist

> **Audience:** Testers running the feature by hand on a deployed build. No code knowledge needed.
> **Companion documents:** [Proposal](proposal.md) · [Design](design.md)

> **How to use:** work top to bottom. Tick ☐ → ☑ and write Pass or Fail for each row. For a Fail,
> put the defect link in Notes. Row IDs match the design's worked examples (H/E/X) and UI journeys
> (J), so a failure maps straight to the automated test that should have caught it.

**ID legend:** **H** = Happy path · **E** = Edge case · **X** = Error case · **J** = UI journey
step (J2.3 = journey 2, step 3) · **R** = Role sweep · **C** = Cross-cutting check

---

## Contents

- [Test Setup](#test-setup)
- [Happy Path](#happy-path)
- [Edge Cases](#edge-cases)
- [Error Cases](#error-cases)
- [UI Journeys](#ui-journeys)
- [Role Sweep](#role-sweep)
- [Cross-cutting Checks](#cross-cutting-checks)
- [Sign-off](#sign-off)

---

## Test Setup

| Item | Detail |
|---|---|
| Environment | staging_in |
| Accounts | Meera — fund user with KYC access at "Arka Capital"; Rahul — investor of Arka with his own login; Neha — fund user at "Birch Partners" |
| Second entity | Birch Partners (KRA **and** CKYC on) — for isolation and "CKYC on is unchanged" |
| Entity settings | Arka Capital: KRA on (service provider CDSL), CKYC off, no FI code. Birch Partners: KRA and CKYC on |
| Test PANs | **P1** = a team member's own PAN with their real DOB (day > 12 preferred) → Validated. **P2** = P1 with a wrong year → DOB mismatch. **P3** = a well-formed PAN not in KRA (ask a developer for one) → not found |
| Cost note | Every real KRA lookup is a paid call — reuse P1/P2/P3, don't invent new ones |
| Cases needing a faked KRA | KRA down, On Hold, "request rejected": ask a developer to show these on a dev build with the faked registry (marked *dev build* below) |
| Making an answer "old" | Ask a developer to age the stored KRA answer by 7 hours (for E7) |

---

## Happy Path

| ☐ | ID | What to check | Preconditions | Steps | Expected result | Pass / Fail | Notes |
|---|---|---|---|---|---|---|---|
| ☐ | H1 | Correct details find the record | Meera at Arka | 1. Stakeholder › KYC › New KYC › Individual 2. Choose the investor, PAN P1, real DOB 3. Next | "KRA record found" and a "Choose each field" table | | |
| ☐ | H2 | Address complete and readable | H1 done | 1. Look at the KRA column for Permanent address | Ends with state name, country name and " - <6-digit pincode>"; no "006"/"101" style codes | | |
| ☐ | H3 | Refresh does not ask KRA again | Lookup with P3 just showed "not found" | 1. Press the browser's refresh 2. Ask a developer to check the KRA call count | Same message; one call in total | | |
| ☐ | H4 | Keep name, take addresses | New KYC, name typed "Rahul Mehta", addresses empty | 1. Run H1 2. Leave defaults 3. Use selected | Edit form: name still "Rahul Mehta"; both addresses filled from KRA | | |
| ☐ | H5 | No CKYC wording at Arka | Meera at Arka | 1. Open New KYC › Individual 2. Run a lookup | Steps read Details › KRA › Review › Complete KYC; button reads "Continue without KRA"; no "CKYC" anywhere on these screens | | |
| ☐ | H7 | Support forces a re-fetch | A support user; Arka KYC with a KRA answer fetched a minute ago | 1. Open View KRA data, add `?debug=true` to the address 2. Click Force re-fetch | A fresh lookup runs (new time under Updated) | | |
| ☐ | H6 | Fund user on a filled-in KYC | KYC with name and addresses filled, KRA answer present | 1. KYC page › menu › Review KRA data 2. Pick KRA only for Correspondence address 3. Use selected | Only the correspondence address changes | | |

## Edge Cases

| ☐ | ID | What to check | Preconditions | Steps | Expected result | Pass / Fail | Notes |
|---|---|---|---|---|---|---|---|
| ☐ | E1 | DOB required | Meera at Arka | 1. New KYC 2. PAN P1, DOB blank 3. Next | "Date of birth is required for KRA" under the field; no KYC saved | | |
| ☐ | E2 | Day ≤ 12 DOB | A PAN whose DOB day is ≤ 12 (if available) | 1. Run the lookup | Record found (not "date of birth doesn't match") | | |
| ☐ | E3 | Company KYC | Non-individual KYC with a company PAN and incorporation date (if available) | 1. New KYC › Non-individual 2. Enter PAN and Date of incorporation 3. Next | Lookup runs; label reads "Date of incorporation" | | |
| ☐ | E4 | Back then Next makes no duplicate | Meera at Arka | 1. New KYC, P1, Next 2. Browser Back 3. Next again 4. Open the investor's KYC list | Form says "You started a KYC for this investor at …; Next continues it"; exactly one new KYC for the investor | | |
| ☐ | E5 | Unchanged retry refused | Lookup with P2 just failed | 1. Look at Try again 2. Click it if possible | Try again is greyed with "Change the PAN or date of birth to try again"; no new call | | |
| ☐ | E6 | Retry after KRA down (*dev build*) | Faked KRA timeout | 1. Run lookup 2. Try again without changes | Try again is enabled and asks KRA again | | |
| ☐ | E7 | Failure past its window | P3 "not found" aged 7 h by a developer | 1. Open the KRA step 2. Try again without changes | Try again enabled; KRA asked again | | |
| ☐ | E8 | Fix DOB on the failure screen | Lookup with P2 failed | 1. Change the DOB to the real one 2. Try again | Record found; KYC page shows the corrected DOB | | |
| ☐ | E9 | Double-click Next | Meera at Arka | 1. New KYC, P1 2. Double-click Next | Button shows a spinner and disables; one KYC created | | |
| ☐ | E10 | Old stored answer shows pincode | A KYC with a KRA answer from before this release | 1. KYC page › View KRA data | Addresses include the pincode | | |
| ☐ | E11 | Older KYC without DOB | KYC with no DOB at Arka | 1. Open its KRA step (KYC page › Fetch KRA Data, or via Back) | Empty editable DOB field; no lookup until filled | | |
| ☐ | E12 | CKYC on is unchanged | Neha at Birch | 1. New KYC, P1, mobile, Next | KRA found; "Continue to CKYC" shown as before | | |
| ☐ | E13 | Skip without DOB | Meera at Arka | 1. New KYC, PAN P1, DOB blank 2. Continue without KRA | Full KYC form opens | | |
| ☐ | E14 | Back from the KRA step | H1 done | 1. Click "< Back" | Lookup form for the same KYC with PAN and DOB filled | | |
| ☐ | E15 | Review from the KYC menu | Arka KYC with a KRA answer | 1. KYC page › menu | "Review KRA data" listed; opens the field table | | |
| ☐ | E16 | KRA data form wording | Arka KYC without a KRA answer | 1. KYC page › menu › Fetch KRA Data | Button reads "Fetch KRA data"; a Cancel link returns to the KYC | | |
| ☐ | E18 | Force hidden without debug | Support user | 1. Open View KRA data without `debug=true` | No Force re-fetch button | | |
| ☐ | E20 | Start a separate KYC on purpose | E4 just done | 1. Browser Back 2. Click "Start a separate KYC instead" 3. New PAN + DOB, Next | Form first says "You started a KYC for this investor at …; Next continues it"; afterwards the investor has two KYCs | | |
| ☐ | E17 | Address match badge | KYC permanent address typed exactly as KRA's (punctuation may differ) | 1. View KRA data | Permanent address shows "Match" | | |

## Error Cases

| ☐ | ID | What to check | Preconditions | Steps | Expected result (message, who is alerted) | Pass / Fail | Notes |
|---|---|---|---|---|---|---|---|
| ☐ | X1 | Future DOB | Meera at Arka | 1. DOB = tomorrow 2. Next | "can't be in the future"; nothing saved | | |
| ☐ | X2 | DOB mismatch message | P2 | 1. Run lookup | "KRA found PAN …, but the date of birth doesn't match…" followed by "(KRA said: …)" | | |
| ☐ | X3 | Re-fetch of a found record within 10 min | H1 done a minute ago | 1. KYC page › View KRA data › Re-fetch | "KRA was checked less than 10 minutes ago…"; no new call | | |
| ☐ | X4 | Request rejected (*dev build*) | Faked 400 "REQUEST_VALIDATION_FAILED" | 1. Run lookup | Says KRA rejected the details, with KRA's text in brackets; not "No KRA record was found" | | |
| ☐ | X5 | KRA down (*dev build*) | Faked timeout | 1. Run lookup | "The KRA registry isn't responding right now. Please try again in a few minutes, or continue without it." | | |
| ☐ | X6 | On Hold (*dev build*) | Faked status On Hold 003 | 1. Run lookup | "KRA has a record for PAN …, but its status is On Hold, code 003…"; no field table | | |
| ☐ | X7 | Investor can't overwrite filled details | Rahul's own KYC with name and addresses filled | 1. Rahul opens the KRA review 2. Ask a developer to send the Use selected request directly | Choices and Use selected disabled with "Your name and addresses are already filled in…"; direct request refused with the same message | | |
| ☐ | X9 | Non-support can't force | Meera, answer fetched a minute ago | 1. Open View KRA data with `?debug=true` | No Force re-fetch button; ask a developer to send the forced request as Meera: "KRA was checked less than 10 minutes ago…", no new call | | |
| ☐ | X8 | Token can't reach another firm's KYC (*dev build*) | Session token pointed at a Birch KYC | 1. Meera submits the new-KYC form | A new Arka KYC is created; the Birch KYC is untouched | | |

---

## UI Journeys

Journey 1 — main everyday journey (design *What users see*), Arka, Meera:

| ☐ | ID | Screen | Do | Expect to see | Pass / Fail | Notes |
|---|---|---|---|---|---|---|
| ☐ | J1.1 | New KYC › lookup form | Open it | Steps Details › KRA › Review › Complete KYC; DOB marked required | | |
| ☐ | J1.2 | KRA lookup | Next with P1 | (a) "KRA record found" banner | | |
| ☐ | J1.3 | KRA lookup | Look at the table | (b) Columns Current KYC and KRA only | | |
| ☐ | J1.4 | KRA lookup | Expand "All KRA details" | (c) Full KRA details card | | |
| ☐ | J1.5 | KRA lookup | Use selected | (d) Edit KYC with the picked fields | | |

Journey 2 — KRA data page (card ⑦):

| ☐ | ID | Screen | Do | Expect to see | Pass / Fail | Notes |
|---|---|---|---|---|---|---|
| ☐ | J2.1 | KYC page › View KRA data | Open it | One row: "< Back to KYC" left; Delete, Edit, Re-fetch, Review & use right | | |
| ☐ | J2.2 | KRA data page | Review & use | Field table for this KYC | | |
| ☐ | J2.3 | KRA data page | Edit › change DOB › Fetch KRA data | New lookup with the new DOB | | |

---

## Role Sweep

✓ = allowed and works · ✗ = correctly blocked · ! = wrong

| ID | Screen / action | Fund user (KYC access) | Fund user without KYC access | Investor (own KYC) | Other-entity user |
|---|---|---|---|---|---|
| R1 | Run a KRA lookup | ✓ | ✗ | ✓ | ✗ |
| R2 | Try again / Re-fetch | ✓ (by the rule) | ✗ | ✓ (by the rule) | ✗ |
| R3 | Use selected on an empty KYC | ✓ | ✗ | ✓ | ✗ |
| R4 | Use selected on a filled-in KYC | ✓ | ✗ | ✗ (disabled, refused) | ✗ |
| R5 | Use selected on a verified KYC | ✗ | ✗ | ✗ | ✗ |
| R6 | Open "Review KRA data" | ✓ | ✗ | n/a (no menu) | ✗ |
| R7 | Force re-fetch (debug=true) | ✗ unless support role | ✗ | ✗ | ✗ |

---

## Cross-cutting Checks

| ☐ | ID | Check | Expected | Pass / Fail | Notes |
|---|---|---|---|---|---|
| ☐ | C1 | Emails / alerts | N/A — the feature sends no emails; only the existing "Fetching KRA Data…" toasts appear | | |
| ☐ | C2 | Dates on changed screens | DOB on KRA data page in the user's locale format (e.g. `16/08/1985` for en) | | |
| ☐ | C3 | Narrow / mobile width | KRA lookup and field table usable; buttons wrap, no horizontal scroll | | |
| ☐ | C4 | Tenant isolation | Neha (Birch) pasting an Arka KYC's KRA step or KRA data URL is refused | | |
| ☐ | C5 | Regression on modified screens | Birch (CKYC on): lookup → KRA → Continue to CKYC → OTP → compare works as before | | |
| ☐ | C6 | Empty states | KYC with no KRA answer: menu shows "Fetch KRA Data", not "Review KRA data" | | |
| ☐ | C7 | Looks like the rest of CapHive | Lookup, KRA step, KRA data page and form match design *Screen standards*: one primary button, tooltips for help | | |
| ☐ | C8 | Direct link without the role | Fund user without KYC access pasting the KRA step URL is refused | | |
| ☐ | C9 | Support signed in as a client | N/A — no privileged actions added | | |
| ☐ | C10 | Maker can't approve their own change | N/A — no money or payout fields | | |
| ☐ | C11 | Names with HTML | An investor named `<b>Test</b>` shows the tags as text on the KRA screens | | |
| ☐ | C12 | Security events | N/A — no security events added | | |
| ☐ | C13 | Back button never shows dead buttons | After E4's Back, Next is clickable (not stuck on a spinner) | | |
| ☐ | C14 | Speed | KRA step opens within the KRA call time (≤ ~5 s on a normal answer); a refresh is instant | | |

---

## Sign-off

| Tester | Build / commit | Environment | Date | Result | Open defects |
|---|---|---|---|---|---|
| | | | | | |
