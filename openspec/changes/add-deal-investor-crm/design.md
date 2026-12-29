# Deal investor CRM: design

## Key concepts

| Term | Meaning |
|---|---|
| Next task | The investor's open task due first. Undated tasks come last. Not a stored field |
| Firm-only | Shown to the fund's staff, never to the investor (`DealInvestorPolicy#crm?`) |
| Nudge | An existing record (`Nudge`) that sends one email when saved |

## Decisions

| Problem | Decision | Why | Not chosen |
|---|---|---|---|
| Where a next step lives | Read it from Tasks | Tasks already have a due date, owner and done state | A new "next step" field to keep in step |
| Cost of the columns | `DealInvestorNextTasks`: 3 queries per grid, any size | Measured: 3 queries for 12 and for 247 investors | A lookup per row (N+1) |
| Asking for a reason | Only screens that show the field require it | Imports and other callers can still decline an investor | A rule on every save |
| Who is nudged | `Investor#notification_users(deal, with_tag: "Deal")` with emails on | Same rule as the deal's stage emails | `Nudge#pre_populate`, which copies in every employee |
| Board in the tab | `task-filter` loads the link into its own frame | The page has two frames called `tasks_frame` | Naming the frame for Turbo |

## Security

| Risk | Control |
|---|---|
| Investor reads the reason, comment or next task | Left out of the JSON, the side panel, the chart and the audit trail |
| Nudging another firm's investors | Needs `update?` on the deal; ids limited by policy scope and deal |
| Investors seeing each other | One email per investor |
| HTML typed into the message | Escaped before sending |

## Notifications

| Event | Email |
|---|---|
| Send Nudge | One per investor, through the existing `NudgeMailer` (unchanged) |
| Declining an investor | None |
| Moving a card on the board | None |

## Worked examples

All are scenarios in `features/startups/deals/deal_investor_crm.feature`.

| Id | Given | Then |
|---|---|---|
| H1 | Asha has 3 open tasks: 5 days late, due in 9 days, undated | Row shows the late one, "+2 more", "5 days overdue" |
| H2 | Asha set to Declined, "Timing" | Saved with the reason; the chart counts 1 |
| H3 | Asha has one contact with emails on, Birch has none | Asha emailed, Birch skipped |
| E1 | Decline cancelled | Status goes back to Active |
| E2 | Declined, then back to Active | Reason and comment cleared |
| E3 | 500-character comment over several lines | Saved: a line break counts once |
| X1 | Comment of 501 characters | Refused; the popup stays open and says why |
| X2 | Asha's own user opens the JSON or audit trail | No decline reason |
