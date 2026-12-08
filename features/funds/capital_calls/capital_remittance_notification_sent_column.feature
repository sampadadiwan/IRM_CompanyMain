@funds @notification
Feature: Notification Sent column on remittance lists
  "Notification Sent" can be added from the columns panel of a remittance list, shows Yes / No and sorts.
  Worked examples H12, E23 in openspec/changes/capital-call-journey-fixes/business-rules.md#5-notification-sent-column--phase-2

  Background:
    Given Im logged in as a user "" for an entity "entity_type=Investment Fund;enable_funds=true;currency=INR"
    And the user has role "company_admin"
    And there is an existing investor "" with "1" users
    And there is an existing investor "" with "1" users
    And there is an existing investor "" with "1" users
    And there is an existing investor "" with "1" users
    And there is a fund "name=Alpha Fund I" for the entity
    And the investors are added to the fund
    And there are capital commitments of "orig_folio_committed_amount_cents=100000000" from each investor
    And there is a capital call "percentage_called=10"
    And the remittances of investors "1,3" on the call were sent the notice

  # H12 — Happy path: added from the columns panel, the column shows Yes for notified remittances and No for the rest
  Scenario: H12 Add Notification Sent from the columns panel
    Given my firm has no saved "CapitalRemittance" columns
    When I open the call's remittances list
    And I open the columns panel
    And I add the column "Notification Sent"
    And I save the columns
    Then the "capital_remittances" table headings should include "Notification Sent"
    And the "Notification Sent" column should show 2 "Yes" and 2 "No"

  # E23 — Edge case: sorting by the column puts the remittances not yet notified first
  Scenario: E23 Sort by Notification Sent
    Given my firm's "CapitalRemittance" columns are "investing_entity_name, folio_id, notification_sent"
    When I open the call's remittances list sorted by "notification_sent" "asc"
    Then the "Notification Sent" column should read "No, No, Yes, Yes" from the top
