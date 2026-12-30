# "Lock EOIs" and the opportunity's last date (inclusive) close an opportunity to expressions of interest:
# ExpressionOfInterestPolicy#open_to_new_eoi? / #change_amount?, InvestmentOpportunity#accepting_eois?
@funds
Feature: Closing an investment opportunity to expressions of interest
  Investors stop sending and resizing EOIs once it closes. The firm's staff may still record late ones,
  unless EOIs are locked.

  Background:
    Given Im logged in as a user "first_name=Ira" for an entity "name=Artha;entity_type=Investment Fund;enable_inv_opportunities=true"
    And the user has role "company_admin"
    And there is an investment_opportunity "company_name=Alpha IO"
    And there is an LP "Patel Family" of the opportunity with a signed-up user

  Scenario: On the last date an investor still sends an EOI
    Given the opportunity's last date is today
    Then the LP is offered New Interest on the Interests list
    When the LP sends an EOI of 2000000 from the Express Interest button
    Then the opportunity has 1 EOI

  Scenario: After the last date investors are refused but the firm's staff record a late EOI
    Given the opportunity's last date was yesterday
    When the LP opens the opportunity page
    Then the LP is not offered Express Interest
    When the LP opens the new EOI link of the opportunity
    Then I am denied access
    And the LP is not offered New Interest on the Interests list
    When I add an EOI of 2000000 from the opportunity's Interests tab
    Then the opportunity has 1 EOI

  Scenario: Lock EOIs refuses new EOIs from everyone
    When I lock EOIs from the opportunity page
    And the LP opens the opportunity page
    Then the LP is not offered Express Interest
    When the LP opens the new EOI link of the opportunity
    Then I am denied access
    When I open the opportunity's Interests tab as the firm
    Then I am not offered New Interest
    And the opportunity has 0 EOIs

  Scenario: A form opened before the lock cannot be saved after it
    Given the LP has the new EOI form open
    And the opportunity's EOIs have since been locked
    When the LP saves the open EOI form
    Then I am denied access
    And the opportunity has 0 EOIs

  Scenario Outline: A closed opportunity: the investor cannot resize their EOI but may edit the rest
    Given the LP has an unapproved EOI on the opportunity
    And <closed>
    When the LP changes their EOI amount to 3000000
    Then I should see that the EOI amount cannot be changed
    And the EOI has "amount=2000000"
    When the LP changes their EOI details to "Please call us"
    Then the EOI details are "Please call us"
    And the EOI has "amount=2000000"

    Examples:
      | closed                                        |
      | the opportunity's last date was yesterday     |
      | the opportunity's EOIs have since been locked |

  Scenario: The firm's staff resize an EOI after the opportunity is locked
    Given the LP has an unapproved EOI on the opportunity
    And the opportunity's EOIs have since been locked
    When I change the EOI amount to 3000000
    Then the EOI amount becomes 3000000
