# Spec Delta

## ADDED Requirements

### Requirement: Approve warnings stay short and never fail an approval
The "call notices not generated" approval check SHALL name each investor whose remittances have no
generated notice once, in alphabetical order, and at most 10 of them; when more investors are missing
notices it SHALL name the first 10 followed by "and N more", where N is the number of investors not
named. The "investors without notification subscribers" check SHALL keep the same 10-name limit.

Every message shown on the call page after a single-call Approve SHALL be at most 500 characters.
This covers the success message with its warnings, the refusal when a check is a blocker, and the
failure message. A longer message SHALL be cut to 500 characters ending in "...". This SHALL hold
for an entity's own wording of a check and for a warning the entity has turned into a blocker.

Approving a call SHALL never end on an error page because of the length of a warning or blocker
message. A call that was approved SHALL show the call page with the success message.

#### Scenario: Investor with several remittances missing notices is named once
- **WHEN** an investor has two commitments on a call and neither remittance has a generated notice
- **THEN** the "call notices not generated" warning names that investor once

#### Scenario: More than ten investors missing notices
- **WHEN** 13 investors on a call have remittances with no generated notice
- **THEN** the warning names the first 10 investors in alphabetical order followed by "and 3 more", and does not name the 11th

#### Scenario: Exactly ten investors missing notices
- **WHEN** 10 investors on a call have remittances with no generated notice
- **THEN** the warning names all 10 and does not say "more"

#### Scenario: Approving a call whose warnings are long
- **WHEN** an approver confirms Approve on a call whose warnings together are longer than 500 characters
- **THEN** the call is approved, the call page is shown with "Capital call was successfully approved." and the message is at most 500 characters ending in "..."

#### Scenario: Short warnings are shown in full
- **WHEN** an approver confirms Approve on a call whose only warning names 3 investors
- **THEN** the success message shows the whole warning, unchanged

#### Scenario: Entity has reworded a warning at great length
- **WHEN** an entity's wording of the "call notices not generated" check is 5,000 characters and an approver confirms Approve
- **THEN** the call is approved and the call page shows a success message of at most 500 characters

#### Scenario: Entity has turned the warning into a blocker
- **WHEN** an entity has made "call notices not generated" a blocker and an approve request for a call with 24 investors missing notices reaches CapHive (a direct request, or the dialog was opened before the check started firing)
- **THEN** approval is refused, the call page shows a refusal message of at most 500 characters, and the call stays unapproved
