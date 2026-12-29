# add-jarvis-slow-brain phase 4 — what a deep run is handed before the model thinks: the page record, its history and workflow, and the
# lookups the fast brain made this turn, each a citable read, fenced as data, within a size cap. Worked examples:
# openspec/changes/add-jarvis-slow-brain/business-rules.md § 4 (H312, E346–E348).
@jarvis @support_assistant @ai @rack_test
Feature: Jarvis context pack

  Background:
    Given "Meera Iyer" is a GP user at "Demo Capital" with Jarvis and deep answers on
    And Meera has started Jarvis

  # H312 — Happy path: the commitment she is on, its history and the fee lookup of this turn are read first and cited
  Scenario: Page record and recent lookups handed over
    Given Meera's fast brain looked up the funds in this turn
    When Meera routes "Why is Kotak's fee different?" on Kotak's commitment page in the same turn
    And Meera clicks Dig deeper on the offer
    Then the deep run is "done"
    And the pack was read as c1 "get_commitment_details" and c2 "list_record_history"
    And the context holds "<<<READ [c1] get_commitment_details"
    And the context holds "list_funds"
    And the pack message is at most 16384 bytes

  # E346 — Edge case: the page names a record she may not see; the pack leaves out the record, its history and its workflow
  Scenario: Page record the user cannot see
    Given deep runs wait in the queue until a step performs them
    And Meera's fast brain looked up the funds in this turn
    When Meera routes "Why is the fee different?" in the same turn
    And Meera clicks Dig deeper on the offer
    And the deep run waits and is then pointed at Other Capital's remittance
    And the deep run performs
    Then the deep run is "done"
    And the pack reads, in order, "list_funds"
    And the pack has no read of "list_record_history"
    And the context does not hold "Zephyr"

  # E347 — Edge case: asked from the dashboard there is no page record; only the lookups of this turn are handed over
  Scenario: No page
    Given Meera's fast brain looked up the funds in this turn
    When Meera routes "Why is the fee different?" in the same turn
    And Meera clicks Dig deeper on the offer
    Then the pack reads, in order, "list_funds"
    And the context does not hold "get_commitment_details"

  # E348 — Edge case: five lookups of 10 KB are cut to the pack's 16 KB, and it says so
  Scenario: Pack size cap
    Given Meera's fast brain found 5 large lookups of 10 KB each in this turn
    When Meera routes "Why is the fee different?" in the same turn
    And Meera clicks Dig deeper on the offer
    Then the pack message is at most 16384 bytes
    And the pack says it was cut
