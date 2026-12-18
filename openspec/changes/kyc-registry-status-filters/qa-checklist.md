# KYC registry status filters — Manual QA Checklist

> **Audience:** Testers running the feature by hand on a deployed build. No code knowledge needed.
> **Companion documents:** [Proposal](proposal.md) · [Design](design.md)

> **How to use:** work top to bottom. Tick ☐ → ☑ and write Pass or Fail for each row. For a Fail, put the defect link in Notes. Row IDs match the design's worked examples (H/E/X) and UI journeys (J), so a failure maps straight to the automated test.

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
| Environment | Staging (IN) with CKYC and KRA set up for the test fund |
| Accounts | Fund admin (Meera) of Fund A; an employee with KYC access; an investor; a fund admin of Fund B |
| Second entity | The Fund B admin, for isolation checks |
| Seed data | Individual KYC "Asha Rao" with a PAN that KRA knows as Validated; a PAN KRA knows as Registered (not validated); a PAN CKYC does not know; a company KYC "Kumar Traders"; a KYC never looked up. Use staging test PANs from `docs/operations/ckyc_staging_test_plan.md` |
| Fund with no KYC form type | A fresh test fund with no form type for KYCs (H8) |
| Background work | None: values appear right after the lookup. The backfill script (H9) is run by a developer; ask them |

---

## Happy Path

| ☐ | ID | What to check | Preconditions | Steps | Expected result | Pass / Fail | Notes |
|---|---|---|---|---|---|---|---|
| ☐ | H1 | KRA validated record | KYC with a Validated PAN | 1. Open the KYC 2. Fetch KRA Data | KYC shows KRA Status "Validated (held by NDML)" (or "Validated" if CVL holds it) and a KRA Number | | |
| ☐ | H2 | KRA registered, not validated | KYC with a Registered PAN | 1. Fetch KRA Data | KRA Status shows "Registered (held by …)", not "Failed"; KRA Number filled | | |
| ☐ | H3 | CKYC downloaded | KYC with a PAN CKYC knows | 1. Fetch CKYC Data 2. Enter the OTP | CKYC Status "Success"; CKYC Number filled | | |
| ☐ | H4 | CKYC not found | KYC with a PAN CKYC does not know | 1. Fetch CKYC Data | CKYC Status "Not Found"; CKYC Number blank | | |
| ☐ | H5 | Filter: contains | Several KYCs from H1–H4 | 1. KYC list › Filter 2. KRA Status › contains › Validated | Only KYCs whose KRA Status has "Validated" are listed | | |
| ☐ | H6 | Filter: is blank | A KYC never looked up | 1. Filter CKYC Status › is blank | The never-looked-up KYC is listed | | |
| ☐ | H7 | Saved report | A filter from H5 | 1. Click the heart 2. Open the saved report from favorites | Same filter and same KYCs | | |
| ☐ | H8 | Fund with no KYC form type | Fresh fund, one KYC with a PAN | 1. Fetch KRA Data | KYC shows the four fields with values; Form Types now lists Individual KYC with the four fields | | |
| ☐ | H9 | Backfill | A KYC looked up before the release | 1. Ask a developer to run the script 2. Open that KYC | Fields show the stored status and number; running the script again changes nothing | | |
| ☐ | H10 | KRA done shortcut | KYCs with KRA Status Validated, "Validated (held by NDML)", "Registered (held by NDML)" and blank | 1. KYC list › New KYC › KRA › Success | Only the two Validated KYCs are listed; filter badge shows | | |
| ☐ | H11 | KRA not done shortcut | Same KYCs, plus one with KRA Status "Failed" | 1. New KYC › KRA › Not done | The Registered, blank and Failed KYCs are listed; the Validated ones are not | | |
| ☐ | H12 | KRA failed shortcut | KYCs with KRA Status Failed, Not Configured, Unavailable and Registered | 1. New KYC › KRA › Failed | Failed, Not Configured and Unavailable are listed; Registered is not | | |
| ☐ | H13 | CKYC shortcuts | KYCs with CKYC Status Success, Not Found, OTP Sent, Send OTP Failed and blank | 1. New KYC › CKYC › Done 2. Failed 3. Not done | Done: Success only. Failed: Send OTP Failed only. Not done: Not Found, OTP Sent, Send OTP Failed, blank | | |
| ☐ | H14 | Saved shortcut | Any shortcut opened | 1. Click the heart 2. Reopen from favorites | Same list | | |

