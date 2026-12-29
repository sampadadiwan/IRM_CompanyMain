# The Notifications page in the browser. The counts of its cards and the JSON list: features/core/notifications_list_formats.feature
# Not covered: the Sent list (?entity_id=) uses MySQL-only SQL that the suite's SQLite cannot run
# Runs on either app: bundle exec cucumber features/rust_lists/notifications.feature, or the same with RUST=true (see funds.feature)
@core
Feature: Notifications list
  The Notifications page shows what was sent to me: unread first, or all, with cards that filter it, a filter panel and pages.

  Background:
    Given Im logged in as a user "" for an entity "entity_type=Investment Fund;currency=INR"
    And the user has role "company_admin"
    And my name on the core lists is "Meera Shah"
    And the core lists have these notifications:
      | subject          | to           | read | email   |
      | Call is due      | me           | no   | sent    |
      | Report is ready  | me           | no   | bounced |
      | Welcome aboard   | me           | yes  | none    |
      | Colleagues own   | Asha Rao     | no   | sent    |
      | Outsiders notice | another firm | no   | sent    |

  Scenario: My unread notifications, then all of them, filtered by card and by panel
    When I open the "/notifications" page
    Then the page should come from the app being tested
    And the "notifications" table headings should be "Recipient, Notification, At, Read At, Delivery"
    And the "notifications" list should show "Report is ready, Call is due" in this order
    And the "notifications" list should have 2 rows
    And the row "Report is ready" of the "notifications" list should say "Meera Shah, Bounced"
    And the row "Call is due" of the "notifications" list should have the icon buttons "Show, Mark as read"
    When I open the "/notifications?all=true" page
    Then the page should come from the app being tested
    And the "notifications" list should show "Welcome aboard, Report is ready, Call is due" in this order
    And the notification cards should read "Total 3, Unread 2, Email sent 1, Bounced 1, Skipped 0, WhatsApp 0"
    And the row "Welcome aboard" of the "notifications" list should have the icon buttons "Show, Mark as unread"
    When I click the notification card "Bounced"
    Then the "notifications" list should show "Report is ready" and not "Call is due, Welcome aboard"
    And the page should come from the app being tested
    When I open the "/notifications?all=true&filter=true" page
    And I filter the list where "subject" "cont" "Welcome"
    Then the "notifications" list should show "Welcome aboard" and not "Call is due, Report is ready"
    And the page should come from the app being tested

  Scenario: Marking one as read takes it off the unread list
    When I open the "/notifications" page
    And I press the icon button "Mark as read" in the row "Call is due" of the "notifications" list
    Then the "notifications" list should show "Report is ready" and not "Call is due"

  Scenario: An employee sees only their own, a page at a time
    Given I am signed in as a plain employee of my firm
    And the core lists have 12 more notifications
    When I open the "/notifications" page
    Then the page should come from the app being tested
    And the "notifications" list should have 10 rows
    And the "notifications" list should show "Extra notice 12" and not "Call is due, Colleagues own"
    When I open page 2 with the list's page links
    Then the "notifications" list should have 2 rows
