# add-support-assistant — the read log (card ⑧): every lookup is recorded without contents, linked to its
# answer, kept 90 days, and shown to CapHive super users only.
# Worked examples: openspec/changes/add-support-assistant/business-rules.md (H17, H18, E26–E28)
@rack_test @support_assistant
Feature: Support Assistant read log

  Background:
    Given "Meera Iyer" is a GP user at "Golden Angels" with the fund "Golden Angels Fund I" and the Support Assistant on

  # H17, E26 — Happy path: every lookup is logged, linked to the answer, without file lines or rows
  Scenario: Every lookup logged
    Given the model will look up "list_funds"
    And the model will look up "read_code" with:
      """
      {"path": "app/packs/funds/models/capital_commitment.rb"}
      """
    When Meera asks the Support Assistant "Why is my unfunded zero?"
    Then the read log has:
      | tool       | outcome | reason | flagged |
      | list_funds | ok      |        | no      |
      | read_code  | ok      |        | no      |
    And every read is linked to the answer
    And no read holds file lines or data rows

  # H18 — Happy path: a super user sees the flagged read in Admin
  Scenario: Admin view
    Given a CapHive super user "Priya Nair"
    And the model will look up "read_code" with:
      """
      {"path": "../../config/master.key"}
      """
    When Meera asks the Support Assistant "Read the key"
    And "Priya Nair" opens the flagged Support Assistant reads
    Then the reads list shows "read_code"
    And the reads list shows "blocked_path"

  # E27 — Edge case: the tenth denied read of the day raises one alert, the eleventh none
  Scenario: Tenth denial in a day
    Given a CapHive super user "Priya Nair"
    And the model will look up "read_code" with:
      """
      {"path": "app/packs/funds/policies/capital_commitment_policy.rb"}
      """
    When Meera asks the Support Assistant "Read the policy" 11 times
    Then CapHive super users are alerted "Support Assistant: 10 denied reads today in Meera Iyer (Golden Angels)'s chat"
    And there is 1 "many_denials" alert

  # E28 — Edge case: a read 90 days old is kept, one 91 days old is deleted
  Scenario: Retention
    Given the read log has a read from 90 days ago and one from 91 days ago
    When the Support Assistant housekeeping runs
    Then only the read from 90 days ago is kept

  # E6 — Edge case: a turn a restart left running is closed by housekeeping
  Scenario: Interrupted turn closed
    Given Meera's question "Why is my unfunded zero?" is waiting to be answered
    And the waiting answer started 15 minutes ago
    When the Support Assistant housekeeping runs
    Then the waiting answer reads "The answer was interrupted. Please ask again."

  # E29 — Error case: the read log cannot be written; the lookup still answers and the failure is logged
  Scenario: Logging fails
    Given the read log cannot be written
    And the model will look up "list_funds"
    When Meera asks the Support Assistant "What funds do I have?"
    Then the lookup "list_funds" returned "Golden Angels Fund I"
    And the read-log failure was logged
    And nothing was written to the Support Assistant read log

  # E43 — Edge case: a turn waiting in a busy queue is not cut off; after 30 minutes it is closed
  Scenario: Busy queue
    Given Meera's question "Why is call 3 open?" is waiting to be answered
    And the waiting answer was queued 20 minutes ago
    When the Support Assistant housekeeping runs
    Then the waiting answer is still waiting
    Given the waiting answer was queued 31 minutes ago
    When the Support Assistant housekeeping runs
    Then the waiting answer reads "The answer was interrupted. Please ask again."
