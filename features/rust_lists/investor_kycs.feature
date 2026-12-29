# The KYCs list. The registry (CKYC, KRA) filters: features/kyc/registry_status_filters.feature. The Cards view is on a stakeholder's own page only
# Runs on either app: bundle exec cucumber features/rust_lists/investor_kycs.feature, or the same with RUST=true (see funds.feature)
@core
Feature: KYCs list
  The KYCs list shows the KYCs a user may see, with search, sorting, filters, columns and pages.

  Background:
    Given Im logged in as a user "" for an entity "entity_type=Investment Fund;currency=INR"
    And the user has role "company_admin"
    And the core lists have these KYCs:
      | stakeholder    | investing entity | completed | verified |
      | Banyan Trust   | Banyan Holdings  | yes       | yes      |
      | Cedar Partners | Cedar Family     | yes       | no       |
      | Acacia Capital | Acacia Ventures  | no        | no       |

  Scenario: A company admin sees the firm's KYCs, sorts, searches and filters them
    Given another firm has the core KYC "Someone Elses Entity"
    And the search box can find every "InvestorKyc"
    When I open the "/investor_kycs" page
    Then the page should come from the app being tested
    And the "investor_kycs" table headings should be "Investor, Investing Entity, Type, Completed, Kyc Verified, AML Status, Expired"
    And the "investor_kycs" list should have the rows "Banyan Trust, Cedar Partners, Acacia Capital" in any order
    And the row "Banyan Trust" of the "investor_kycs" list should say "Banyan Holdings, Yes"
    And the row "Banyan Trust" of the "investor_kycs" list should have the buttons "Show"
    And the row "Cedar Partners" of the "investor_kycs" list should have the buttons "Show, Update KYC"
    When I sort the "investor_kycs" list with its "Investing Entity" link
    Then the "investor_kycs" list should have the rows "Acacia Capital, Banyan Trust, Cedar Partners" in this order
    When I sort the "investor_kycs" list with its "Investing Entity" link
    Then the "investor_kycs" list should have the rows "Cedar Partners, Banyan Trust, Acacia Capital" in this order
    When I open the "/investor_kycs" page
    And I search the table for "Cedar"
    Then the "investor_kycs" list should have the rows "Cedar Partners" in any order
    When I open the "/investor_kycs?filter=true" page
    And I filter the list where "full_name" "cont" "Ventures"
    Then the "investor_kycs" list should have the rows "Acacia Capital" in any order
    And the page should come from the app being tested
    When I clear the list filter
    Then the "investor_kycs" list should have the rows "Banyan Trust, Cedar Partners, Acacia Capital" in any order

  Scenario: Change the columns
    Given my firm has no saved "InvestorKyc" columns
    When I open the "/investor_kycs" page
    And I open the columns panel
    And I remove the column "aml_status"
    And I save the columns
    Then the "investor_kycs" table headings should be "Investor, Investing Entity, Type, Completed, Kyc Verified, Expired"
    When I open the "/investor_kycs" page
    Then the page should come from the app being tested
    And the "investor_kycs" table headings should be "Investor, Investing Entity, Type, Completed, Kyc Verified, Expired"

  Scenario: An employee sees only the KYCs committed to their funds
    Given I am signed in as a plain employee of my firm
    And I was given a fund the KYC "Cedar Family" is committed to
    When I open the "/investor_kycs" page
    Then the page should come from the app being tested
    And the "investor_kycs" list should have the rows "Cedar Partners" in any order
    And the row "Cedar Partners" of the "investor_kycs" list should have the buttons "Show"
    And there should be no columns button

  Scenario: More KYCs than fit on one page
    Given the core lists have 9 more KYCs
    When I open the "/investor_kycs" page
    Then the "investor_kycs" list should have 10 rows
    When I open page 2 with the list's page links
    Then the "investor_kycs" list should have 2 rows
