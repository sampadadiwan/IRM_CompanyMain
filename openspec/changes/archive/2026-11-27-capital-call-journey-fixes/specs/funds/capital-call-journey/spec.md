# Spec Delta

## ADDED Requirements

### Requirement: Reviewing missing remittances
On a generated call, "Create remittances" SHALL mark its failure reviewable when at least one remittance exists
and some expected remittances are missing. It SHALL NOT be reviewable when no remittance exists, or on an upload
call. A review SHALL stop counting when any remittance is created on the call after the review, or when the
call's figures (percentage, amount to be called, fund closes, call date) are edited. Deleting a remittance after
a review SHALL NOT end it. The step's refresh action SHALL be "Recompute Call".

#### Scenario: Accept a deliberate shortfall
- **WHEN** a generated call expects 12 remittances, 11 exist, and a user marks "Create remittances" reviewed with "Rohan Capital not in this call"
- **THEN** the step passes as "Reviewed by <name>: 11 of 12 remittances created — Rohan Capital not in this call" and the journey moves to the next step

#### Scenario: New remittance ends the review
- **WHEN** after the review a new commitment joins the call's closes and its remittance is created
- **THEN** "Create remittances" is current again with "12 of 13 remittances created"

#### Scenario: Deleting another remittance keeps the review
- **WHEN** after the review another remittance on the call is deleted
- **THEN** "Create remittances" stays passed

#### Scenario: Figures edit ends the review
- **WHEN** after the review the call's percentage is edited
- **THEN** "Create remittances" is current with "Remittances were calculated before the call figures changed — recompute" and a "Recompute Call" button, and adds "Mark reviewed is available after Recompute Call" only while a remittance is still missing

#### Scenario: A late commitment without a remittance ends the review
- **WHEN** after the review a new commitment joins the call and no remittance is created for it
- **THEN** "Create remittances" is current again with the new count, and Mark reviewed is offered again

#### Scenario: Editing a called investor's commitment keeps the review
- **WHEN** after the review a commitment that has its remittance is edited
- **THEN** "Create remittances" stays passed

#### Scenario: Missing remittances created later
- **WHEN** after the review the missing remittance is created and the call has 12 of 12
- **THEN** "Create remittances" passes on its own with "12 remittances created"

#### Scenario: Nothing created yet
- **WHEN** a generated call expects 12 remittances and none exist
- **THEN** "Create remittances" shows "0 of 12 remittances created" with no Mark reviewed button

#### Scenario: Upload call
- **WHEN** an upload call has no remittances
- **THEN** "Create remittances" shows "No remittances uploaded yet" with "Upload Remittances" and no Mark reviewed button

### Requirement: Create remittances button matches the problem
"Create remittances" SHALL offer the button that fixes its current problem: "Generate Remittances" when a
generated call has missing remittances, "Recompute Call" when the step is waiting for a recompute after a figures
edit, and "Upload Remittances" on an upload call (unchanged). Its help popup SHALL say that Generate Remittances
creates missing remittances and Recompute Call recalculates existing ones; it SHALL NOT say Recompute Call creates
remittances.

#### Scenario: Missing remittances
- **WHEN** "Create remittances" is current with "11 of 12 remittances created" on a generated call
- **THEN** the panel offers "Mark reviewed" and "Generate Remittances", and the Generate Remittances button opens the Actions menu item's confirmation

#### Scenario: Waiting for a recompute with nothing missing
- **WHEN** the call's amount is edited and every expected remittance exists
- **THEN** "Create remittances" is current with the recompute message and a "Recompute Call" button, and passes once Recompute Call finishes without errors

#### Scenario: Help popup
- **WHEN** the user opens the "Create remittances" step popup
- **THEN** it says Generate Remittances creates missing remittances and Recompute Call recalculates existing ones

### Requirement: Generate Remittances action
A generated (non-upload) call's Actions menu SHALL offer "Generate Remittances" to users who may update the call.
Its confirmation SHALL state how many remittances will be created ("This will create 1 missing remittance"), or
that none are missing. Confirming SHALL create, in the background, a remittance for every expected commitment
without one, and SHALL NOT change existing remittances. Upload calls SHALL NOT offer it, and a direct request for
an upload call, or by a user who may not update the call, SHALL be refused without creating anything.

#### Scenario: Create the missing remittance
- **WHEN** a call expects 12 remittances, 11 exist, and a user confirms Generate Remittances
- **THEN** the confirmation said "This will create 1 missing remittance", one remittance is created, the other 11 are unchanged, and "Create remittances" passes

#### Scenario: Nothing missing
- **WHEN** all 12 remittances exist and the user opens Generate Remittances
- **THEN** the confirmation says no remittances are missing, and confirming creates nothing

#### Scenario: Clicked twice
- **WHEN** the user confirms Generate Remittances twice before the first run finishes
- **THEN** each missing remittance is created once

#### Scenario: Upload call
- **WHEN** a user opens the Actions menu of an upload call
- **THEN** there is no Generate Remittances item, and a direct request is refused

#### Scenario: Read-only user
- **WHEN** a user who may view but not update the call sends a Generate Remittances request directly
- **THEN** it is refused and nothing is created

### Requirement: Approve call step shows what the viewer can do
While "Approve call" is current, the panel SHALL show, for the viewing user:
- "Approve" when the user may approve the call (it runs the Actions menu's Approve and its confirmation);
- a greyed "Approve" with the Actions menu's reason, plus "Request approval", when the firm requires a second
  approver and the user is an approver who prepared the call;
- "Request approval" when the firm requires a second approver and the user may update the call but is not an
  approver;
- a greyed "Approve" with the tooltip "Needs the Approver role" when the firm does not require a second approver
  and the user may update the call but is not an approver;
- no approve control when the user may not update the call.

#### Scenario: Approver who may approve
- **WHEN** an approver who did not prepare the call views it while "Approve call" is current
- **THEN** the panel shows "Approve", and clicking it opens the Actions menu's approve confirmation

#### Scenario: Preparer with a second approver required
- **WHEN** the firm requires a second approver and the call's preparer, who is an approver, views it
- **THEN** the panel shows a greyed "Approve" with the same reason as the Actions menu, and "Request approval"

#### Scenario: Non-approver with a second approver required
- **WHEN** the firm requires a second approver and an editor without the Approver role views the call
- **THEN** the panel shows "Request approval" and no Approve

#### Scenario: Non-approver without a second approver required
- **WHEN** the firm does not require a second approver and an editor without the Approver role views the call
- **THEN** the panel shows a greyed "Approve" with the tooltip "Needs the Approver role"

#### Scenario: Read-only viewer
- **WHEN** a user who may view but not update the call views it while "Approve call" is current
- **THEN** the panel shows the step's status line and no approve control
