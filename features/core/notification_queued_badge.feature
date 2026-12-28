@rack_test @core @notification
Feature: A notification whose email is still waiting to go out reads "Queued", not "No email"
  Emails are delayed by a random time up to the firm's maximum (300 seconds unless set).
  NotificationExtensions#email_queue_minutes (config/initializers/noticed.rb) decides the badge.

  Background:
    Given Im logged in as a user "" for an entity "entity_type=Investment Fund"
    And another fund manager sends KYC notices to me with my email "on"

  # H1 - 300s maximum, 130s gone: at most 170s, so 3 minutes, left
  Scenario: H1 A notice sent two minutes ago is queued
    Given a KYC notice was sent to me 130 seconds ago
    Then the delivery badge of my notice should read "Queued (up to 3 mins)"
    And the detail page of my notice should show "Queued (up to 3 mins)"
    And the notice tool should report 3 minutes in the queue

  Scenario: H2 The firm's own maximum delay is used
    Given the fund manager's emails are delayed by up to 1200 seconds
    And a KYC notice was sent to me 130 seconds ago
    Then the delivery badge of my notice should read "Queued (up to 18 mins)"

  Scenario: H3 Once the email has gone the badge says so
    Given a KYC notice was sent to me 130 seconds ago
    And the email of my notice has gone out
    Then the delivery badge of my notice should read "Email"
    And the notice tool should report nothing in the queue

  Scenario: E1 In the last minute allowed for the job it is still queued
    Given a KYC notice was sent to me 330 seconds ago
    Then the delivery badge of my notice should read "Queued (up to 1 min)"

  Scenario: E2 A held-back email reads Skipped, not Queued
    Given a KYC notice was sent to me 130 seconds ago
    And the email of my notice was skipped
    Then the delivery badge of my notice should read "Skipped"

  Scenario: X1 Email switched off never reads Queued
    Given my email is switched "off" for the fund manager
    And a KYC notice was sent to me 5 seconds ago
    Then the delivery badge of my notice should read "No email"
    And the notice tool should report nothing in the queue

  Scenario: X2 A template with an empty body never reads Queued
    Given the fund manager's KYC template has an empty body
    And a KYC notice was sent to me 5 seconds ago
    Then the delivery badge of my notice should read "No email"

  Scenario: X3 An email that never went stops reading Queued
    Given a KYC notice was sent to me 400 seconds ago
    Then the delivery badge of my notice should read "No email"

  Scenario: X4 The page still opens when the check itself fails
    Given a KYC notice was sent to me 5 seconds ago
    And the email check raises an error
    Then the delivery badge of my notice should read "No email"
