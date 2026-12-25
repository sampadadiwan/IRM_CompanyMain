# The facts to confirm (/compliance/facts), on Rails or with RUST=true on the Rust app: see funds.feature.
# Not here: reading a document, confirming and correcting facts (features/funds/compliance/document_content_checks.feature).
# After a filter this page shows no Clear link (the panel is outside the part that is redrawn), so the list is opened again.
@core
Feature: Compliance facts list
  The list shows the documents the AI has read whose facts still wait for a person.

  Background:
    Given Im logged in as a user "" for an entity "entity_type=Investment Fund;currency=INR"
    And the user has role "company_admin"
    And my firm monitors the funds "Growth Fund I, Income Fund" with the pack "House Rules"
    And the AI read these documents:
      | fund          | document       | input        | days ago | confirmed |
      | Growth Fund I | Acme memo      | ic_note      | 4        | no        |
      | Income Fund   | Zenith memo    | valuation    | 2        | no        |
      | Income Fund   | Settled memo   | ic_note      | 1        | yes       |

  Scenario: A company admin reads, sorts, searches and filters
    Given another firm monitors the funds "Someone Elses Fund" with the pack "Outside Rules"
    And the AI read these documents:
      | fund               | document     | input   | days ago | confirmed |
      | Someone Elses Fund | Outside memo | ic_note | 1        | no        |
    When I open the "/compliance/facts" page
    Then the page should come from the app being tested
    And the "document_readings" table headings should be "Document, Input, Status, Read on, Waiting since"
    # The last read comes first; a document whose facts are all confirmed is not listed
    And the "document_readings" list should have the rows "Zenith memo, Acme memo" in this order
    And in the "document_readings" list the row "Acme memo" should have "Ic note" under "Input"
    And in the "document_readings" list the row "Acme memo" should have "AI-read — 1 fact to confirm" under "Status"
    And the row "Acme memo" of the "document_readings" list should have the buttons "View"
    # Sort, both ways
    When I sort the "document_readings" list with its "Input" link
    Then the "document_readings" list should have the rows "Acme memo, Zenith memo" in this order
    When I sort the "document_readings" list with its "Input" link
    Then the "document_readings" list should have the rows "Zenith memo, Acme memo" in this order
    # The search box reads the document's name and the input
    When I search the table for "acme"
    Then the "document_readings" list should have the rows "Acme memo" in any order
    When I open the "/compliance/facts?filter=true" page
    And I filter the list where "input_key" "eq" "valuation"
    Then the "document_readings" list should have the rows "Zenith memo" in any order
    And the page should come from the app being tested
    When I open the "/compliance/facts" page
    Then the "document_readings" list should have the rows "Zenith memo, Acme memo" in any order

  Scenario: Change the columns
    When I open the "/compliance/facts" page
    And I open the columns panel
    And I remove the column "sent_at"
    And I save the columns
    Then the "document_readings" table headings should be "Document, Input, Status, Waiting since"
    When I open the "/compliance/facts" page
    Then the page should come from the app being tested
    And the "document_readings" table headings should be "Document, Input, Status, Waiting since"

  Scenario: An employee sees only the documents of the funds they were given
    Given I am signed in as a plain employee of my firm
    And I was given access to the fund "Income Fund" to look only
    When I open the "/compliance/facts" page
    # Who may open a document depends on its owner's rules, which the Rust app leaves to Rails
    Then the page should come from Rails
    And the "document_readings" list should have the rows "Zenith memo" in any order
    And the row "Zenith memo" of the "document_readings" list should have the buttons "View"
