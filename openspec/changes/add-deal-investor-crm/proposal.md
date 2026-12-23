# Deal investor CRM: proposal

> Screens: [mocks](mocks/index.html) · Rules: [spec](specs/deals/deal-investor-crm/spec.md) · Choices: [design](design.md)

## Why

- The deal grid did not show what is planned next for an investor, or who had been forgotten.
- When an investor declined, nobody recorded why.
- **Bulk Nudge** showed a browser alert and sent nothing.

## What Changes

1. **Next Task** and **Due** columns in the deal grid, from the investor's open tasks.
2. **Decline reasons**: asked for when Status becomes Declined, with a chart. Each deal can have its own list.
3. **Bulk Nudge** previews, then emails each selected investor separately.
4. The task **Board** opens inside the investor's Tasks tab.

## Not included

Probability, expected close date, other deals tab, contact roles, activity feed, data room engagement, soft-circle
tracking and AI brief: only if a client asks (decided 2026-12-23).

## Workflow Journey

```mermaid
flowchart LR
    A[Open the deal grid] --> B{Next Task empty<br/>or overdue?}
    B -- yes --> C[Add or do the task]
    A -- quiet investors --> D[Tick and Bulk Nudge]
    D --> E[Check recipients, edit, send]
    A --> F[Status to Declined] --> G[Pick a reason] --> H[Decline Reasons chart]
```

## Impact

- New columns: `deal_investors.decline_reason`, `deal_investors.decline_comment`, `deals.decline_reasons`.
- After the migration, restart the app and Sidekiq.
