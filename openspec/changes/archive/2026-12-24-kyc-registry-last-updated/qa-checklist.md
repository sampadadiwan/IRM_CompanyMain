# KYC registry "last updated" dates — Manual QA Checklist

> **Audience:** Testers running the feature by hand on a deployed build. No code knowledge needed.
> **Companion documents:** [Proposal](proposal.md) · [Design](design.md)

> **How to use:** work top to bottom. Tick ☐ → ☑ and write Pass or Fail for each row. For a Fail,
> put the defect link in Notes. Row IDs match the design's worked examples (H/E/X) and UI journeys
> (J), so a failure maps straight to the automated test that should have caught it.

**ID legend:** **H** = Happy path · **E** = Edge case · **X** = Error case · **J** = UI journey
step (J2.3 = journey 2, step 3) · **R** = Role sweep · **C** = Cross-cutting check

> **Automated only** in Notes: the row needs a registry answer a tester cannot choose on staging (staging talks to
> the real CKYC and KRA). Check that its Cucumber scenario passed in the build's CI run instead.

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
| Environment | Staging IN (dev.altconnects.com) |
| Accounts | Company admin of the staging fund with CKYC and KRA on (entity 892); an employee without KYC permission; an investor user of that fund; a company admin of another fund |
| Second entity | Any other staging fund, with CKYC and KRA off |
| Seed data | One individual KYC with a real PAN and DOB that KRA validates; one with a PAN found in CKYC whose mobile you can receive OTPs on; one KYC never looked up; one company KYC with a KRA record |
| Background work | None. The backfill script (H4) is run by a developer: ask them to run the dry run and the run from `docs/operations/kyc_registry_dates_backfill.md` |
| Reference dates | Ask a developer for the KYC's logged KRA "last modified" (`APP_MODDT`) and "created" (`APP_ENTRYDT`) and CKYC "Last Updated on" / "KYC date", to compare against |

---

## Happy Path

| ☐ | ID | What to check | Preconditions | Steps | Expected result | Pass / Fail | Notes |
|---|---|---|---|---|---|---|---|
| ☐ | H1 | KRA dates on the KRA Data page | KRA KYC from setup | 1. Open the KYC › Next (KRA step) 2. Open the KRA Data page | "Record last updated at KRA" = KRA's last-modified date; "Record created at KRA" = KRA's created date; neither is KRA's status date | | |
| ☐ | H2 | CKYC dates on the CKYC Data page | CKYC KYC from setup | 1. Fetch CKYC, enter the OTP 2. Open the CKYC Data page | "Record last updated at CKYC" = CKYC's Last Updated on; "Record created at CKYC" = its KYC date | | |
| ☐ | H3 | Excel with both registries | H1 and H2 done | 1. KYCs › Download › IndividualKyc Excel | The last two columns are "CKYC Last Updated", then "KRA Last Updated", with H1/H2's dates shown like `07-Jun-2022` | | |
| ☐ | H4 | Older lookups get dates | A KYC fetched before the release | 1. Developer runs the backfill dry run, then the run 2. Open that KYC's KRA Data page | Dates now shown; dry run afterwards reports `would_change: 0` | | |

## Edge Cases

| ☐ | ID | What to check | Preconditions | Steps | Expected result | Pass / Fail | Notes |
|---|---|---|---|---|---|---|---|
| ☐ | E1 | KRA record never modified | A PAN whose KRA record was never modified (developer can tell) | 1. Fetch KRA 2. Open KRA Data | Last updated: **Not available**; Created: its date (not copied into last updated) | | Automated only if no such PAN is known |
| ☐ | E2 | CKYC several records | A PAN with two CKYC records | 1. Fetch CKYC 2. Pick the second record, enter OTP 3. Open CKYC Data | The second record's dates | | Automated only if no such PAN is known |
| ☐ | E3 | KRA answer reused | H1 just done | 1. Within 10 minutes, open the KRA step again 2. Open KRA Data | Same dates as H1 | | |
| ☐ | E4 | PAN corrected | H1 done | 1. KRA Data › Edit, change the PAN, save 2. Open KRA Data | Both rows **Not available** | | |
| ☐ | E5 | DOB corrected | H1 done | 1. KRA Data › Edit, change the DOB, save 2. Open KRA Data | Both rows **Not available** | | |
| ☐ | E6 | Newer date after re-fetch | — | — | Re-fetch shows the registry's newer date | | Automated only |
| ☐ | E7 | KRA placeholder dates | — | — | Not available | | Automated only |
| ☐ | E8 | KRA date with `/` | — | — | Date read correctly | | Automated only |
| ☐ | E9 | Excel, only KRA on | Second fund with only KRA on | 1. Download IndividualKyc Excel | "KRA Last Updated" present; no "CKYC Last Updated" | | |
| ☐ | E10 | Excel, neither on | Second entity (both off) | 1. Download IndividualKyc Excel | Neither column | | |
| ☐ | E11 | Excel, no lookup | KYC never looked up (setup) | 1. Download Excel | Its two cells empty | | |
| ☐ | E12 | Excel, lookup for an old PAN | H1 done, then PAN changed on the KYC (not on the lookup) | 1. Download Excel | Its KRA cell empty | | Automated only if hard to set up |
| ☐ | E13 | Excel with custom fields and AML on | Fund with AML on and a KYC custom field | 1. Download Excel | The two columns come after the custom-field columns, last; every other column is where it was before the release | | |
| ☐ | E14 | NonIndividualKyc sheet | Company KYC with KRA fetched | 1. Download NonIndividualKyc Excel | "KRA Last Updated" filled for the company | | |
| ☐ | E15 | Excel speed | Largest staging fund | 1. Download Excel | Opens as fast as before the release | | |
| ☐ | E16 | CKYC re-download fails | H2 done | 1. Fetch CKYC again, enter a wrong OTP until it fails 2. Open CKYC Data | Earlier dates still shown | | |
| ☐ | E17 | Backfill run twice | H4 done | 1. Developer runs the dry run again | `would_change: 0`; nothing changed | | |

