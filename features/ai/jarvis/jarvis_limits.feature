# add-jarvis-voice-spike — per-firm allowances (design D9). Worked examples: business-rules.md (E19, E23, X19).
@jarvis @ai @rack_test
Feature: Jarvis allowances

  Background:
    Given "Meera Iyer" is a GP user at "Demo Capital" with Jarvis on
    And Ravi is a CapHive super admin

  # E19 — Happy path: a firm with nothing set gets the defaults
  Scenario: Blank allowance uses the default
    Given "Other Capital" has no Jarvis allowances set
    Then the Jarvis allowance for "Other Capital" is 100 sessions a day, 150 lookups a session, 30 a minute, 90 days

  # Also E19 (edge): a set value wins, the others stay default
  Scenario: A set allowance overrides one default
    Given Demo Capital has its Jarvis lookups per session set to 300
    Then the Jarvis allowance for "Demo Capital" is 100 sessions a day, 300 lookups a session, 30 a minute, 90 days

  # E23 — Happy path: a super admin's change is saved and audited with before and after
  Scenario: Allowance change is recorded
    Given Demo Capital has its Jarvis lookups per session set to 150
    When Ravi saves Jarvis lookups per session 300 for "Demo Capital" in the admin entity form
    Then Demo Capital's Jarvis lookups per session is 300
    And the audit trail of Demo Capital's settings shows Ravi changing jarvis_lookups_per_session from 150 to 300

  # X19 — Error case: out of range values are refused and nothing changes
  Scenario Outline: Out-of-range allowance refused
    When Ravi saves Jarvis <field> <value> for "Demo Capital" in the admin entity form
    Then the save is refused with "<message>"
    And Demo Capital's Jarvis <field> is unchanged

    Examples:
      | field               | value | message                                             |
      | lookups per minute  | 500   | Jarvis lookups per minute must be between 1 and 120 |
      | retention days      | 10    | Jarvis retention must be between 30 and 3650 days   |
      | sessions per day    | 0     | Jarvis sessions per day must be at least 1          |
