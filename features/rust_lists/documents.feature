# The Documents page of the firm. One folder, its path and the document forms: features/documents/document_screens.feature
# Runs on either app: bundle exec cucumber features/rust_lists/documents.feature, or the same with RUST=true (see funds.feature)
# The page cannot be sorted: only a folder's own page starts DataTables
@core
Feature: Documents list
  The Documents page shows the firm's documents beside its folders, with search, filters and pages.

  Background:
    Given Im logged in as a user "" for an entity "entity_type=Investment Fund;currency=INR"
    And the user has role "company_admin"

  Scenario: A company admin sees the firm's documents, searches and filters them
    Given the core lists have these documents:
      | name            | folder  | tags  | date |
      | Banyan Report   | Reports | audit | -2   |
      | Cedar Agreement |         | legal | -1   |
      | Acacia Summary  | Reports | audit | -3   |
    And another firm has the core document "Someone Elses Document"
    When I open the "/documents" page
    Then the page should come from the app being tested
    And the "documents" table headings should be "Type, Name, Tags, Status, Date"
    And the "documents" list should show "Banyan Report, Cedar Agreement, Acacia Summary" and not "Someone Elses Document"
    And the row "Cedar Agreement" of the "documents" list should say "legal"
    And the row "Cedar Agreement" of the "documents" list should offer "Show, Edit, Delete" in its menu
    When I search the documents for "audit"
    Then the "documents" list should show "Banyan Report, Acacia Summary" and not "Cedar Agreement"
    When I search the documents for ""
    Then the "documents" list should show "Banyan Report, Cedar Agreement, Acacia Summary" and not "Someone Elses Document"
    When I open the "/documents?no_folders=true&filter=true" page
    And I filter the list where "name" "cont" "Acacia"
    Then the "documents" list should show "Acacia Summary" and not "Banyan Report, Cedar Agreement"
    And the page should come from the app being tested

  Scenario: More documents than fit on one page
    Given the core lists have 12 more documents
    When I open the "/documents" page
    Then the "documents" list should have 10 rows
    When I open page 2 with the list's page links
    Then the "documents" list should have 2 rows

  # The Rust app leaves the folders of anyone but a company admin to Rails
  Scenario: An employee does not see documents of folders they were not given
    Given the core lists have these documents:
      | name          | folder  | tags  | date |
      | Banyan Report | Reports | audit | -2   |
    And I am signed in as a plain employee of my firm
    When I open the "/documents" page
    Then the page should come from Rails
    And the "documents" list should show "" and not "Banyan Report"
