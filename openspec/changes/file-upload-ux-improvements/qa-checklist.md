# File Upload UX Improvements — Manual QA Checklist

> **Audience:** Testers running the feature by hand on a deployed build. No code knowledge needed.
> **Companion documents:** [Proposal](proposal.md) · [Design](design.md)

> **How to use:** work top to bottom. Tick ☐ → ☑ and write Pass or Fail for each row. For a Fail,
> put the defect link in Notes. Row IDs match the design's worked examples (H/E/X) and UI journeys
> (J), so a failure maps straight to the automated test that should have caught it.

**ID legend:** **H** = Happy path · **E** = Edge case · **X** = Error case · **J** = UI journey step · **C** = Cross-cutting check

---

## Contents

- [Test Setup](#test-setup)
- [Happy Path](#happy-path)
- [Edge Cases](#edge-cases)
- [Error Cases](#error-cases)
- [UI Journey](#ui-journey)
- [Cross-Cutting Checks](#cross-cutting-checks)
- [Sign-off](#sign-off)

---

## Test Setup

| Item | Detail |
|---|---|
| Test entity | Any entity with KYC forms configured |
| Test user | A fund manager with KYC create/edit permissions |
| Test files | A PDF file, a JPG image file, a PNG image file (any size) |
| Forms to test | KYC new form (doc-first), KYC edit form, secondaries offer form, KPI report form |

---

## Happy Path

| ☐ | ID | What to check | Preconditions | Steps | Expected result | Pass/Fail | Notes |
|---|---|---|---|---|---|---|---|
| ☐ | H1 | Upload shows filename and size | Open a new KYC form | 1. Click "Choose file" on Tax ID field 2. Select a PDF file | Filename and file size (e.g. "pan_card.pdf 245.0 KB") appear inline next to the Choose file button, with a red ✕ cross | | |
| ☐ | H2 | Edit form shows existing file | Have a KYC with a saved Tax ID document | 1. Open the KYC for editing | Tax ID field shows: clickable filename (opens file in new tab), file size, red ✕ cross, and green ✓ Complete checkmark | | |
| ☐ | H3 | Re-upload replaces file | Tax ID field has an uploaded file | 1. Click "Choose file" again 2. Select a different file | Filename and size update to the new file — no duplicates | | |
| ☐ | H4 | Remove a just-uploaded file | Upload a file on a new form | 1. Click the red ✕ cross next to the filename | Filename and size disappear; field returns to empty "Choose file" state | | |

---

## Edge Cases

| ☐ | ID | What to check | Preconditions | Steps | Expected result | Pass/Fail | Notes |
|---|---|---|---|---|---|---|---|
| ☐ | E1 | Remove restores required validation | Tax ID is a required field; upload a file | 1. Click the ✕ cross to remove 2. Try to submit the form | Form does not submit; required validation prevents it | | |
| ☐ | E2 | Remove on optional field | Upload a file on an optional field (e.g. Address Proof) | 1. Click the ✕ cross 2. Submit the form | File clears; form submits successfully without that file | | |
| ☐ | E3 | Remove persisted document | Edit a KYC with existing Tax ID | 1. Click the ✕ cross on the existing file 2. Submit the form 3. Reopen the KYC for editing | Tax ID field is now empty — the previously saved document was deleted | | |
| ☐ | E4 | File with special characters in name | Have a file named with special characters (e.g. "tax & id <2024>.pdf") | 1. Upload the file | Filename displayed correctly — no broken HTML, no missing characters | | |
| ☐ | E5 | Multiple fields independent | A form with multiple file upload fields | 1. Upload a file on field 1 2. Remove a file on field 2 | Field 1 still shows its file; field 2 is empty; other fields unaffected | | |

---

## Error Cases

| ☐ | ID | What to check | Preconditions | Steps | Expected result | Pass/Fail | Notes |
|---|---|---|---|---|---|---|---|
| ☐ | X1 | Upload fails (network) | Open a form | 1. Disconnect network 2. Try to upload a file | Uppy shows an error message; no filename bar appears; no ✕ cross shown | | |

---

## UI Journey

| ☐ | ID | What to check | Steps | Expected result | Pass/Fail | Notes |
|---|---|---|---|---|---|---|
| ☐ | J1.1 | Empty state | Open a new KYC form | Each file field shows only a "Choose file" button and help text — no filename bar, no ✕, no ✓ | | |
| ☐ | J1.2 | Upload flow | Click Choose file → select file | Progress bar shown briefly, then filename + size + ✕ appear inline | | |
| ☐ | J1.3 | Remove flow | Click ✕ after upload | File info disappears; Choose file button remains | | |
| ☐ | J1.4 | Re-upload flow | Click Choose file again → select different file | New filename replaces old one inline | | |
| ☐ | J1.5 | Edit existing | Open edit form with saved documents | Existing files show clickable filename + size + ✕ + ✓ Complete | | |
| ☐ | J1.6 | Click existing filename | Click the filename link on edit form | File opens in a new browser tab | | |

---

## Cross-Cutting Checks

| ☐ | ID | What to check | Steps | Expected result | Pass/Fail | Notes |
|---|---|---|---|---|---|---|
| ☐ | C1 | KYC doc-first wizard | Open a new KYC with doc-first wizard enabled | File upload fields in the wizard show the same filename + ✕ behavior | | |
| ☐ | C2 | Secondaries offer form | Go to Secondaries → Offers → New | PAN upload field shows filename + ✕ after upload | | |
| ☐ | C3 | Secondaries interest form | Go to Secondaries → Interests → New | PAN upload and other doc fields show filename + ✕ after upload | | |
| ☐ | C4 | KPI report form | Go to KPIs → Reports → New | KPI file upload field shows filename + ✕ after upload | | |
| ☐ | C5 | JPG image upload | Upload a .jpg file on any file field | Only filename + size shown — no raw image thumbnail preview | | |
| ☐ | C6 | PNG image upload | Upload a .png file on any file field | Only filename + size shown — no raw image thumbnail preview | | |
| ☐ | C7 | Mobile / narrow screen | Resize browser to mobile width | File info (filename + ✕) wraps gracefully; nothing overflows | | |
| ☐ | C8 | Tenant isolation | Log in as a user from a different entity | Cannot see or access another entity's KYC file uploads (existing behavior — regression check) | | |
| ☐ | C9 | Navigate away without saving | Upload a file, then navigate away without saving | No file is saved; no orphan documents created | | |

---

## Sign-off

| Tester | Build / Commit | Environment | Date | Result | Open defects |
|---|---|---|---|---|---|
| | | | | | |
