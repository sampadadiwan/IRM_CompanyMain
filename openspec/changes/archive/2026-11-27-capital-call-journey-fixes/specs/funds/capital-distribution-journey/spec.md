# Spec Delta

## ADDED Requirements

### Requirement: Approve distribution step shows what the viewer can do
While the distribution's approve step is current, the panel SHALL show, for the viewing user:
- "Approve" when the user may approve the distribution (it runs the Actions menu's Approve and its confirmation);
- a greyed "Approve" with the Actions menu's reason, plus "Request approval", when the firm requires a second
  approver and the user is an approver who prepared the distribution;
- "Request approval" when the firm requires a second approver and the user may update the distribution but is
  not an approver;
- a greyed "Approve" with the tooltip "Needs the Approver role" when the firm does not require a second approver
  and the user may update the distribution but is not an approver;
- no approve control when the user may not update the distribution.

#### Scenario: Approver who may approve
- **WHEN** an approver who did not prepare the distribution views it while its approve step is current
- **THEN** the panel shows "Approve", and clicking it opens the Actions menu's approve confirmation

#### Scenario: Preparer with a second approver required
- **WHEN** the firm requires a second approver and the distribution's preparer, who is an approver, views it
- **THEN** the panel shows a greyed "Approve" with the same reason as the Actions menu, and "Request approval"

#### Scenario: Non-approver without a second approver required
- **WHEN** the firm does not require a second approver and an editor without the Approver role views the distribution
- **THEN** the panel shows a greyed "Approve" with the tooltip "Needs the Approver role"
