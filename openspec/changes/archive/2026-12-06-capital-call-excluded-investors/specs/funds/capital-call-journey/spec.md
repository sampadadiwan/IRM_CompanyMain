# Spec Delta

## MODIFIED Requirements

### Requirement: Seeded journeys
Each entity with funds SHALL have two capital call journey templates, "Capital Call — Full: Notify
Investors" and "Capital Call — Light: Record Only", each with a description of every step. One of them SHALL
be the entity's default for new capital calls, Full unless the admin chooses Light. Calls created by the
call importer SHALL get Light by default (a second, higher-priority auto-assign rule), because they are
usually historical and are never approved or notified in the app. Seeding SHALL be idempotent and SHALL NOT
overwrite a template an admin has edited.

The Full journey steps, in order:

| # | Step | Kind | Passes when | Not applicable when | Unlocks |
|---|---|---|---|---|---|
| 1 | Create remittances | system | generated calls: every commitment in the call's closes with a positive committed amount, other than investors excluded from the call, has a remittance; uploaded calls: the call has remittances and every import that created them has finished without errors. After a figures change, a successful Recompute Call must also have run since | — | — |
| 2 | Add call notice template | system | the fund has a call notice template (commitment templates only override it by name) | notices not applicable | — |
| 3 | Generate notices | system | every notifiable remittance has a generated notice (an investor with unverified KYC gets none while the call notice template is set to "Generate only when KYC is verified", so the task stays current and says so; with that setting unticked the investor gets a notice) | notices not applicable | — |
| 4 | Approve notices | system | no generated notice on the call is unapproved | notices not applicable | — |
| 5 | Review email | acknowledge | confirmed after the call email template last changed | notices not applicable, or Send notices has passed | — |
| 6 | Check preview | acknowledge | confirmed after the call email template last changed | notices not applicable, or Send notices has passed | — |
| 7 | Approve call | system | the call is approved | the call was imported | Approve |
| 8 | Send notices | system | no notifiable remittance is unsent | notices not applicable | Send Notification |
| 9 | Collect payments | system | total collected ≥ total called | — | — |
| 10 | Verify remittances | system | every remittance is verified | — | — |
| 11 | Allocate units | system | every verified remittance has fund units | the call has no unit prices | — |

"Notices not applicable" means the call was imported or is set to not send notifications. "Notifiable"
excludes remittances whose commitment is set to skip document generation.

The Light journey steps, in order: Create remittances, Collect payments, Verify remittances, Allocate units,
with the same rules.

#### Scenario: Seeding a new entity
- **WHEN** the rollout task or entity setup runs for an entity with no journey templates
- **THEN** both templates exist with the steps above, Full is the default, and each step has an owner of "call creator"

#### Scenario: Imported calls get Light
- **WHEN** a call is created by the call importer in a seeded entity
- **THEN** it gets the Light journey, not Full

#### Scenario: Re-running seeding
- **WHEN** seeding runs again after an admin added a CFO sign-off step to Full
- **THEN** no template is duplicated and the admin's step is kept

#### Scenario: Unticked notice template passes for unverified investors
- **WHEN** notices are generated for a call whose notice template is unticked, while 2 investors on the call have unverified KYC
- **THEN** those 2 investors get notices and "Generate notices" passes with "<n> notices generated"

#### Scenario: Excluded investors are not waited for
- **WHEN** a generated call over A, B, C and D excludes C, and A, B and D have remittances
- **THEN** "Create remittances" passes with "3 remittances created"
