# Proposal: CKYC + Doc Extractor Integration

## Problem

Two independent KYC workflows exist on the platform:

1. **CKYC/KRA flow** — verifies the investor's identity via PAN + OTP, fetches registry data (name, address), and pre-fills the KYC form.
2. **Doc-first extraction flow** — the investor uploads documents (PAN card, address proof, CML, etc.) before the form; the AI agent extracts field values and optionally cross-verifies them.

Both flows enhance the same KYC form, but they currently compete for the first screen. When both CKYC and the doc extractor agent are enabled for an entity, the doc-first upload page renders before the CKYC flow, which is incorrect. The CKYC flow should always run first because:

- CKYC pre-fills name and address from a government registry — a trusted source.
- The doc extractor agent should then validate (cross-verify) the registry-filled values against uploaded documents, not overwrite them.
- If the investor skips CKYC ("Continue without Selecting"), the agent fills the fields from documents as usual.

## Desired Flow

### When CKYC or KRA is enabled + Doc Extractor agent is enabled:

```
New KYC → Select Individual/Non-Individual
  ↓
CKYC/KRA flow (Shrikant's pages):
  Step 1: Details (PAN, mobile)
  Step 2: CKYC OTP verification
  Step 3: Review (compare Current KYC vs CKYC/KRA data)
  Step 4: "Use Selected" / "Select CKYC Data" / "Continue without Selecting"
  ↓
Doc-first upload page:
  Upload PAN card, address proof, CML, etc.
  → AI extraction + cross-verification
  ↓
KYC form (pre-filled from CKYC + extraction)
```

### When only CKYC/KRA is enabled (no agent):

```
New KYC → CKYC/KRA flow → KYC form (pre-filled from CKYC only)
```

### When only Doc Extractor agent is enabled (no CKYC):

```
New KYC → Doc-first upload page → KYC form (pre-filled from extraction)
```

### "Fill form manually" on doc-first page:

```
Doc-first upload page → "Fill form manually" → KYC form (blank or CKYC-filled)
```

## Root Cause

In `investor_kycs_controller#edit`, the `doc_first_wizard_for_edit?` check (line 241) runs **before** the CKYC `initial_form` check (line 256). Both are early returns/renders in the same action, so whichever comes first wins. The doc-first check needs to move after the CKYC check.

## Proposed Fix

**Move the `doc_first_wizard_for_edit?` check to after the CKYC/KRA checks in the `edit` action.**

### Current order (broken when both enabled):
```
edit action:
  1. doc_first_wizard_for_edit? → render :doc_first_for_edit  ← wins, blocks CKYC
  2. CKYC/KRA check → @form = "initial_form"
  3. render :edit
```

### New order (correct):
```
edit action:
  1. CKYC/KRA check → @form = "initial_form" → render :edit (initial_form)
  2. doc_first_wizard_for_edit? → render :doc_first_for_edit
  3. render :edit (normal form)
```

After CKYC completes, it redirects back to `edit`. At that point `ckyc_data` is present (or `registry_skipped?` is true), so the CKYC check passes through, and `doc_first_wizard_for_edit?` renders the upload page.

### Why this works with all entry points:

| Entry Point | CKYC Check | Doc-First Check | Result |
|---|---|---|---|
| First visit, both enabled | Triggers → initial_form | Skipped (CKYC rendered first) | CKYC flow |
| After "Use Selected" | Skips (ckyc_data present) | Triggers (no docs yet) | Doc-first upload |
| After "Continue without Selecting" | Skips (registry_skipped) | Triggers (no docs yet) | Doc-first upload |
| After doc upload + extraction | Skips | Skips (doc_first_done=1) | Normal KYC form |
| Only CKYC, no agent | Triggers | Returns false (no agent) | CKYC flow → form |
| Only agent, no CKYC | Passes through | Triggers | Doc-first upload |
| Neither enabled | Passes through | Returns false | Normal KYC form |
| "Fill form manually" | N/A | Skips (skip_doc_first) | Normal KYC form |

## Scope

- **1 file changed**: `investor_kycs_controller.rb` — move 1 line in the `edit` action
- **No schema changes**
- **No new views or JS**
- **No new gems or dependencies**
- Applies to both Individual and Non-Individual KYC forms (the `edit` action handles both)

## Agent Behavior with CKYC Pre-filled Data

When the agent runs in **"don't overwrite" mode** (blank_only), fields pre-filled by CKYC (name, address) will not be overwritten by extraction. The agent will instead:

1. **Extract** values from uploaded documents
2. **Cross-verify** the CKYC-filled values against document values (if XV rules are configured)
3. **Report mismatches** via extraction indicators (badges on the form)

This gives the reviewer confidence that the registry data matches the uploaded documents.

## Testing

- Existing CKYC cucumber tests must still pass (CKYC flow unchanged)
- Existing doc-first cucumber tests must still pass (agent not affected)
- Manual testing on staging with an entity that has both CKYC and doc extractor enabled
- Verify all 7 entry points from the table above
