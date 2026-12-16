# KYC Extraction Report Fixes — Proposal

> **Audience:** Business team, product, QA, support — non-technical.

---

## Why

Three issues observed on production after the KYC Doc Extractor agent went live:

1. **"Extracted" badge shows when no document was uploaded.** Bank fields (Bank Name, Account Type, Bank account number, Swift Code) show an "Extracted" badge crediting a document that was never uploaded. The values came from the form (manually entered or carried from CKYC), but the report labels them as extracted from a document.

2. **Manually entered fields show the document as source instead of "Manual".** When a field was filled manually (not by the agent) and then cross-verified on Save, the Extraction Report shows the rule's document as the source — misleading the fund manager into thinking the agent read it from that document.

3. **"View Extraction Report" link takes the investor to the show page but the tab is hidden.** *(Already fixed in PR #2037; included here for completeness — no additional code change needed.)*

## What Changes

- The cross-verify stub path (creates entries for fields with XV results but no prior entry) now checks that the rule's document is uploaded and visible before crediting it. If the document is missing, the entry uses `"Manual"` as the source.
- The placeholder loop's existing document check (PR #2037) is confirmed working.
- No **BREAKING** changes, no settings, no data script.

---

## User Stories

### US-1: Badge source reflects reality

**As a** fund manager, **I want** the Extraction Report to show "Manual" when a field was entered by hand, **so that** I know which values came from documents and which were typed.

**Acceptance criteria:**
- Field filled manually, no document uploaded → source shows "Manual", not a document name.
- Field filled from CKYC, no document uploaded → source shows "Manual".
- Field extracted by the agent from an uploaded document → source shows the document name (unchanged).

---

## What This Feature Does NOT Cover

| Excluded | Covered In |
|---|---|
| Removing old wrong entries already saved on KYCs | Not planned |
| "View Extraction Report" link for investors | PR #2037 (already merged) |

---

## Resolved Design Decisions

| # | Decision | Resolution |
|---|---|---|
| 1 | What source to show when the document is missing? | "Manual" — the value came from the form, not a document |
| 2 | Fix old saved entries? | No — only new entries follow the rule |

---

## FAQ

| Question | Answer |
|---|---|
| Does this affect verified/mismatch badges? | No — XV status is preserved; only the source label changes |
| Does this need a deploy? | Yes — code-only change |
