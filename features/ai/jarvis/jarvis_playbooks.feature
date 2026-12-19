# add-jarvis-slow-brain phase 4 — the three checklists: Rails runs their lookups in order before the model writes, and the answer's
# verdict must be on the checklist's list and cite one of its checks. Worked examples:
# openspec/changes/add-jarvis-slow-brain/business-rules.md § 4 (H313, E349–E351, E353, X317, X321).
@jarvis @support_assistant @ai @rack_test
Feature: Jarvis checklists

  Background:
    Given "Meera Iyer" is a GP user at "Demo Capital" with Jarvis and deep answers on
    And Meera has started Jarvis

  # H313 — Happy path: the fast brain found Nair Trust's Call 4 remittance; the notice checklist runs its steps in order and the verdict stands
  Scenario: Notice not received
    Given Meera's fast brain found the remittance of Nair Trust in Call 4 in this turn
    And the model will answer with the verdict "No subscribed contact" citing the "explain_notice_status" check
    When Meera routes "Why didn't Nair Trust get the Call 4 notice?" in the same turn
    And Meera clicks Dig deeper on the offer
    Then the deep run is "done"
    And the run follows the checklist "notice_not_received"
    And the checklist read "explain_notice_status, list_notifications, list_email_bounces" in that order
    And the context holds "## Checklist: Notice not received"
    And the context holds "No subscribed contact"
    And the run's verdict is "No subscribed contact"
    And the run is not marked for review
    And the card steps include "Checking why the notice did not go out"

  # E349 — Edge case: nothing resolved and no page, so no checklist
  Scenario: Record not clear
    When Meera routes "Why didn't the notice go out?"
    Then the route names no checklist

  # E350 — Edge case: two investors answer to the name, so there is no one record to check
  Scenario: Two investors resolved
    Given Meera's fast brain found 2 investors named "Nair" in this turn
    When Meera routes "Why didn't Nair get the notice?" in the same turn
    Then the route names no checklist

  # E351 — Edge case: a step Meera has no lookup for is skipped and listed; the others run
  Scenario: Step the user can't call
    Given Demo Capital has no workflows
    And Meera's fast brain found the remittance of Nair Trust in Call 4 in this turn
    When Meera routes "Why didn't Nair Trust get the Call 4 notice?" in the same turn
    And Meera clicks Dig deeper on the offer
    Then the context says the step "Checking whether the call was approved" was skipped
    And the checklist read "explain_notice_status, list_notifications, list_email_bounces" in that order

  # E353 — Edge case: the pack and the checklist count against the firm's lookups per answer
  Scenario: Checklist reads count
    Given Demo Capital allows 10 lookups per deep answer
    And the model will look up "list_funds" 9 times
    When Meera routes "Why is Kotak's fee different?" on Kotak's commitment page
    And Meera clicks Dig deeper on the offer
    Then the deep run is "done"
    And the deep run's lookups passed the firm's 10 and the model was asked for its answer

  # X317 — Error case: a checklist naming a tool that does not exist is refused when the file is loaded
  Scenario: Unknown tool in the file
    Then the playbook file is refused with "unknown tool in jarvis_playbooks.yml: foo"
    And the shipped checklists are valid

  # X321 — Error case: a verdict that is not on the list becomes "Can't tell" and the run is for review
  Scenario: Verdict outside the list
    Given the model will answer with the verdict "Probably a typo" citing no check
    When Meera routes "Why is Kotak's fee different?" on Kotak's commitment page
    And Meera clicks Dig deeper on the offer
    Then the run follows the checklist "fee_looks_wrong"
    And the run's verdict is "Can't tell"
    And the run is marked for review

  # (same rule as the scenario above) — a verdict on the list that cites no check of the checklist does not stand either
  Scenario: Verdict that cites nothing
    Given the model will answer with the verdict "Matches — fund rate" citing no check
    When Meera routes "Why is Kotak's fee different?" on Kotak's commitment page
    And Meera clicks Dig deeper on the offer
    Then the run's verdict is "Can't tell"
    And the run is marked for review
