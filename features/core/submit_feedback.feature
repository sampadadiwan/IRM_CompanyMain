@core
Feature: A clicked Save shows it is working
  Clicking Save gave no sign anything was happening until the next page arrived. Now the clicked button
  shows a spinner and is disabled while the form is being sent, on Turbo forms and on forms with Turbo off
  alike (custom/submit_feedback.js). Each save is held back in the browser so the busy state can be seen.

  Background:
    Given Im logged in as a user "" for an entity "name=SubmitFund;entity_type=Investment Fund;enable_funds=true"
    Given the user has role "company_admin"
    Given there is an existing fund "name=Submit Feedback Fund"
    Given there is an existing investor "investor_name=Submit Feedback Investor"
    Given there is an existing capital commitment "committed_amount=100000" for "Submit Feedback Fund" and "Submit Feedback Investor"

  # H1 — a Turbo form: spinner on the clicked button until the response is in, then the next page
  Scenario: Saving a Turbo form
    When I open the capital commitment edit page
    And the next save to the capital commitment is held back
    And I click the Save button
    Then the "Save" button shows it is saving
    When the held save goes through
    Then I should see "Capital commitment was successfully updated"

  # H2 — a form with Turbo off: spinner, buttons disabled and the loading tile until the next page loads
  Scenario: Saving a form with Turbo off
    When I visit the edit page for the investor
    And the next save to the investor is held back
    And I click the Save button
    Then the "Save" button shows it is saving
    And the page loading tile is showing
    When the held save goes through
    Then I should see "Stakeholder was successfully updated"

  # E1 — a submit stopped before it is sent (here by the form's own validation) leaves the button as it was
  Scenario: A save stopped by validation is not marked busy
    When I visit the edit page for the investor
    And I clear the stakeholder name
    And I click the Save button
    Then the "Save" button is not saving
