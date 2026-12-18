# CKYC / KRA data form fixes — Manual QA Checklist

> **Audience:** Testers running the feature by hand on a deployed build. No code knowledge needed.
> **Companion documents:** [Proposal](proposal.md) · [Design](design.md)

> **How to use:** work top to bottom. Tick ☐ → ☑ and write Pass or Fail for each row. Row IDs match the design's worked examples (H/E/X) and UI journey (J).

**ID legend:** **H** = Happy path · **E** = Edge case · **X** = Error case · **J** = UI journey step · **R** = Role sweep · **C** = Cross-cutting check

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
| Environment | Staging, on a fund with CKYC and KRA turned on and connected |
| Accounts | A fund employee with KYC access; a KYC approver; an investor login for one of the KYCs |
| Second entity | A fund employee of a different fund manager |
| Seed data | A **Non Individual** KYC with a real company PAN whose CKYC record you know, and a wrong date of incorporation. An **Individual** KYC with a PAN, date of birth and mobile |
| Check the KYC type first | A KYC saved as Individual gets the OTP form even if its name sounds like a company |
| Background work | None |

---

## Happy Path

| ☐ | ID | What to check | Preconditions | Steps | Expected result | Pass / Fail | Notes |
|---|---|---|---|---|---|---|---|
| ☐ | H1 | Company date corrected | Company KYC, wrong date, unverified, CKYC failed | 1. Click Re-fetch CKYC Data 2. Enter the right date 3. Click Save & fetch CKYC 4. Open the KYC page | "CKYC Data found for PAN: …"; the KYC page shows the right date | | |
| ☐ | H2 | KRA date of birth corrected | Individual KYC, wrong date of birth, unverified, KRA failed | 1. Click Re-fetch KRA Data 2. Enter the right date 3. Click Fetch KRA data 4. Open the KYC page | KRA is asked again; the KYC page shows the right date of birth | | |
| ☐ | H3 | Person's CKYC form | Individual KYC with CKYC data | 1. Open the CKYC data 2. Click Edit 3. Hover the ⓘ beside the button | No blue box. Button "Save & send OTP". Tooltip: "Saving fetches the CKYC record again (a new OTP is sent to the mobile). Changing the PAN or mobile clears the data fetched earlier." | | |
| ☐ | H4 | KRA form | Individual KYC with KRA data | 1. Open the KRA data 2. Click Edit 3. Hover the ⓘ beside the button | No blue box. Button "Fetch KRA data". Tooltip: "Saving fetches the KRA record again. Changing the PAN or date of birth clears the data fetched earlier." | | |
| ☐ | H5 | Company's CKYC form | Company KYC, CKYC failed | 1. Click Re-fetch CKYC Data 2. Hover the ⓘ | PAN and Date of incorporation, no mobile field. Button "Save & fetch CKYC". Tooltip: "Saving fetches the CKYC record again, checked against the date of incorporation (no OTP is sent). Changing the PAN or date of incorporation clears the data fetched earlier." | | |
| ☐ | H6 | New CKYC Data for a company | Company KYC with the right date and no CKYC data | 1. KYC page › Kyc Data tab › New CKYC Data 2. Enter the PAN 3. Click Save & fetch CKYC | The date was already filled in from the KYC; the record downloads | | |

## Edge Cases

| ☐ | ID | What to check | Preconditions | Steps | Expected result | Pass / Fail | Notes |
|---|---|---|---|---|---|---|---|
| ☐ | E1 | Correction survives | H1 done | 1. From the KYC, run Fetch CKYC Data again | It downloads again with no date error | | |
| ☐ | E2 | Data for another PAN | KYC that has KRA data for a PAN other than its own | 1. Edit that KRA data 2. Change the date 3. Submit 4. Open the KYC page | The KYC's date of birth is unchanged | | |
| ☐ | E3 | Lookup with unchanged values, verified | Verified KYC | Ask a developer to post the lookup form with the KYC's own PAN and date | Not refused | | |
| ☐ | E4 | Re-fetch with nothing changed, verified | Verified Individual KYC with KRA data | 1. Edit the KRA data 2. Change nothing 3. Click Fetch KRA data | KRA answers as usual (a recent answer may be shown again) | | |
| ☐ | E5 | Mobile only, verified | Verified Individual KYC with CKYC data | 1. Edit the CKYC data 2. Change only the mobile 3. Click Save & send OTP | The OTP goes to the new mobile | | |
| ☐ | E6 | Locked fields | Verified company KYC with CKYC data | 1. Open the CKYC data 2. Click Edit | PAN and date can't be typed in. Message: "This KYC is verified, so its PAN and date of incorporation can't be changed. The KYC has to be marked unverified first." | | |
| ☐ | E7 | Re-fetch tooltip | Company KYC, CKYC failed | 1. Open the review page 2. Hover Re-fetch CKYC Data | "Check the PAN and date of incorporation and fetch CKYC again" | | |

## Error Cases

