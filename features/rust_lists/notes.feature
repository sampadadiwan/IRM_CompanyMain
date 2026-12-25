# The firm-wide Notes list. The note form: features/core/note_form_popup.feature
# Runs on either app: bundle exec cucumber features/rust_lists/notes.feature, or the same with RUST=true (see funds.feature)
@core
Feature: Notes list
  The Notes list shows the notes a user may see, newest first, with search, sorting and pages.

  Background:
    Given Im logged in as a user "" for an entity "entity_type=Investment Fund;currency=INR"
    And the user has role "company_admin"
    And my name on the core lists is "Meera Shah"
    And the core lists have these stakeholders:
      | name           | category      | city   | tags |
      | Banyan Trust   | Lead Investor | Pune   |      |
      | Cedar Partners | Co-Investor   | Mumbai |      |
    And the core lists have these notes:
      | for            | by       | details          | tags    | on |
      | Banyan Trust   | me       | Asked for a call | mild    | -2 |
      | Cedar Partners | Asha Rao | Signed the terms | zealous | -1 |
      | Banyan Trust   | Asha Rao | Wants the report | active  | -3 |

  Scenario: A company admin sees every note of the firm, sorts and searches them
    Given another firm has the core note "Someone elses note"
    And the search box can find every "Note"
    When I open the "/notes" page
    Then the page should come from the app being tested
    And the "notes" table headings should be "For, User, With, On, Tags, Details"
    And the "notes" list should show "Signed the terms, Asked for a call, Wants the report" in this order
    And the "notes" list should have 3 rows
    And the row "Signed the terms" of the "notes" list should say "Cedar Partners, Asha Rao, zealous"
    And the row "Signed the terms" of the "notes" list should have the buttons "Edit, Show"
    When I sort the "notes" list with its "On" link
    Then the "notes" list should show "Wants the report, Asked for a call, Signed the terms" in this order
    When I sort the "notes" list with its "Tags" link
    Then the "notes" list should show "Wants the report, Asked for a call, Signed the terms" in this order
    When I sort the "notes" list with its "Tags" link
    Then the "notes" list should show "Signed the terms, Asked for a call, Wants the report" in this order
    When I open the "/notes" page
    And I search the table for "terms"
    Then the "notes" list should show "Signed the terms" and not "Asked for a call, Wants the report"

  Scenario: An employee sees only the notes they wrote
    Given I am signed in as a plain employee of my firm
    And the core lists have these notes:
      | for            | by | details      | tags | on |
      | Cedar Partners | me | My own notes | mine | -5 |
    When I open the "/notes" page
    Then the page should come from the app being tested
    And the "notes" list should have 1 row
    And the row "My own notes" of the "notes" list should have the buttons "Show"

  Scenario: More notes than fit on one page
    Given the core lists have 9 more notes
    When I open the "/notes" page
    Then the "notes" list should have 10 rows
    When I open page 2 with the list's page links
    Then the "notes" list should have 2 rows
