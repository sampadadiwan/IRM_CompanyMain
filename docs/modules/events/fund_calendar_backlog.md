# Fund calendar - backlog

Ideas agreed for later, not yet built. The fund calendar today: events on any record, fund
deadlines from capital calls, distributions, side letter obligations and compliance
(`FundDeadlines`), the breadcrumb badge and **Manage → Calendar** on fund pages, the personal
.ics subscription, the weekly digest section and the `list_fund_events` /
`list_fund_deadlines` AI tools. User guide: `docs/user_guides/events_calendar_user_guide.md`.

## Let an event fulfil an obligation or evidence a compliance duty

*Agreed 2026-11-19 as "item 6" of the side letter / compliance integration; deferred.*

**Idea.** Link an event to the side letter obligation it satisfies (e.g. the LP call that fulfils
a "quarterly call with Investor X" clause). After the event, a **Mark fulfilled** button in its
popup records the fulfilment with the event as evidence. The same for a compliance duty that a
meeting evidences (e.g. a required quarterly IC meeting): **Mark duty done** with the event as the
note / evidence.

**Why deferred.** It writes into the obligation and compliance lifecycles, which have their own
rules, so it needs its own design rather than riding on the calendar work:

- Obligations: fulfilment is recorded today when a task owned by the obligation is completed
  (`Task#register_owner_interaction` → `SideLetterObligation#register_task_completion` →
  `ObligationFulfillment`). An event-driven fulfilment must go through the same path (or complete
  the matching task) so the audit row, one-time closure and next-due-date roll-forward stay in one
  place. Decide: does fulfilling from an event also close the occurrence's task?
- Compliance duties: `ComplianceDutyComplete` requires evidence for some duties
  (`evidence_required?`) and is editor-only. Decide what counts as evidence when it comes from an
  event (the event itself, its attachments, or a generated note).
- Permissions: only users who may fulfil the obligation / complete the duty should see the button.
- Linking: an `event_links` (event ↔ obligation / duty) join, or a polymorphic `subject` on the
  event; the popup needs a picker limited to the event's fund.

**Open questions.** Should creating an event from an obligation's remind-me icon pre-link it?
Should the weekly digest show "events this week that would fulfil an obligation"?
