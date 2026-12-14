# Spec Delta

## MODIFIED Requirements

### Requirement: Evaluating a workflow from data
For a workflow containing at least one non-human step, the system SHALL determine the current step by
walking the snapshot steps in position order. A step SHALL be treated as:
- **not applicable** when its skip check is true;
- **passed** when its check passes (system), when its check fails in a way the check marks as reviewable and a
  still-valid review exists (system), when a still-valid confirmation exists (acknowledge), or when its votes
  have resolved to the passing state (human);
- **current** when it is the first step that is neither not applicable nor passed.

The instance SHALL be complete when no step is current. Each step's resulting status, status line and
action link SHALL be available for display.

#### Scenario: Several system steps pass at once
- **WHEN** at a call's first evaluation its remittances, template and notices are all already in place
- **THEN** the first three steps show as passed and the current step is "Approve notices"

#### Scenario: Skipped step does not block
- **WHEN** a step's skip check is true for the record
- **THEN** the step shows as not applicable with its reason and the next step can become current

#### Scenario: All steps passed
- **WHEN** every step is passed or not applicable
- **THEN** the instance is complete and records the completion time

#### Scenario: Human step after system steps
- **WHEN** an approver approves a human step and the following system steps already pass
- **THEN** the current step moves past all of them in the same action

#### Scenario: Reviewed failing system step
- **WHEN** a system step's check fails reviewably and a user reviewed it with a reason that is still valid
- **THEN** the step shows as passed and the following steps are evaluated as usual

## ADDED Requirements

### Requirement: Reviewing a failing system step
A system step's check MAY mark a failing result as reviewable. While such a step is current, a user allowed to
update the record SHALL be able to review it ("Mark reviewed") with a reason of 1 to 250 characters. The review
SHALL record the user, the time and the reason. The step SHALL then pass, and its status line SHALL read
"Reviewed by <name>: <check's status line> — <reason>" on hover and in the step's history.

A review SHALL count only while:
- it was given after the step was last invalidated; and
- the check reports no change to its evidence after the review (each reviewable check defines what counts as
  a change).

When a review stops counting, the step SHALL become current again with its check's status line, and a new
review SHALL be possible. While the step is invalidated and waiting for a refresh, no review SHALL be offered;
when the check's current result is a reviewable failure, the panel SHALL say "Mark reviewed is available after
<refresh action>". Recording a review SHALL stop the step waiting for a review before another request can see
it. A failing result the check does not
mark reviewable, and steps whose check never marks one, SHALL behave exactly as before.

#### Scenario: Review a failing step
- **WHEN** a user with update rights reviews a current, reviewably failing step with reason "Rohan Capital not in this call"
- **THEN** the step passes, and hovering it shows "Reviewed by <name>: 11 of 12 remittances created — Rohan Capital not in this call"

#### Scenario: Reason required
- **WHEN** a user submits a review with an empty reason, or one longer than 250 characters
- **THEN** nothing is recorded, the step stays current and the user is told the reason is required (or too long)

#### Scenario: Review not offered for a non-reviewable failure
- **WHEN** a step's check fails without marking the failure reviewable
- **THEN** the panel shows no Mark reviewed button, and a direct review request is refused without recording anything

#### Scenario: Review lapses on changed evidence
- **WHEN** after a review the check reports its evidence changed after the review time
- **THEN** the step is current again with the check's status line, and Mark reviewed is offered again

#### Scenario: Review lapses on invalidation
- **WHEN** an undoing action invalidates a reviewed step
- **THEN** the review no longer counts and the step is current with the invalidation reason

#### Scenario: Waiting for a refresh
- **WHEN** a reviewable step is invalidated, its refresh has not run since, and its check's current result is a reviewable failure
- **THEN** the panel shows the refresh action and "Mark reviewed is available after <refresh action>", and no Mark reviewed button

#### Scenario: Waiting for a refresh with nothing to review
- **WHEN** a reviewable step is invalidated, its refresh has not run since, and its check's current result passes or is not reviewable
- **THEN** the panel shows the refresh action and no review note

#### Scenario: Second review before the first one's evaluation
- **WHEN** a second review of the same step arrives after the first is recorded but before the journey is evaluated again
- **THEN** the second is refused with "This step is not waiting for a review." and the first review stays the only one

#### Scenario: User without update rights
- **WHEN** a user who may view but not update the record sends a review request directly
- **THEN** it is refused and nothing is recorded

### Requirement: Refresh action on an invalidated step
A check MAY name a refresh action: the action that renews its evidence after an invalidation. While a step is
invalidated and waiting for newer evidence, its panel button SHALL be that refresh action. A check that names
none SHALL keep today's button.

#### Scenario: Invalidated step offers its refresh
- **WHEN** a step whose check names "Recompute Call" as its refresh action is invalidated by a figures edit
- **THEN** the panel shows the invalidation reason and a "Recompute Call" button

#### Scenario: Check without a refresh action
- **WHEN** a step whose check names no refresh action is invalidated
- **THEN** the panel shows the invalidation reason and the same button as before this change
