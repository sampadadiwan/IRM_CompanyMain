@email_filing @integrations
Feature: Save replies to the record: an option on custom notifications
  Rules: openspec/changes/smart-email-filing/business-rules.md#5-save-replies--phase-4

  Background:
    Given Acme Capital files its email with the name "acme"

  # H10 — Happy path: a KYC notification
  Scenario: H10 Meera's reply to a KYC notification is saved on her KYC
    Given a custom notification for "KYC"
    When Anita ticks "Save replies to the record" on it
    And it is sent to Meera
    Then replies go to the usual address and the address of "KYC Meera Shah"
    When Meera replies to it
    Then the email is filed on "KYC Meera Shah" with its file

  # H11 — Happy path: a fund notification, sent per commitment
  Scenario: H11 Replies to a fund notification go to the commitment
    Given a custom notification for "Fund"
    When Anita ticks "Save replies to the record" on it
    And it is sent to Meera
    Then replies go to the usual address and the address of "commitment of Meera Shah"

  # E23 — Edge case: off, as every existing notification is
  Scenario: E23 Without the option the reply address is unchanged
    Given a custom notification for "KYC"
    When it is sent to Meera
    Then replies go only to the usual address

  # E24 — Edge case: the record can't keep replies
  Scenario: E24 The option is not offered on a secondary sale's notification
    Given a custom notification for "Secondary sale"
    When Anita opens it to edit
    Then "Save replies to the record" is not offered

  # E25 — Edge case: a firm in sandbox
  Scenario: E25 A sandbox email keeps its reply address
    Given a custom notification for "KYC"
    And Acme Capital is in sandbox
    When Anita ticks "Save replies to the record" on it
    And it is sent to Meera
    Then the email has no record address

  # E26 — Edge case: a notice about a payment
  Scenario Outline: E26 Replies to a <notice> notice go to the investor's commitment
    Given a custom notification for "<notice>"
    When Anita ticks "Save replies to the record" on it
    And it is sent to Meera
    Then replies go to the usual address and the address of "commitment of Meera Shah"

    Examples:
      | notice       |
      | Call         |
      | Distribution |
