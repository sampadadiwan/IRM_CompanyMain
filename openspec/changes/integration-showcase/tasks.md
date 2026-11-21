# Tasks: M1 "Slack both ways"

> This change owns the showcase seed, the runner and the Scenarios tab. M1 also completes work in the
> sibling changes, in this order; each block ends green before the next starts. IDs: showcase H/E/X
> from design.md; others from their own business rules.

## 1. Showcase foundation (this change)

- [x] 1.1 Migration: `integration_showcases`, `integration_showcase_runs`; schema files.
- [x] 1.2 `IntegrationShowcase::Seed` (idempotent, normal services, simulated Slack + mirrored users). (H1, E1)
- [x] 1.3 Catalogue + Runner + step/result model; `available?` per scenario. (H2–H4, E2, X1)
- [x] 1.4 Scenarios tab (Simulators page), Prepare modal, Step / Run all / Reset. (H2, H3)
- [x] 1.5 `features/integrations/showcase.feature` + security feature; run green. (H1–H4, E1–E3, X1, X2)

## 2. Simulated-systems phase 2: console and faults (integration-simulated-systems tasks 2.x)

- [x] 2.1 Console (Channels, Messages, Users, API log, Faults, Reset), faults in the Slack mock.
- [x] 2.2 Scenario `access_removed_reconnect` becomes available; showcase H5 green.

## 3. integration-connections phases 2–3 (as needed for M1)

- [x] 3.1 Review phase 2/3 tasks against what's built; record adjustments in its design.
- [x] 3.2 Phase 2: sync-run lifecycle, delivery job, sweep, record links.
- [x] 3.3 Phase 3: events (call approved, remittance paid, distribution approved), Slack messages, investor-details opt-in.
- [x] 3.4 Scenarios `call_approved_to_slack`, `lp_pays_to_slack` available and green.

## 4. slack-capture with notes, tasks and events

- [x] 4.1 Update slack-capture: tasks and events built here (not a follow-up); simulator additions
      (Slack `users.info`, `views.open` mocks, User records, console "Save to CapHive" and slash box).
- [x] 4.2 Build slack-capture phases 1–2 plus tasks and events.
- [x] 4.3 Scenarios `slack_message_to_note`, `slack_command_to_task`, `slack_command_to_event` available and green.

## 5. M1 sign-off

- [x] 5.1 Full integrations suite green under Prosopite; rubocop clean.
- [ ] 5.2 Demo walkthrough on staging with a prepared firm; QA checklist.
