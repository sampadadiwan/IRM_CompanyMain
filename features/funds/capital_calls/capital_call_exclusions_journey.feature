# Excluded investors in a capital call — phase 3: journey, notices and later changes.
# Worked examples: openspec/changes/capital-call-excluded-investors/business-rules.md §5
@funds
Feature: Excluded investors through the call's life

  Background:
    Given Im logged in as a user "" for an entity "entity_type=Investment Fund;enable_funds=true;currency=INR"
    And the user has role "company_admin"
    And the Acme exclusions fund

  # H13 — Happy path: the journey's "Create remittances" passes without waiting for the excluded investor
  @rack_test
  Scenario: Journey does not wait for excluded investors
    Given the entity's capital call journeys are seeded
    When an exclusions call "basis=commitment;pct=10;excluded=C;cover=on" is created
    And the call's journey is evaluated
    Then the call's journey should show:
      | task               | status | message                |
      | Create remittances | passed | 3 remittances created  |

  # H14 — Happy path: a commitment added later gets its share from the call's allocation; the others are unchanged
  @rack_test
  Scenario: Commitment added after the call
    When an exclusions call "basis=commitment;pct=10;excluded=C;cover=on" is created
    And commitment "E" of "20" named "Esha Capital" joins the "First Close" later
    Then the remittances are "A=5.00,B=3.75,C=none,D=1.25,E=2.40"

  # E24 — Edge case: Recompute Call after the new commitment spreads C's share over everyone, E included
  @rack_test
  Scenario: Recompute after a new commitment
    When an exclusions call "basis=commitment;pct=10;excluded=C;cover=on" is created
    And commitment "E" of "20" named "Esha Capital" joins the "First Close" later
    And the call is recomputed
    Then the remittances are "A=4.80,B=3.60,C=none,D=1.20,E=2.40"
    And the call summary has target "12.00", called "12.00" and 0 passes

  # E25 — Edge case: notices and reminders reach A, B and D; C's contact gets nothing
  @rack_test
  Scenario: No notice or reminder for the excluded investor
    Given every exclusions investor has a contact who receives capital call notices
    When an exclusions call "basis=commitment;pct=10;excluded=C;cover=on" is created
    And the call is approved and its notices and reminders are sent
    Then "A|B|D" received call notices
    And "C" received nothing

  # E26 — Edge case: an investor's own remittance card never names other investors
  Scenario: Investor view of the breakdown card
    Given every exclusions investor has a contact who receives capital call notices
    And earlier calls of "A=20,B=15,D=9.45"
    When an exclusions call "basis=commitment;pct=10;excluded=C;cover=on" is created
    And "B"'s contact opens their remittance
    Then the remittance shows the line "+ Share of excluded investors (other investors)"
    And the remittance does not name "Chitra Family Trust"
    And the remittance does not name "Dev Ventures"
