@funds @import @notification
Feature: Capital call notification decoupled from approval — approving and unapproving
  Approving a capital call and notifying investors about it are separate actions. Notifications
  are only ever sent for an approved call, sending is safe to repeat, and sandbox mode is called
  out before anything goes out. See docs/modules/funds/capital_call_notify_decoupling.md.

@import @doc_gen
Scenario: Approve popup hides the confirm text when blocked by unapproved call notices
  Given Im logged in as a user "" for an entity "entity_type=Investment Fund"
  Given the user has role "company_admin"
  Given the user has role "approver"
  Given the default validation rules are seeded
  Given there is a fund "name=SAAS Fund" for the entity
  And Given I upload an investors file for the fund
  Given the investors have approved investor access
  Given the fund has capital call template
  Given the investors are added to the fund
  And Given I upload "capital_commitments.xlsx" file for "Commitments" of the fund
  And Given the commitments have a cc "advisor@gmail.com"
  When I create a new capital call "percentage_called=20;call_basis=Percentage of Commitment"
  Then I should see the capital call details
  Given each investor has a "verified" kyc linked to the commitment
  And when the capital call docs are generated
  Then the generated doc must be attached to the capital remittances
  Then I should see the approve blocker without the approval confirmation text

@import
Scenario: Unapprove reverts an approved capital call and warns when remittances have already been notified
  Given Im logged in as a user "" for an entity "entity_type=Investment Fund"
  Given the user has role "company_admin"
  Given the user has role "approver"
  Given there is a fund "name=SAAS Fund" for the entity
  And Given I upload an investors file for the fund
  Given the investors have approved investor access
  Given the fund has capital call template
  Given the investors are added to the fund
  And Given I upload "capital_commitments.xlsx" file for "Commitments" of the fund
  And Given the commitments have a cc "advisor@gmail.com"
  When I create a new capital call "percentage_called=20;call_basis=Percentage of Commitment"
  Then I should see the capital call details
  Then when the capital call is approved
  Then the capital call notifications are sent
  Given I open the unapprove confirmation for the capital call
  Then the unapprove confirmation popup should contain "some remittances have already been notified"
  Given I confirm the unapprove action
  Then the capital call should no longer be approved

@import
Scenario: Unapprove warns when fund units have already been allocated
  Given Im logged in as a user "" for an entity "entity_type=Investment Fund"
  Given the user has role "company_admin"
  Given the user has role "approver"
  Given there is a fund "name=SAAS Fund" for the entity
  And Given I upload an investors file for the fund
  Given the investors have approved investor access
  Given the fund has capital call template
  Given the investors are added to the fund
  And Given I upload "capital_commitments.xlsx" file for "Commitments" of the fund
  And Given the commitments have a cc "advisor@gmail.com"
  When I create a new capital call "percentage_called=20;call_basis=Percentage of Commitment"
  Then I should see the capital call details
  Then when the capital call is approved
  Given the remittances has some units already allocated
  Given I open the unapprove confirmation for the capital call
  Then the unapprove confirmation popup should contain "fund units have already been allocated"
  Given I confirm the unapprove action
  Then the capital call should no longer be approved
