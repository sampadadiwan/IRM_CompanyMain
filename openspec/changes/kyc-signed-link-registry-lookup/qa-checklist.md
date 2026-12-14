# KYC email link: finish the CKYC/KRA lookup without logging in — Manual QA Checklist

> **Audience:** Testers running the feature by hand on a deployed build. No code knowledge needed.
> **Companion documents:** [Proposal](proposal.md) · [Design](design.md)

> **How to use:** work top to bottom. Tick ☐ → ☑ and write Pass or Fail for each row. For a Fail,
> put the defect link in Notes. Row IDs match the design's worked examples (H/E/X) and UI journeys
> (J), so a failure maps straight to the automated test that should have caught it.

**ID legend:** **H** = Happy path · **E** = Edge case · **X** = Error case · **J** = UI journey
step · **R** = Role sweep · **C** = Cross-cutting check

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
| Environment | Staging IN (dev.altconnects.com), Digio CKYC testbed |
| Accounts | Meera — fund user of Awesome Fund with KYC rights; Rahul — approved contact of investor "SRK" (no need to log in); Priya — investor user of another firm |
| Second entity | Any other fund with its own KYC ("Other LP", KYC B) |
| Seed data | KYC A for SRK in Awesome Fund, not submitted; a PAN and mobile that the CKYC testbed knows; for KRA rows, a fund with only KRA on and a PAN + date of birth KRA knows |
| Background work | None. The email arrives in the test inbox (or mail_staging.log); OTP comes from the testbed mobile |
| Browser | Use a private window for "logged out" rows; a normal window logged in as Priya for E4/E5 |

---

## Happy Path

| ☐ | ID | What to check | Preconditions | Steps | Expected result | Pass / Fail | Notes |
|---|---|---|---|---|---|---|---|
| ☐ | H1 | CKYC Next from the email, logged out | CKYC on; Meera clicked Request updates on KYC A | 1. Open the email's **Update Your KYC** in a private window 2. Type PAN and mobile 3. Click **Next** | OTP screen; no login page; address bar still has the long link | | |
| ☐ | H2 | OTP then Use selected | H1 | 1. Type the OTP 2. Submit 3. On the review screen keep name, take addresses 4. **Use selected** | KYC form opens with the addresses filled; no login page | | |
| ☐ | H3 | KRA from the email | Fund with only KRA on; email sent | 1. Open the link 2. PAN + date of birth 3. **Next** 4. **Use selected** | KRA step, then the KYC form, both without login | | |
| ☐ | H4 | Continue without from the email | CKYC on; email sent | 1. Open the link 2. **Continue without CKYC** | KYC form (or document upload) opens; "CKYC/KRA skipped" notice | | |
| ☐ | H5 | Several CKYC records | A PAN with 2 testbed records | 1. Open the link 2. PAN + mobile, **Next** 3. Pick record 2 | OTP screen for that record | | |
| ☐ | H6 | Select CKYC Data | H1 + OTP done | 1. On the review screen click **Select CKYC Data** | KYC form with CKYC's name and addresses | | |

## Edge Cases

| ☐ | ID | What to check | Preconditions | Steps | Expected result | Pass / Fail | Notes |
|---|---|---|---|---|---|---|---|
| ☐ | E1 | KRA fix and retry | Only KRA on; wrong date of birth typed | 1. **Next** 2. Correct the date on the failure screen 3. **Try again** | KRA step with the record; no login page | | |
| ☐ | E2 | Back from the KRA step | H3 at KRA step | 1. **Back** | Lookup form for the same KYC, still on the link | | |
| ☐ | E3 | Resend OTP | H1, wait for the timer | 1. **Resend OTP** | A new OTP arrives; OTP screen stays | | |
| ☐ | E4 | Logged in as someone else | Browser logged in as Priya | 1. Open Rahul's email link in the same browser 2. PAN + mobile, **Next** | OTP screen for KYC A; not Priya's home page | | |
| ☐ | E5 | Same browser without the link | After E4 | 1. Open the site's home page | Priya's own dashboard | | |
| ☐ | E6 | Wrong OTP | H1 | 1. Type a wrong OTP, Submit | OTP screen with the registry's error; can retry; still no login | | |
| ☐ | E7 | No mobile | CKYC on | 1. Open the link 2. Ask a developer to open the CKYC step for this KYC with the link and no mobile (the form itself requires one) | Lookup form with "A 10-digit mobile number is needed to send the CKYC OTP." | | |
| ☐ | E8 | Re-fetch on review | H2 review screen | 1. **Re-fetch CKYC Data** | OTP screen; still on the link | | |
| ☐ | E9 | Logged-in investor, no link | Rahul logs in with a password | Full CKYC flow from the KYC page | Same as before this release | | |
| ☐ | E10 | Speed | H2 review screen | Open the review screen from the link | Opens as fast as for a logged-in investor | | |

