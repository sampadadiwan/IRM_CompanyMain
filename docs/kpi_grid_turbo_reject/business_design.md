# KPI Grid View — Inline Approve/Reject

## Purpose

When a fund manager reviews KPIs on the grid view and approves or rejects individual values, the page previously performed a **full reload**. This discarded the user's scroll position, any active filters, and the current grid state — forcing them to re-navigate to where they were.

This change makes approve and reject work **inline**: the KPI cell updates on the spot and the stats cards refresh, all without leaving the page.

## User Stories

1. **As a fund manager**, I want to reject a pending KPI on the grid view and have the cell show "N/A" immediately, so I can continue reviewing adjacent KPIs without losing my place.

2. **As a fund manager**, I want to approve a pending KPI and see the cell update and the "Total Unapproved" count decrease, without the page reloading and resetting my filters.

3. **As a fund manager**, I want the rejection tracker badge (portco flow) to update in real time as I reject KPIs, so I can review and send the rejection notification at the end of my session.

## UI Behavior

### Before (Bug)
- Click Approve or Reject on a KPI cell in the grid view
- Confirmation modal appears → click Proceed
- **Full page reload** — scroll resets to top, filters reset, grid state lost

### After (Fix)
- Click Approve or Reject on a KPI cell in the grid view
- Confirmation modal appears → click Proceed
- **Reject**: the cell content is replaced with "N/A" (no pending badge, no buttons, no yellow border)
- **Approve**: the cell shows the approved value (no pending badge, no buttons, no yellow border). If it replaced an earlier approved value, that old value is removed
- The stat cards at the top (Total Unapproved, Prev Year, This Month, This Qtr, This Year) update with the new counts
- Scroll position, filters, and grid state are all preserved
- If portco flow is enabled, the rejection tracker badge count updates immediately

## Additional Fix: KPI File Reorder Crash

A related bug was also fixed: clicking the up/down arrow to reorder KPI workbook files on the report edit page caused a server crash (`undefined local variable 'form'`). This was introduced in the multi-file upload feature and affected staging since Dec 18, 2026.

## Benefits

- Faster review workflow — no waiting for page reload between each approve/reject
- No lost context — filters, scroll position, and grid state are preserved
- Fewer server requests — Turbo Stream responses are smaller than full page renders
- File reorder on the edit page now works reliably