| ☐ | ID | What to check | Preconditions | Steps | Expected result (message, who is alerted) | Pass / Fail | Notes |
|---|---|---|---|---|---|---|---|
| ☐ | X1 | PAN change, verified | Verified Individual KYC with CKYC data | Ask a developer to submit the CKYC form with another PAN (the field is read-only on screen) | "This KYC is verified, so its PAN can't be changed. The KYC has to be marked unverified first." No OTP received; PAN unchanged | | |
| ☐ | X2 | Date change, verified company | Verified company KYC with a downloaded record | Ask a developer to submit the CKYC form with another date | "This KYC is verified, so its PAN and date of incorporation can't be changed. The KYC has to be marked unverified first." The downloaded record is still there | | |
| ☐ | X3 | Date change, verified KRA | Verified Individual KYC with KRA data | Ask a developer to submit the KRA form with another date of birth | "This KYC is verified, so its PAN and date of birth can't be changed. The KYC has to be marked unverified first." | | |
| ☐ | X4 | New data with another date, verified | Verified company KYC, no CKYC data | Ask a developer to submit New CKYC Data with another date | Refused with the verified message; no CKYC data appears on the KYC | | |
| ☐ | X5 | Investor, verified | Investor login, own KYC verified | Ask a developer to submit the data form with another PAN as the investor | Refused; PAN unchanged | | |
| ☐ | X6 | Direct PAN change through the lookup | Verified KYC | Ask a developer to post the lookup form with another PAN | Refused with the verified message; PAN unchanged | | |
| ☐ | X7 | Direct date change through the lookup | Verified KYC | Ask a developer to post the lookup form with another date | Refused with the verified message; date unchanged | | |
| ☐ | X8 | Date cleared | Company KYC with CKYC data | 1. Edit the CKYC data 2. Clear the date 3. Submit (ask a developer if the browser blocks an empty required field) | "Date of incorporation is required: CKYC checks it against the company's record." | | |
| ☐ | X9 | Wrong again | Company KYC, CKYC failed | 1. Click Re-fetch CKYC Data 2. Enter another wrong date 3. Click Save & fetch CKYC | The same form again, with "The date of incorporation doesn't match CKYC's record for PAN … Check it against the company's documents, correct it and try again." | | |
| ☐ | X10 | Future date | Individual KYC with KRA data, unverified | 1. Edit the KRA data 2. Enter tomorrow's date 3. Click Fetch KRA data | "Date of birth can't be in the future" | | |

---

## UI Journeys

| ☐ | ID | Screen | Do | Expect to see | Pass / Fail | Notes |
|---|---|---|---|---|---|---|
| ☐ | J1.1 | CKYC Data (company) | Open it from Re-fetch CKYC Data | (1) Date of incorporation, pre-filled with the date last used | | |
| ☐ | J1.2 | CKYC Data (company) | Hover the ⓘ, then click Save & fetch CKYC | (2) The explanation; then a busy button | | |
| ☐ | J1.3 | Review page | Wait for the page | (3) "CKYC Data found for PAN: …" | | |

---

## Role Sweep

✓ = allowed and works, ✗ = correctly blocked, ! = wrong.

| ID | Screen / action | Fund employee | Investor (own KYC) | Email link (not yet submitted) | Other-entity user |
|---|---|---|---|---|---|
| R1 | Correct the date, unverified KYC | ✓ | ✓ | ✓ | ✗ |
| R2 | Change the PAN, verified KYC | ✗ | ✗ | ✗ | ✗ |
| R3 | Change the date, verified KYC | ✗ | ✗ | ✗ | ✗ |
| R4 | Re-fetch with nothing changed, verified KYC | ✓ | ✓ | ✗ (a verified KYC is read-only from the link) | ✗ |

---

## Cross-cutting Checks

| ☐ | ID | Check | Expected | Pass / Fail | Notes |
|---|---|---|---|---|---|
| ☐ | C1 | Emails / alerts | N/A — this change sends none | | |
| ☐ | C2 | Dates on changed screens | The KYC page shows a corrected date in the usual format (e.g. `24/03/1987`) | | |
| ☐ | C3 | Narrow / mobile width | Submit button and its ⓘ stay on screen; the ⓘ opens on tap | | |
| ☐ | C4 | Tenant isolation | The other-entity user can't open the data form, even with a direct URL | | |
| ☐ | C5 | Regression on modified screens | An individual's CKYC with OTP, and a KRA fetch, still complete end to end | | |
| ☐ | C6 | Empty states | N/A — no new lists or panels | | |
| ☐ | C7 | Looks like the rest of CapHive | The ⓘ matches the ⓘ beside the PAN label | | |
| ☐ | C8 | Direct link without the role | A verified KYC's PAN and date can't be changed by pasting a URL or using the API | | |
| ☐ | C9 | Support signed in as a client | Support is refused a PAN or date change on a verified KYC too | | |
| ☐ | C10 | Maker can't approve their own change | N/A — no money or payout details change | | |
| ☐ | C11 | Names with HTML | A KYC named `<b>Test</b>` shows the tags as text on the data form | | |
| ☐ | C12 | Security events | N/A — no new privileged action | | |

---

## Sign-off

| Tester | Build / commit | Environment | Date | Result | Open defects |
|---|---|---|---|---|---|
| | | | | | |
