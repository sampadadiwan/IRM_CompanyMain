# Tasks

> **Phase gate:** a phase ends with UI review, N+1 check and a green run. Don't start the next one before all three.
> Runs use `pcuc -n 4` in the background; no code edits during a run. Files are in the [LLD file map](lld.md#file-map).

## 1. Connect the workspace

- [x] 1.1 Append `granola` to `enabled_integrations`; add `connect_by_key?`; register provider, mock and client in the fixed tables — verify `bin/rails runner 'p IntegrationProviders.fetch("granola").label'`
- [x] 1.2 `GranolaClient` (two GETs, error mapping, spacing) and `GranolaMockApi` with schema, seed and contracts — verify `features/integrations/simulator_contracts.feature`
- [x] 1.3 `GranolaProvider` connect and reconnect, simulated grant — verify a dry run of `integrations:simulate:connect[granola,<entity>]`
- [x] 1.4 `GranolaConnectionsController`, key form, routes, catalogue card, Reconnect link — verify `bin/rails routes -g granola`
- [x] 1.5 About text, `docs/modules/integrations/live_testing/granola.md`, connector rows in the architecture doc and README; user guide "Connecting Granola" — verify `UserGuideLint`
- [x] 1.6 Write `features/integrations/granola_connect.feature` (H7, H9, E11, E12, E22, X1, X3, X9) and the X2, X8 rows of `features/security/granola_security.feature`
- [x] 1.7 UI review against *Screen standards*
- [x] 1.8 N+1 check under Prosopite
- [x] 1.9 Run both features plus `simulators.feature` green

## 2. Read, match and file

- [x] 2.1 `ignored` status; `GranolaMeetingStore` — verify saving the same payload twice gives one row
- [x] 2.2 `GranolaMeetingMatch` — verify in `rails runner` that a known contact gives one investor
- [x] 2.3 `GranolaNoteFiler.file!` with links, fingerprint and last interaction — verify a second call creates nothing
- [x] 2.4 `GranolaSync`: paging, limit, read point, counts — verify Activity on a simulated connection
- [ ] 2.5 With a real test key, settle [open questions](design.md#risks-and-open-questions) 1 and 2 and record the answers there. Needs a Granola test account
- [x] 2.6 User guide "How meetings are matched" — verify `UserGuideLint`
- [x] 2.7 Write `features/integrations/granola_sync.feature` (H2, H3, E2–E5, E13–E18, X10)
- [x] 2.8 UI review: no screens changed in this phase
- [x] 2.9 N+1 check under Prosopite
- [x] 2.10 Run the feature green

## 3. Review page

- [x] 3.1 `GranolaMeetingPolicy` and `GranolaMeetingsController` — verify routes
- [x] 3.2 Page, rows, streams, empty states, menu link, and the **Meetings** tab on the connection page — verify filing removes the row without a reload
- [x] 3.3 `GranolaRematchJob` — verify it leaves unmatched rows ignored
- [x] 3.4 User guide "Reviewing meetings" — verify `UserGuideLint`
- [x] 3.5 Write `features/integrations/granola_review.feature` (H4, H5, E8, E9, E19, E21, X7, X11, query budget) and security row X6
- [x] 3.6 UI review against Needs Filing
- [x] 3.7 N+1 check under Prosopite
- [x] 3.8 Run both features green

## 4. Updates and health

- [x] 4.1 `GranolaNoteFiler.refresh!` — verify an edited note is skipped
- [x] 4.2 Plain refusal reason in `IntegrationPassJob` — verify `pull_passes.feature` still passes
- [x] 4.3 User guide "When Granola changes a meeting" and troubleshooting — verify `UserGuideLint`
- [x] 4.4 Write `features/integrations/granola_updates.feature` (H6, E6, E7, E24, E26, X4, X5, X12, X15)
- [x] 4.5 UI review of the health banner
- [x] 4.6 N+1 check under Prosopite
- [x] 4.7 Run the feature and `pull_passes.feature` green

## 5. Personal connections

- [x] 5.1 `User` owner kind and alert recipients on `IntegrationConnection` — verify an owner from another firm is refused
- [x] 5.2 Owner rule and scope in `IntegrationConnectionPolicy` — verify a non-admin's scope returns only their own
- [x] 5.3 Profile card with the privacy warning; breadcrumbs for a non-admin — verify both roles
- [x] 5.4 Take-over in `GranolaMeetingStore` — verify deleted-note links are carried over
- [x] 5.5 User guide "Connecting your own account" — verify `UserGuideLint`
- [x] 5.6 Write `features/integrations/granola_personal.feature` (H1, H8, E1, E10, E20, E23, E25, E27, E28) and security rows X13, X14
- [x] 5.7 UI review of the profile card
- [x] 5.8 N+1 check under Prosopite
- [x] 5.9 Run them plus `connections.feature` and `features/security/integrations_access.feature` green

## 6. Whole-change checks

- [x] 6.0 Independent code review of the whole diff; fix what it finds (E23–E26, X15, X14 extended)
- [x] 6.1 Coverage: every ID in business-rules.md has exactly one `# <ID> —` scenario, and the reverse
- [x] 6.2 Security: all 24 design rows hold; Brakeman and bundler-audit clean
- [x] 6.3 Write `post_deploy_steps/granola-notes-sync.md`; run `bin/rails post_deploy:lint` and `features/core/post_deploy_steps.feature` green
- [ ] 6.4 (QA, not the apply agent) Run [qa-checklist.md](qa-checklist.md) on staging and record the sign-off
