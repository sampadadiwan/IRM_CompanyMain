# Use Registered KRA records to fill a KYC — Manual QA Checklist

> **Audience:** Testers running the feature by hand on a deployed build.
> **Companion documents:** [Proposal](proposal.md) · [Design](design.md)

> **How to use:** work top to bottom. Tick ☐ → ☑ and write Pass or Fail. Row IDs match the design's worked examples.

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
| Environment | A build whose fund has a connected CVL login (production, or staging with CVL UAT) |
| Accounts | A fund user; an investor with a KYC link |
| Second entity | A user in a different fund's company |
| Seed data | One PAN that KRA holds as Registered, one as Validated, one as On Hold if available. Ask the team for them; don't write them in this file |
| Background work | None |

---

## Happy Path

| ☐ | ID | What to check | Preconditions | Steps | Expected result | Pass / Fail | Notes |
|---|---|---|---|---|---|---|---|
| ☐ | H1 | Registered record fills a KYC | KRA on, CKYC off | 1. New KYC 2. PAN + date of birth, **Next** 3. **Use selected** | "KRA record found, not validated", badge "Registered, not validated"; addresses on the KYC are KRA's | | |
| ☐ | H2 | Beside CKYC | KRA and CKYC on | 1. Look up KRA 2. **Continue to CKYC**, enter the OTP 3. Read the review screen | Badge on the KRA column, none on CKYC | | |
| ☐ | H3 | A record fetched before the release | A KYC looked up earlier that came back Registered | 1. **KYC Actions → View KRA Data** 2. **Select CKYC/KRA Data** | Values and badge, without fetching again | | |
| ☐ | H4 | API caller | API token | 1. Request a KRA lookup by API for the Registered PAN | 422, `kra_failed`, message says "not Validated" | | Ask a developer |

## Edge Cases

| ☐ | ID | What to check | Preconditions | Steps | Expected result | Pass / Fail | Notes |
|---|---|---|---|---|---|---|---|
| ☐ | E1 | Registered at CVL itself | A PAN CVL holds as Registered | 1. Look it up | Same as H1, without "held by" | | Skip if no such PAN |
| ☐ | E2 | Other statuses stay hidden | A PAN that is On Hold | 1. Look it up | "KRA has a record for PAN …, but its status is On Hold…"; no **Use selected** | | |
| ☐ | E3 | Validated unchanged | A Validated PAN | 1. Look it up | "KRA record found"; no badge | | |
| ☐ | E4 | Investor's filled-in KYC | KYC with a name and addresses filled | 1. Open the KYC link as the investor 2. Open the KRA record | Record is visible; **Use selected** is disabled | | |
| ☐ | E5 | CKYC registration details | Only if CKYC 2.0 registration is on | 1. Open the registration details of a KYC whose KRA record is Registered | No address, email or mobile taken from KRA | | N/A while 2.0 is off |

## Error Cases

| ☐ | ID | What to check | Preconditions | Steps | Expected result (message, who is alerted) | Pass / Fail | Notes |
|---|---|---|---|---|---|---|---|
| ☐ | X1 | Support log | A Registered lookup just made | 1. Ask a developer to read the log line | Names the status and code 102; no "Unknown error", no PAN. Nobody alerted | | |
| ☐ | X2 | KRA down on re-fetch | A Registered record more than 6 hours old; KRA unreachable | 1. Open the KRA step | "The KRA registry isn't responding right now. Please try again in a few minutes, or continue without it." | | Hard to force; skip on production |

---

## UI Journeys

| ☐ | ID | Screen | Do | Expect to see | Pass / Fail | Notes |
|---|---|---|---|---|---|---|
| ☐ | J1.1 | New KYC › lookup form | Enter PAN and date of birth, **Next** | The KRA step | | |
| ☐ | J1.2 | KRA step | Read it | "KRA has a record for PAN …, but it is Registered (held by NDML), not Validated. You can use its details to fill the KYC. Check them with the investor, who may have to complete their KYC again for this fund." | | |
| ☐ | J1.3 | KRA step | Hover the badge | "KRA holds this record but hasn't validated it. Check the details with the investor before using them." | | |
| ☐ | J1.4 | KRA step | Look at the buttons | **Use selected** and **Continue without KRA data**; no **Try again** | | |
| ☐ | J1.5 | KRA step | Pick fields, **Use selected** | KYC edit form with the picked values | | |
| ☐ | J1.6 | KYC form | Save | KYC saved, still **Not Verified** | | |

---

## Role Sweep

| ID | Screen / action | Fund user | Investor, empty KYC | Investor, filled KYC | Other-company user |
|---|---|---|---|---|---|
| R1 | See a Registered record | ✓ | ✓ | ✓ | ✗ |
| R2 | Copy it into the KYC | ✓ (unverified KYC) | ✓ | ✗ | ✗ |

---

## Cross-cutting Checks

| ☐ | ID | Check | Expected | Pass / Fail | Notes |
|---|---|---|---|---|---|
| ☐ | C1 | Emails / alerts | N/A — the feature sends none | | |
| ☐ | C3 | Narrow / mobile width | Badge wraps; buttons reachable | | |
| ☐ | C4 | Tenant isolation | A user in another company can't open the review screen by URL | | |
| ☐ | C5 | Regression | A Validated lookup, an On Hold lookup and a record fetched through Digio earlier behave as before | | |
| ☐ | C7 | Looks like the rest of CapHive | The badge matches the existing status badges | | |
| ☐ | C8 | Direct link without the role | An investor with a filled-in KYC can't copy the record by a direct request | | |
| ☐ | C11 | Names with HTML | N/A — no new place shows a name | | |

---

## Sign-off

| Tester | Build / commit | Environment | Date | Result | Open defects |
|---|---|---|---|---|---|
| | | | | | |