## Edge Cases

| ☐ | ID | What to check | Preconditions | Steps | Expected result | Pass / Fail | Notes |
|---|---|---|---|---|---|---|---|
| ☐ | E1 | A status not seen before | Ask a developer to store one for a test KYC | 1. Open the KYC 2. Filter KRA Status › contains › the new word | Shown and filterable | | |
| ☐ | E2 | KRA gives no status | KRA not set up for a test fund, or KRA down | 1. Fetch KRA Data | KRA Status "Not Configured" or "Unavailable"; KRA Number blank | | |
| ☐ | E3 | OTP then success | CKYC KYC | 1. Fetch CKYC Data (OTP sent) 2. Check the KYC 3. Enter the OTP | First "OTP Sent", then "Success" | | |
| ☐ | E4 | Corrected PAN or date clears | A looked-up KYC | 1. Edit the KRA data form, change the date, save | That source's two fields are blank until the lookup runs again | | |
| ☐ | E5 | KYC PAN changed | A looked-up KYC (not verified) | 1. Edit the KYC, change the PAN, save | All four fields blank | | |
| ☐ | E6 | Verified KYC | A verified, looked-up KYC | 1. Fetch KRA Data again | Values update; KYC still verified; nothing else changes | | |
| ☐ | E7 | Existing form type | A fund with a KYC form type | 1. Fetch a lookup | Four fields added once; fields from earlier lookups (KRA Email...) untouched | | |
| ☐ | E8 | Equals needs the whole text | KYC with "Validated (held by NDML)" | 1. Filter KRA Status › equals › Validated | That KYC is not listed | | |
| ☐ | E9 | CKYC 2.0 switched on | Ask a developer to switch it on in staging | 1. Filter CKYC Status › equals › Success | Filters by the field; no "CKYC: Not registered" link; no CKYC column | | |
| ☐ | E10 | No application number | A KRA record without one | 1. Open the KYC | KRA Number blank | | |
| ☐ | E11 | Earlier KRA provider record | Old KYC with a "Validated" answer, no cvl status | 1. Open it after the script | KRA Status "Validated"; KRA Number blank | | |
| ☐ | E12 | Lookup deleted | KYC with a lookup | 1. Delete the lookup | That source's fields blank | | |
| ☐ | E13 | Company KYC | Kumar Traders | 1. Fetch CKYC (date of incorporation) | Fields on the company KYC; the company form type gets the four fields | | |
| ☐ | E14 | Two form types | A fund with a default and a tagged KYC form type | 1. Fetch a lookup 2. Open the filter | Each of the four attributes appears once | | |
| ☐ | E15 | Script on KYCs with no lookups | KYC never looked up | 1. Developer runs the script | KYC unchanged | | |
| ☐ | E16 | Registered is not done | A KYC with "Registered (held by …)" | 1. KRA › Done 2. KRA › Not done | Absent from Done, present in Not done | | |
| ☐ | E17 | A status not seen before | Developer stores "Suspended (held by CAMS)" on a test KYC | 1. Open all three KRA shortcuts | Listed only under Not done | | |
| ☐ | E18 | Menu follows the fund's setup | A test fund with CKYC off and KRA on (ask a developer) | 1. Open KYC list › New KYC | KRA submenu shown; no CKYC submenu | | |
| ☐ | E19 | Investor view | An investor user | 1. Open the KYC list › New KYC (if shown) | No CKYC or KRA submenu | | |
| ☐ | E20 | Unknown shortcut value | Developer or tester edits the address bar | 1. Change `q[kra_state]=done` to `q[kra_state]=banana` | Empty list, no error page | | |

## Error Cases

| ☐ | ID | What to check | Preconditions | Steps | Expected result (message, who is alerted) | Pass / Fail | Notes |
|---|---|---|---|---|---|---|---|
| ☐ | X1 | Registry unavailable | CKYC or KRA down (ask developer to block it on staging) | 1. Fetch | Normal "unavailable" message; status "Unavailable" | | |
| ☐ | X2 | Copy fails | Developer forces an error in the copy on staging | 1. Fetch a lookup | The lookup works and shows its normal result; the fields stay as before | | |
| ☐ | X3 | Editing by hand | A looked-up KYC | 1. Try to change a registry field in the KYC form, or send it in a request | Field is read-only; value not changed | | |
| ☐ | X4 | Another fund | Fund B admin | 1. Filter KYC list on KRA Status | Only Fund B's KYCs | | |
| ☐ | X5 | Another fund, shortcut | Fund B admin | 1. Open New KYC › KRA › Not done | Only Fund B's KYCs | | |

