# KPI Grid View — Inline Approve/Reject (Technical Design)

## Problem

The KPI grid view's approve and reject buttons had `turbo: false` set, which disabled Turbo for those forms. Combined with `redirect_back_or_to` in the controller actions, every approve/reject triggered a full HTML page reload, losing the user's scroll position and filter state.

## Root Cause

Three issues combined:

1. **`turbo: false` on buttons** — `_grid_view_table.html.erb` had `turbo: false` on both the approve and reject `button_to` calls, forcing a traditional form submission instead of a Turbo fetch.

2. **No `format.turbo_stream` in controller** — `KpisController#approve` and `#reject` only had `format.html` and `format.json` responses, so even without `turbo: false`, Turbo would have fallen back to a full page navigation.

3. **Missing `portfolio_company_id` scope** — The `_unapproved_stats` partial reads `params[:portfolio_company_id]` to scope its counts. The approve/reject actions don't receive this param, so the stats partial would count all portfolio companies (e.g., 2,145 instead of 24).

## Solution

### 1. Remove `turbo: false` from buttons

**File:** `app/packs/startups/kpis/views/kpi_reports/_grid_view_table.html.erb`

Removed `turbo: false` from the `data:` hash on both the approve and reject `button_to` calls. The `confirm_controller.js` already supports Turbo (it sets `data-turbo: true` on `#confirm_submit` by default at line 148, and only disables it when the original button explicitly has `turbo: false`).

### 2. Add Turbo Stream ID to KPI cells

**File:** `app/packs/startups/kpis/views/kpi_reports/_grid_view_table.html.erb`

Added `id="kpi_cell_<%= kpi.id %>"` to each KPI cell's wrapper `<div>`, giving Turbo Stream a target for replacement.

### 3. Add Turbo Stream ID to stats container

**File:** `app/packs/startups/kpis/views/kpi_reports/_unapproved_stats.html.erb`

Added `id="kpi_unapproved_stats"` to the wrapper `<div class="row mb-4">`.

### 4. Add `format.turbo_stream` to controller actions

**File:** `app/packs/startups/kpis/controllers/kpis_controller.rb`

Both `approve` and `reject` now have a `format.turbo_stream` block that:
- Sets `params[:portfolio_company_id]` from the KPI being acted on (scopes the stats partial)
- `reject`: replaces the KPI cell div with `<div id="kpi_cell_...">N/A</div>` (clears pending styles and buttons)
- `approve`: replaces it with the approved value, drawn by `kpi_reports/_grid_view_kpi_cell` (the partial the grid itself uses), and removes the cell of an approved value it overwrote
- Replaces the `kpi_unapproved_stats` div with a fresh render of the stats partial

Using `turbo_stream.replace` (not `.update` or `.remove`) ensures:
- The `text-warning` class and yellow border inline style are cleared (not preserved)
- The table cell (`<td>`) retains its structure (not left empty)
- The div ID is preserved for potential future Turbo Stream operations

### 5. Update rejection tracker badge on Turbo Stream

**File:** `app/javascript/controllers/kpi_rejection_tracker_controller.js`

Added `this.updateBadge()` call after saving rejected KPI to sessionStorage in `handleConfirmSubmit()`. Previously the badge only updated on `connect()` (page load), so with Turbo Stream (no reload) the badge wouldn't reflect the new rejection count.

## Additional Fix: KPI File Reorder Crash

**File:** `app/packs/startups/kpis/views/kpi_reports/_kpi_file_list.html.erb`

The `reorder_kpi_files` action re-renders this partial via Turbo Stream after arrow-button reorder. The partial calls `file_fields("KPIs", kpi_report, form, ...)` on line 92, but `form` (a `FormBuilder` instance) is only available when rendered inside a `form_for`/`form_with` block — not from a standalone Turbo Stream render.

**Fix:** Wrapped the upload widget block with `local_assigns.key?(:form)`. When re-rendered via Turbo Stream, the upload widget is skipped (it's already on the page from the initial form render). When rendered inside the edit form, `form` is passed and the widget renders normally.

## Files Changed

| File | Change |
|------|--------|
| `app/packs/startups/kpis/controllers/kpis_controller.rb` | Added `format.turbo_stream` to `approve` and `reject` with scoped stats |
| `app/packs/startups/kpis/views/kpi_reports/_grid_view_table.html.erb` | Added `id` to KPI cell div, removed `turbo: false` from buttons |
| `app/packs/startups/kpis/views/kpi_reports/_unapproved_stats.html.erb` | Added `id="kpi_unapproved_stats"` to wrapper div |
| `app/javascript/controllers/kpi_rejection_tracker_controller.js` | Added `updateBadge()` call after sessionStorage save |
| `app/packs/startups/kpis/views/kpi_reports/_kpi_file_list.html.erb` | Guarded `file_fields` with `local_assigns.key?(:form)` |

## Turbo Stream Response Flow

```
User clicks Reject → confirm_controller.js shows modal
  → User clicks Proceed
    → kpi-rejection-tracker captures KPI data to sessionStorage (if portco flow)
    → kpi-rejection-tracker updates badge count
    → #confirm_submit form submits via Turbo fetch
      → KpisController#reject runs
        → Destroys the KPI
        → Sets params[:portfolio_company_id] for scoped stats
        → Returns Turbo Stream:
          1. turbo_stream.replace("kpi_cell_123") → cell becomes "N/A"
          2. turbo_stream.replace("kpi_unapproved_stats") → stats refresh
```

## Query Optimizations

No new queries introduced. The stats partial (`_unapproved_stats`) runs the same 5 count queries it always did — the only change is that `params[:portfolio_company_id]` is now correctly set, so the `WHERE portfolio_company_id = ?` clause is applied (previously it was missing, causing an unscoped count across all portfolio companies).

No N+1 risk. The Turbo Stream response renders at most two elements: a static HTML string and one partial with 5 count queries.

## Testing

- Tested locally on dev server with Iron13 portfolio company (entity 892, portfolio_company 1749)
- Verified: reject removes cell inline, shows N/A, stats update with correct scoped count
- Approve shows the approved value inline: `features/startups/kpi_approval.feature`, "Approving an individual KPI"
- Verified: no full page reload on either action
- Verified: scroll position and filters preserved
- Verified: KPI file reorder works after the `form` guard fix
- Rejection tracker badge tested separately (requires `enable_portco_upload=true`)
