# The firm's calendar (/events), on Rails or with RUST=true on the Rust app: see funds.feature.
# Not here: adding, changing and deleting an event, a deal's or a fund's own calendar, the deadlines (features/core/events.feature).
@core
Feature: The firm's events calendar
  The calendar shows the firm's events month by month.

  Scenario: The firm's staff see its events and move through the months
    Given Im logged in as a user "" for an entity "entity_type=Investment Fund;currency=INR"
    And the user has role "company_admin"
    And my firm has the event "Board meeting" this month
    And my firm has the event "Audit visit" this month
    And another firm has the event "Someone Elses Meeting" this month
    When I open the "/events" page
    Then the screen with "Board meeting" should come from the app being tested
    And the calendar should show the event "Audit visit"
    And the calendar should not show the event "Someone Elses Meeting"
    When I go to the next month of the calendar
    Then the calendar should not show the event "Board meeting"
    When I go back to the previous month of the calendar
    Then the calendar should show the event "Board meeting"
    When I search the calendar for "audit"
    Then the calendar should not show the event "Board meeting"
    And the calendar should show the event "Audit visit"
    # Staff without any access right see the firm's events too
    Given I am signed in as a plain employee of my firm
    When I open the "/events" page
    # The Rust app draws the calendar for a company admin only
    Then the screen with "Board meeting" should come from Rails
    And the calendar should not show the event "Someone Elses Meeting"
