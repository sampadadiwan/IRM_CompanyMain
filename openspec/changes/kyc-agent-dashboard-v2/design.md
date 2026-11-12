# KYC Agent Dashboard v2 — Design

> **Audience:** Product + Engineering
> **Parent PRs:** #1921 (agent improvements), #1923 (dashboard)
> **Branch:** `feature/kyc-agent-dashboard-v2`

---

## Changes

### 1. Document validity for all setup documents

**Current:** `check_document_validity` (LLM "does file match label?" check) runs only for PAN/Tax ID documents via `pan_or_tax_id_document?` filter. Other documents are skipped.

**New:** Run document validity for **all documents defined in the setup UI** (`doc_verification_rules`). If a document has a mapping rule in the agent's config, it should be validated by the LLM.

**Setup UI change:** Add an optional "Validation prompt" text field per document row in the setup table. If provided, the LLM uses this custom prompt instead of the generic "does this document match its label?" prompt. This lets admins customize validation per document type (e.g., "Verify this is a valid bank statement showing account number and IFSC code").

**Implementation approach:**
- Replace `pan_or_tax_id_document?(doc)` filter with a check against documents defined in `doc_verification_rules`
- Read the optional validation prompt from the setup config
- If custom prompt exists, use it; otherwise fall back to the existing generic prompt
- The `check_field_to_document_consistency` step (extract + compare) continues to work as before — no change needed there

**Files:**
- `kyc_onboarding_agent.rb` — `check_document_validity` method, remove `pan_or_tax_id_document?`
- `_kyc_onboarding_config.html.erb` — add optional validation prompt column
- `kyc_onboarding_config_controller.js` — serialize new field

---

### 2. Move Top Failure Reasons below the table

**Current:** Top Failure Reasons section sits between the donut charts and the KYC table.

**New:** Move it to below the table.

**Files:**
- `_kyc_dashboard_charts.html.erb` — remove top failure reasons from this partial
- `_kyc_dashboard_tab.html.erb` — render top failure reasons after the table turbo frame

---

### 3. Redesign Agent Metrics stat cards

**Current (6 cards per type):**
```
[Total KYCs] [Pending] [Successful] [Failed] [Partially Failed] [Expired]
                    [  half donut  ]
```

**New labels:**
- **A. Complete** = Total KYCs with submission_status: completed (same count as before)
- **B. Pending agent run** = KYCs with no agent report yet
- **C. All checks passed** = Successful (agent ran, all checks passed)
- **D. Needs attention** = Failed + Partially Failed + Expired (combined into one number)

**Layout decision (pending product confirmation):**

**Option 1 — Interactive donut (preferred by product):**
```
[Complete: 6]  [Pending agent run: 0]
        [ half donut ]
     C (green) | D (red)
```
- 2 stat cards only (A, B)
- Donut shows C vs D as segments
- Clicking a donut segment filters the table below
- Requires custom JS on Chart.js click events via Stimulus

**Option 2 — All stat cards (fallback):**
```
[Complete: 6]  [Pending: 0]  [All checks passed: 2]  [Needs attention: 4]
                    [ half donut ]
```
- 4 stat cards, all clickable to filter table
- Donut is visual only (same as current)

**Recommendation:** Option 2 is simpler and consistent with existing UX. Option 1 needs custom Chart.js integration. Discuss with product.

**Files:**
- `_kyc_dashboard_stats.html.erb` — rename cards, merge Failed/Partial/Expired
- `_kyc_dashboard_type_columns.html.erb` — layout change if Option 1
- `agent_reports_query.rb` — `kyc_stat_counts` SQL to merge buckets
- `kyc_dashboard_helper.rb` — status mapping for "Needs attention"
- `kyc_dashboard_filter_controller.js` — handle merged filter (if Option 1, add chart click handler)

---

## Open Questions

1. **Option 1 vs Option 2 for stat cards** — pending product decision
2. **Validation prompt in setup UI** — is one text field per document row sufficient, or does product want a richer config (e.g., pass/fail criteria)?
3. **"Needs attention" filter** — when clicking "Needs attention" stat card or donut segment, should the table show all three (failed + partially failed + expired) together, or should the donut have 3 segments (failed, partial, expired)?
