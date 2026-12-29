# The rule library (/compliance/packs), on Rails or with RUST=true on the Rust app: see funds.feature.
# After a filter this page shows no Clear link (the panel is outside the part that is redrawn), so the list is opened again.
@core
Feature: Compliance packs list
  The rule library shows the firm's own packs and those CapHive has published.

  Background:
    Given Im logged in as a user "" for an entity "entity_type=Investment Fund;currency=INR"
    And the user has role "company_admin"
    And my firm monitors the funds "Growth Fund I" with the pack "House Rules"
    And my firm has the compliance pack "Board Rules" of the regime "Internal"
    And CapHive has the published pack "SEBI Limits" and the draft pack "Unfinished Limits"

  Scenario: A company admin reads, sorts, searches and filters
    Given another firm has the compliance pack "Outside Rules" of the regime "Internal"
    When I open the "/compliance/packs" page
    Then the page should come from the app being tested
    And the "compliance_packs" table headings should be "Pack, Regime, Owner, Latest version, Status"
    And the "compliance_packs" list should have the rows "Board Rules, House Rules, SEBI Limits" in this order
    And in the "compliance_packs" list the row "SEBI Limits" should have "CapHive — locked" under "Owner"
    And in the "compliance_packs" list the row "House Rules" should have "Entity pack" under "Owner"
    And I should see the "New entity pack" button above the list
    And the row "House Rules" of the "compliance_packs" list should have the buttons "View"
    # Sort, both ways
    When I sort the "compliance_packs" list with its "Regime" link
    Then the "compliance_packs" list should have the rows "House Rules, Board Rules, SEBI Limits" in this order
    When I sort the "compliance_packs" list with its "Regime" link
    Then the "compliance_packs" list should have the rows "SEBI Limits, Board Rules, House Rules" in this order
    # The search box reads the name and the regime
    When I search the table for "internal"
    Then the "compliance_packs" list should have the rows "Board Rules" in any order
    When I open the "/compliance/packs?filter=true" page
    And I filter the list where "name" "cont" "Rules"
    Then the "compliance_packs" list should have the rows "Board Rules, House Rules" in any order
    And the page should come from the app being tested
    When I open the "/compliance/packs" page
    Then the "compliance_packs" list should have the rows "Board Rules, House Rules, SEBI Limits" in any order

  Scenario: Change the columns, and more packs than fit on one page
    Given my firm has 9 draft compliance packs
    When I open the "/compliance/packs" page
    Then the "compliance_packs" list should have 10 rows
    When I open page 2 with the list's page links
    Then the "compliance_packs" list should have 2 rows
    When I open the "/compliance/packs" page
    And I open the columns panel
    And I remove the column "regime"
    And I save the columns
    Then the "compliance_packs" table headings should be "Pack, Owner, Latest version, Status"
    When I open the "/compliance/packs" page
    Then the page should come from the app being tested
    And the "compliance_packs" table headings should be "Pack, Owner, Latest version, Status"

  Scenario: An employee reads the library but adds no pack
    Given I am signed in as a plain employee of my firm
    When I open the "/compliance/packs" page
    Then the page should come from the app being tested
    And the "compliance_packs" list should have the rows "Board Rules, House Rules, SEBI Limits" in this order
    And the row "House Rules" of the "compliance_packs" list should have the buttons "View"
    And I should not see the "New entity pack" button above the list