## Error Cases

| ☐ | ID | What to check | Preconditions | Steps | Expected result (message, who is alerted) | Pass / Fail | Notes |
|---|---|---|---|---|---|---|---|
| ☐ | X1 | KRA record not validated | A PAN whose KRA status is not Validated | 1. Fetch KRA 2. Open KRA Data | Today's KRA message; both rows **Not available** | | Automated only if no such PAN is known |
| ☐ | X2 | KRA refused after a success | — | — | Both rows Not available; no older dates | | Automated only |
| ☐ | X3 | CKYC 2.0 record | — | — | Not available | | Automated only (CKYC 2.0 is off) |
| ☐ | X4 | Unreadable KRA date | — | — | Not available; lookup still succeeds | | Automated only |

---

## UI Journeys

| ☐ | ID | Screen | Do | Expect to see | Pass / Fail | Notes |
|---|---|---|---|---|---|---|
| ☐ | J1.1 | KYC › KRA Data | Read row ① | "Record last updated at KRA" with a date or **Not available** | | |
| ☐ | J1.2 | KYC › KRA Data | Hover ⓘ next to the label | "As KRA reported it when this record was fetched" | | |
| ☐ | J1.3 | KYC › KRA Data | Read row ② | "Record created at KRA" with a date or **Not available** | | |
| ☐ | J2.1 | KYC › CKYC Data | Read both rows | "Record last updated at CKYC", "Record created at CKYC" after the CKYC Number row | | |

---

## Role Sweep

| ID | Screen / action | Company admin | Employee without KYC access | Investor | Other-entity admin |
|---|---|---|---|---|---|
| R1 | Open a KYC's KRA / CKYC Data page | ✓ sees dates | ✗ refused, as today | as today | ✗ refused, even by direct link |
| R2 | Download the KYC list Excel | ✓ columns | ✗ as today | no CKYC/KRA columns (their own entity has them off) | ✗ sees only their own KYCs |

---

## Cross-cutting Checks

| ☐ | ID | Check | Expected | Pass / Fail | Notes |
|---|---|---|---|---|---|
| ☐ | C1 | Emails / alerts | N/A — this change sends none | | |
| ☐ | C2 | Dates on changed screens | KYC Data rows follow the locale (`01/11/2025` for en) | | |
| ☐ | C3 | Narrow / mobile width | KYC Data table still readable; no horizontal scroll | | |
| ☐ | C4 | Tenant isolation | Another fund's admin cannot open the KYC Data page by URL; their Excel has only their KYCs | | |
| ☐ | C5 | Regression on modified screens | KYC Data page: Re-fetch, Edit, Delete, Review & use still work; Excel: all other columns unchanged in content and order | | |
| ☐ | C6 | Empty states | A lookup that failed shows **Not available**, not a blank cell | | |
| ☐ | C7 | Direct link without the role | Unchanged pages: refused as before | | |
| ☐ | C8 | Support signed in as a client | N/A — nothing privileged added | | |
| ☐ | C9 | Maker can't approve own change | N/A — no money or approvals | | |
| ☐ | C10 | Names with HTML | N/A — the new rows show only dates | | |
| ☐ | C11 | Security events | N/A — nothing privileged added | | |
| ☐ | C12 | Looks like the rest of CapHive | The two rows look like the page's other rows; ⓘ like the Phone row's | | |
| ☐ | C13 | No full page reloads | N/A — no actions added | | |
| ☐ | C14 | Explains itself | Each new label has its ⓘ tooltip | | |
| ☐ | C15 | Speed on a large entity | Excel download no slower than before (E15) | | |

---

## Sign-off

| Tester | Build / commit | Environment | Date | Result | Open defects |
|---|---|---|---|---|---|
| | | | | | |