## Error Cases

| ☐ | ID | What to check | Preconditions | Steps | Expected result (message, who is alerted) | Pass / Fail | Notes |
|---|---|---|---|---|---|---|---|
| ☐ | X1 | Link on another KYC | Rahul's link for KYC A | Ask a developer to send the lookup of KYC B with Rahul's link | "This link has expired or is invalid"; KYC B unchanged | | |
| ☐ | X2 | Link on another KYC's OTP | KYC B has a CKYC record | Ask a developer to submit an OTP for KYC B's record with Rahul's link | Same page; no OTP or download for KYC B | | |
| ☐ | X3 | Expired link | A link older than 30 days | Open it, **Next** | "This link has expired or is invalid" | | |
| ☐ | X4 | Submitted KYC | Rahul submits KYC A | Use the email link again, **Next** | "This KYC has already been submitted and cannot be edited." | | |
| ☐ | X5 | Contact removed | Remove Rahul's investor access | Open the link, **Next** | "This link has expired or is invalid" | | |
| ☐ | X6 | No link, logged out | Private window | Paste the review screen's address without the link part | Login page | | |
| ☐ | X7 | KPI report link | A KPI-report email link | Ask a developer to use it on the KYC lookup | "This link has expired or is invalid" | | |
| ☐ | X8 | Tampered link | Rahul's link | Change one character in it, **Next** | "This link has expired or is invalid" | | |
| ☐ | X9 | New KYC, no investor | Meera logged in | 1. KYCs › New KYC › Individual (no investor) 2. **Continue without KRA** | Lookup form again with "Investor must be chosen"; no KYC created | | |
| ☐ | X10 | API, no investor | API token | Ask a developer to post the lookup without an investor | Refused, naming the investor; no KYC | | |

---

## UI Journeys

| ☐ | ID | Screen | Do | Expect to see | Pass / Fail | Notes |
|---|---|---|---|---|---|---|
| ☐ | J1.1 | Email | Click Update Your KYC | Lookup form, no Investor picker | | |
| ☐ | J1.2 | Lookup form | Next | OTP screen (CKYC) or KRA step | | |
| ☐ | J1.3 | OTP screen | Hover Back, Resend, Submit | Each keeps the link (address shows `signed_id=`) | | |
| ☐ | J1.4 | Review screen | Hover every button and link | Each keeps the link | | |
| ☐ | J1.5 | KYC form | Submit | Thank-you page as today | | |

---

## Role Sweep

| ID | Screen / action | Fund user (KYC rights) | Investor contact via email link | Investor logged in (no link) | Other-entity user with the link URL edited |
|---|---|---|---|---|---|
| R1 | Lookup form submit | ✓ (as today) | ✓ | ✓ (as today) | ✗ (expired or invalid) |
| R2 | OTP send / submit | ✓ | ✓ | ✓ | ✗ |
| R3 | Review / Use selected | ✓ | ✓ | ✓ | ✗ |
| R4 | KRA data page / Edit / Delete | ✓ | ✗ (login page) | as today | ✗ |

---

## Cross-cutting Checks

| ☐ | ID | Check | Expected | Pass / Fail | Notes |
|---|---|---|---|---|---|
| ☐ | C1 | Emails sent by this feature | None new; the Request updates email still arrives with its link | | |
| ☐ | C2 | Dates on changed screens | N/A — no dates change | | |
| ☐ | C3 | Narrow / mobile width | Lookup, OTP and review screens usable on a phone from the email | | |
| ☐ | C4 | Tenant isolation | X1, X2, X7 pass | | |
| ☐ | C5 | Regression on modified screens | Logged-in investor and fund user flows (E9) unchanged | | |
| ☐ | C6 | Empty states | N/A — no new lists | | |
| ☐ | C7 | Looks like the rest of CapHive | No screen changed visually | | |
| ☐ | C8 | Direct link without the role | X6: without the link the steps ask for login | | |
| ☐ | C9 | Support signed in as a client | N/A — no privileged action added | | |
| ☐ | C10 | Maker can't approve their own change | N/A — no money fields | | |
| ☐ | C11 | Names with HTML | An investor named `<b>Test</b>` shows as text on the lookup and review screens | | |
| ☐ | C12 | Security events | N/A — no security event added | | |
| ☐ | C13 | Link not in logs | Ask a developer: staging log shows `signed_id=[FILTERED]` on these steps and their redirects | | |

---

## Sign-off

| Tester | Build / commit | Environment | Date | Result | Open defects |
|---|---|---|---|---|---|
| | | | | | |
