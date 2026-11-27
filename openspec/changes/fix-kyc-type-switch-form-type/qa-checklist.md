# Switching a KYC's type keeps the old type's form type — Manual QA Checklist

> **Audience:** Testers running the fix by hand on a deployed build. No code knowledge needed.
> **Companion document:** [Report](report.md)

> **How to use:** work top to bottom. Tick ☐ → ☑ and write Pass or Fail for each row. For a Fail,
> put the defect link in Notes. Row IDs match the report's Verification table (H/E/X), so a
> failure maps straight to the automated scenario that should have caught it.

**ID legend:** **B** = the original bug, reproduced · **H** = Happy path · **E** = Edge case ·
**X** = Error case · **R** = Regression (from Blast Radius) · **C** = Cross-cutting check ·
**(dev)** = needs a developer or a config change

---

## Contents

- [Test Setup](#test-setup)
- [The Original Bug](#the-original-bug)
- [Happy Path](#happy-path)
- [Edge Cases](#edge-cases)
- [Error Cases](#error-cases)
- [Regression](#regression)
- [Cross-cutting Checks](#cross-cutting-checks)
- [Sign-off](#sign-off)

---

## Test Setup

| Item | Detail |
|---|---|
| Environment | Staging (IN) |
| Accounts | Fund admin of **Firm A** (KYCs enabled); fund admin of **Firm B** |
| Seed data | In Firm A › Settings › Form Types: **IndividualKyc** tagged `Default` with a text field "Passport Number"; **NonIndividualKyc** tagged `Default` with a text field "GST Number". One investor with an Individual KYC on the Individual form. |
| Background work | None |
| Developer-assisted rows | E1 (needs a KYC on an old "InvestorKyc" form type); X2 (needs Firm B's form type id) |

---

## The Original Bug

| ☐ | ID | What to check | Steps | Expected result | Pass / Fail | Notes |
|---|---|---|---|---|---|---|
| ☐ | B1 | Switching type on Edit shows the new type's fields | 1. Open the investor's Individual KYC. 2. Click Edit. 3. Change **KYC Type** to Non Individual. | Page reloads as Non Individual; "GST Number" is shown, "Passport Number" is not | | |
| ☐ | B2 | Switching type on New sticks | 1. KYCs › New › Individual. 2. Change **KYC Type** to Non Individual. | Page reloads with KYC Type = Non Individual and "GST Number" shown | | |

---

## Happy Path

| ☐ | ID | What to check | Preconditions | Steps | Expected result | Pass / Fail | Notes |
|---|---|---|---|---|---|---|---|
| ☐ | H1 | Edit switch is saved | B1 done | 1. Fill required fields. 2. Save. 3. Open the KYC. | Type shows Non Individual; "GST Number" is listed under custom fields | | |
| ☐ | H2 | New switch is saved | B2 done | 1. Pick the investor, fill required fields. 2. Save. 3. Open the KYC. | Type Non Individual; "GST Number" listed | | |

## Edge Cases

| ☐ | ID | What to check | Preconditions | Steps | Expected result | Pass / Fail | Notes |
|---|---|---|---|---|---|---|---|
| ☐ | E1 **(dev)** | An old shared form is kept | Developer puts a KYC on Firm A's "InvestorKyc" form type | 1. Edit that KYC. 2. Switch to Non Individual. | Same custom fields as before the switch | | |
| ☐ | E2 | Chosen tagged form is kept | Firm A has a second NonIndividualKyc form tagged `Feeder` with field "Feeder Ref" | 1. KYCs › New › "Non Individual (Feeder)". | "Feeder Ref" shown; switching to Individual and back to Non Individual shows the Default form ("GST Number") | | |
| ☐ | E3 | No form for the new type | Firm A with the NonIndividualKyc form types deleted | 1. Edit the Individual KYC. 2. Switch to Non Individual. | Page loads; no custom fields; "Passport Number" not shown | | |

## Error Cases

| ☐ | ID | What to check | Preconditions | Steps | Expected result (message shown, who is alerted) | Pass / Fail | Notes |
|---|---|---|---|---|---|---|---|
| ☐ | X1 | Bad type in the address bar | Individual KYC Edit page open | 1. Add `?kyc_type=Foo` to the URL and press Enter. | Edit page loads normally as Individual; no error page | | |
| ☐ | X2 **(dev)** | Another firm's form id | Developer gives Firm B's NonIndividualKyc form type id | 1. As Firm A, open New KYC with that id in the address (developer builds the URL). | Firm A's own Non Individual fields; nothing from Firm B shown | | |

---

## Regression

| ☐ | ID | What still has to work | Steps | Expected result | Pass / Fail | Notes |
|---|---|---|---|---|---|---|
| ☐ | R1 | Normal create and edit without switching | 1. New › Individual, save. 2. Edit it, change a custom field, save. | Both save; custom field values shown on the KYC page | | |
| ☐ | R2 | KYC import | 1. Import a KYC file with one Individual and one Non Individual row. | Each KYC shows its own type's custom fields | | |

---

## Cross-cutting Checks

| ☐ | ID | Check | Expected | Pass / Fail | Notes |
|---|---|---|---|---|---|
| ☐ | C1 | Dates on any screen the fix touched | Date Of Birth / Incorporation in locale format | | |
| ☐ | C2 | Dates in any email the fix touched | N/A — no emails changed | | |
| ☐ | C3 | Narrow / mobile width | KYC form still usable after a switch | | |
| ☐ | C4 | Tenant isolation | Covered by X2 | | |
| ☐ | C5 | Screens the fix touched | KYC New and Edit do everything they did before | | |
| ☐ | C6 | Screens still look like CapHive | No layout change expected | | |
| ☐ | C7 | Speed | N/A — no list pages changed | | |

---

## Sign-off

| Tester | Build / commit | Environment | Date | Result | Open defects |
|---|---|---|---|---|---|
| | | | | | |
