@funds
Feature: Failing names and fix links
  A breach lists who fails, by how much, and opens the record to correct.
  Worked examples: openspec/changes/compliance-trust-and-daily-use/business-rules.md (group 5)

  Background:
    Given the Horizon compliance setup

  # H15 — Happy path: Kavya and Arun are below ₹1.00 cr; the button opens the commitment
  @javascript
  Scenario: H15 Names with fix links
    Given "Kavya Rao" commits only ₹0.50 cr to "Horizon Growth Fund I"
    And "Arun Mehta" commits only ₹0.60 cr to "Horizon Growth Fund I"
    When the nightly compliance run happens on "2026-12-26"
    And I am signed in to compliance as "Meera"
    And I open the item "Minimum investment per investor"
    Then who fails lists "Arun Mehta" off by "₹0.40 cr" with the button "Open commitment"
    And who fails lists "Kavya Rao" off by "₹0.50 cr" with the button "Open commitment"
    When I press the fix button of "Kavya Rao"
    Then the commitments page shows only "Kavya Rao"

  # H16 — Happy path: Kavya is accepted, Arun is new and first
  @javascript
  Scenario: H16 New and accepted marked
    Given "Kavya Rao" commits only ₹0.50 cr to "Horizon Growth Fund I"
    And "Aarav Shah" commits only ₹0.50 cr to "Horizon Growth Fund I"
    When the nightly compliance run happens on "2026-11-10"
    And the "Minimum investment per investor" breach is accepted on "2026-11-12" until "2027-02-10"
    And "Arun Mehta" commits only ₹0.60 cr to "Horizon Growth Fund I"
    And the nightly compliance run happens on "2026-12-26"
    And I am signed in to compliance as "Meera"
    And I open the item "Minimum investment per investor"
    Then who fails is, in order, "Arun Mehta: New; Aarav Shah: Accepted; Kavya Rao: Accepted"

  # E37 — Edge case: 35 fail: 20 rows, and the rest on demand
  @javascript
  Scenario: E37 More than 20
    Given 35 more investors commit only ₹0.50 cr to "Horizon Growth Fund I"
    When the nightly compliance run happens on "2026-12-26"
    And I am signed in to compliance as "Meera"
    And I open the item "Minimum investment per investor"
    Then who fails shows 20 names
    When I press "Show all 35"
    Then who fails shows 35 names

  # E38 — Edge case: a result stored before names were kept: the old layout, no error
  @javascript
  Scenario: E38 Result stored before this change
    Given "Kavya Rao" commits only ₹0.50 cr to "Horizon Growth Fund I"
    When the nightly compliance run happens on "2026-12-26"
    And the stored result of "Minimum investment per investor" has no names, as before this change
    And I am signed in to compliance as "Meera"
    And I open the item "Minimum investment per investor"
    Then the item has no Who fails list
    And the compliance page shows "Past the limit"

  # E39 — Edge case: an accepted investor is renamed: matched by record, so not new
  Scenario: E39 Investor renamed
    Given "Kavya Rao" commits only ₹0.50 cr to "Horizon Growth Fund I"
    When the nightly compliance run happens on "2026-11-10"
    And the "Minimum investment per investor" breach is accepted on "2026-11-12" until "2027-02-10"
    And the investor "Kavya Rao" is renamed "Kavya Rao Menon"
    And the nightly compliance run happens on "2026-12-26"
    Then the "Minimum investment per investor" breach is still accepted

  # E40 — Edge case: an investment without its IC note: the button opens the investment to upload it
  @javascript
  Scenario: E40 Missing signed document
    Given "Horizon Growth Fund I" also carries the fund agreement pack
    And "Horizon Growth Fund I" invested in "Orbit Health" on "2026-10-01" with no IC note
    When the nightly compliance run happens on "2026-12-26"
    And I am signed in to compliance as "Meera"
    And I open the item "IC note for every investment"
    Then who fails lists "Orbit Health" with the problem "Missing" and the button "Upload document"

  # X12 — Error case: the commitment was deleted after the run
  @javascript
  Scenario: X12 Record deleted since the run
    Given "Arun Mehta" commits only ₹0.60 cr to "Horizon Growth Fund I"
    When the nightly compliance run happens on "2026-12-26"
    And the commitment of "Arun Mehta" is deleted
    And I am signed in to compliance as "Meera"
    And I open the item "Minimum investment per investor"
    Then who fails lists "Arun Mehta" as "Deleted since this run"