---

## UI Journeys

| ☐ | ID | Screen | Do | Expect to see | Pass / Fail | Notes |
|---|---|---|---|---|---|---|
| ☐ | J1.1 | KYC page | Open a looked-up KYC | CKYC Status, CKYC Number, KRA Status, KRA Number as read-only rows | | |
| ☐ | J1.2 | KYC form | Open Edit | The four fields are shown but cannot be typed in | | |
| ☐ | J2.1 | KYC list | Open Filter › attribute list | CKYC Status, CKYC Number, KRA Status, KRA Number are offered | | |
| ☐ | J2.2 | KYC list | Pick "contains" and type a word | Results narrow; filter badge shows "1 filter applied" | | |
| ☐ | J2.3 | KYC list | Click the heart, reopen later | Same filter returns | | |
| ☐ | J3.1 | KYC list, New KYC menu | Open the dropdown | No "CKYC: Not registered" item | | |
| ☐ | J3.2 | KYC list columns | Open the column chooser | No "CKYC" column from CKYC 2.0 | | |
| ☐ | J4.1 | KYC list | Open New KYC | After "Send Status: Verified" a divider, then CKYC and KRA entries with a ">" arrow, then a divider, then "Onboarding Agent" entries | | |
| ☐ | J4.2 | New KYC › CKYC | Hover or click CKYC | A side menu opens: Success, Not done, Failed | | |
| ☐ | J4.3 | New KYC › KRA | Hover or click KRA | The same three entries | | |
| ☐ | J4.4 | New KYC › KRA › Not done | Click it | The list opens with "1 filter applied" | | |
| ☐ | J4.5 | Narrow width | Open New KYC on a phone-sized window | Submenus can still be reached and clicked | | |

---

## Role Sweep

| ID | Screen / action | Fund admin | Employee (KYC access) | Investor | Other-entity user |
|---|---|---|---|---|---|
| R1 | See the four fields on a KYC | ✓ | ✓ | ✓ where the investor can open their KYC | ✗ |
| R2 | Filter the KYC list by the four fields | ✓ | ✓ | ✗ (no list) | ✗ other fund's KYCs |
| R3 | Edit a registry field | ✗ (read-only) | ✗ | ✗ | ✗ |
| R4 | Save a filter with the heart | ✓ | ✓ | ✗ | ✓ own fund only |
| R5 | See the CKYC / KRA shortcuts in New KYC | ✓ (per fund setup) | ✓ (per fund setup) | ✗ | their own fund only |
| R6 | Open a shortcut | ✓ | ✓ | ✗ | own fund's KYCs only |

---

## Cross-cutting Checks

| ☐ | ID | Check | Expected | Pass / Fail | Notes |
|---|---|---|---|---|---|
| ☐ | C1 | Emails / alerts | N/A — this change sends none | | |
| ☐ | C2 | Dates | N/A — no dates on the four fields | | |
| ☐ | C3 | Narrow / mobile width | KYC page and filter usable, no horizontal scroll | | |
| ☐ | C4 | Tenant isolation | A Fund B user cannot see Fund A's values, even with a direct KYC link | | |
| ☐ | C5 | Regression on modified screens | KYC list, KYC page and form, and CKYC / KRA lookup pages still work; "Select CKYC / KRA data" still copies email and phone; every other New KYC menu item (Individual, Non Individual, Report, notifications, Send Status, Onboarding Agent) still works | | |
| ☐ | C6 | Empty states | A KYC never looked up shows the four fields blank, not an error | | |
| ☐ | C7 | Direct link without the role | A user without KYC access is refused when pasting a KYC link | | |
| ☐ | C8 | Support signed in as a client | Same values as the client sees; nothing privileged here | | |
| ☐ | C9 | Names with HTML | A status or number containing `<b>x</b>` (developer stores one) shows as text | | |
| ☐ | C10 | Speed on a large fund | KYC list with a registry filter opens in about 2 s on the largest test fund | | |
| ☐ | C11 | Lookup speed | A lookup is not slower by more than a blink | | |

---

## Sign-off

| Tester | Build / commit | Environment | Date | Result | Open defects |
|---|---|---|---|---|---|
| | | | | | |
