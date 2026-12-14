# KYC Extraction Report: No "Extracted" Badge for a Document That Was Not Uploaded — Manual QA Checklist

> **Audience:** Testers running the feature by hand on a deployed build. No code knowledge needed.
> **Companion documents:** [Proposal](proposal.md) · [Design](design.md)

> **How to use:** work top to bottom. Tick ☐ → ☑ and write Pass or Fail for each row. Row IDs match the design's worked examples.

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
| Environment | Staging (Growth Fund) |
| Accounts | Growth Fund fund manager; an investor user linked to a Growth Fund investor |
| Second entity | A fund manager of another fund |
| Seed data | KYC Doc Extractor (IndividualKyc Default): Upload Address Proof → Permanent Address; Upload Correspondence Address Proof → Correspondence Address |
| Background work | Extraction runs after upload / Save / Re-extract; wait for badges to refresh |

---

## Happy Path

| ☐ | ID | What to check | Preconditions | Steps | Expected result | Pass / Fail | Notes |
|---|---|---|---|---|---|---|---|
| ☐ | H1 | Value read from an uploaded proof | Correspondence address blank | 1. Upload a correspondence proof 2. Let extraction run | Correspondence badge **Extracted**; tooltip Source = Upload Correspondence Address Proof | | |
| ☐ | H2 | Proof uploaded, field already filled | Correspondence address filled | 1. Upload a correspondence proof 2. Save | Correspondence badge shown as before, naming the proof | | |

## Edge Cases

| ☐ | ID | What to check | Preconditions | Steps | Expected result | Pass / Fail | Notes |
|---|---|---|---|---|---|---|---|
| ☐ | E1 | Proof not uploaded | New KYC | 1. Upload Address Proof only 2. Edit Permanent Address (Correspondence copies it) 3. Save | **No** badge on Correspondence address; no Correspondence row in Extraction Report | | |
| ☐ | E2 | Proof field hidden by condition | Form condition hides the proof field | Fill Correspondence, Save | No badge on Correspondence address | | |
| ☐ | E3 | Blank field, no proof | Correspondence blank | Save | No badge | | |
| ☐ | E4 | Saved badge left alone | KYC 2063 (already shows Extracted from the proof) | Save the KYC | Badge unchanged (expected — old KYCs are out of scope) | | |

## Error Cases

| ☐ | ID | What to check | Preconditions | Steps | Expected result (message, who is alerted) | Pass / Fail | Notes |
|---|---|---|---|---|---|---|---|
| ☐ | X1 | Rule names a document not on the form | Ask a developer to add a rule for a label that does not exist | Save a KYC with that field filled | No badge for that field; no error page | | |

---

## UI Journeys

| ☐ | ID | Screen | Do | Expect to see | Pass / Fail | Notes |
|---|---|---|---|---|---|---|
| ☐ | J1.1 | Upload KYC Documents | Upload Address Proof only | Processing, then the form | | |
| ☐ | J1.2 | KYC form | Edit Permanent Address | Correspondence address copies it | | |
| ☐ | J1.3 | KYC form › Save | Save | Permanent Address badge as before; no Correspondence badge | | |
| ☐ | J1.4 | KYC › Extraction Report | Open the tab as fund manager | No Correspondence row crediting the proof | | |
| ☐ | J1.5 | KYC show page (investor) | Click "View Extraction Report" link as the investor | Extraction Report tab visible; same content as the FM sees | | |

---

## Role Sweep

| ID | Screen / action | Fund admin | Employee | Investor | Other-entity user |
|---|---|---|---|---|---|
| R1 | Badges on KYC form | ✓ | ✓ | ✓ | ✗ refused |
| R2 | Extraction Report tab | ✓ | ✓ | ✓ (own KYC only) | ✗ refused |

---

## Cross-cutting Checks

| ☐ | ID | Check | Expected | Pass / Fail | Notes |
|---|---|---|---|---|---|
| ☐ | C1 | Emails / alerts | N/A — none changed | | |
| ☐ | C2 | Dates | N/A — none added | | |
| ☐ | C3 | Narrow / mobile width | N/A — no layout change | | |
| ☐ | C4 | Tenant isolation | Other-entity user cannot open the KYC by URL | | |
| ☐ | C5 | Regression | Verified / Mismatch / Invalid Doc / Stale badges and Send To Fund behave as before | | |
| ☐ | C6 | Empty states | KYC with no extraction shows no badges | | |
| ☐ | C8 | Direct link without the role | N/A — no new action | | |
| ☐ | C9 | Support signed in as a client | N/A | | |
| ☐ | C10 | Maker can't approve own change | N/A | | |
| ☐ | C11 | Names with HTML | N/A — no new text shown | | |
| ☐ | C12 | Security events | N/A | | |

---

## Sign-off

| Tester | Build / commit | Environment | Date | Result | Open defects |
|---|---|---|---|---|---|
| | | | | | |
