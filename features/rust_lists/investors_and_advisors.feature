# Investors, advisors and relationship managers get every list from Rails: the Rust app draws lists for the firm's own staff only.
# Run with RUST=true. Every address the Rust app has a list for is asked for twice, through Rust and straight from Rails, in the same signed-in browser.
# The people: FundAdvisorStaffWorld (features/step_definitions/funds/fund_advisor_staff_steps.rb)
@core
Feature: Lists for investors and advisors
  Putting the Rust app in front of Rails changes nothing for the people who are not the firm's own staff.

  Background:
    Given the Fund Advisor staff cast exists

  Scenario: An investor
    When Harbor Pension's contact signs in
    Then every list should come from Rails, the same as without the Rust app
    When I open the "/funds" page
    Then the page should come from Rails
    And I should see "Acme Fund I" on the page

  Scenario Outline: An advisor or relationship manager who <who>
    Given "<name>" is working in "<firm>"
    When "<name>" signs in to look at the lists
    Then every list should come from Rails, the same as without the Rust app

    Examples:
      | who                                   | name  | firm          |
      | works for a client as its employee    | Bob   | Acme Ventures |
      | works for a client as a company admin | Frank | Birch Capital |
      | looks at a client as an investor      | Dana  | Acme Ventures |
      | is a relationship manager of a client | Rita  | Acme Ventures |

  Scenario: An advisor at home
    Given "Bob" is at home
    When "Bob" signs in to look at the lists
    Then every list should come from Rails, the same as without the Rust app

  # The other side: were the test unable to tell the two apps apart, the scenarios above would prove nothing
  Scenario: The firm's own company admin gets lists from the Rust app
    When "Priya" signs in to look at the lists
    And I open the "/funds" page
    Then the page should come from the app being tested
    And I should see "Acme Fund I" on the page
