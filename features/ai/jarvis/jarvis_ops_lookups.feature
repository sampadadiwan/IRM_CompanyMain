# The Ops lookups Jarvis was missing: approvals (also "waiting for my approval"), side letter obligations, failed uploads and
# bounced emails. Read only: the MCP tools run as the user, with their area switches, the "This page" limit and the session limits.
# Gemini is never called; the browser's relay is posted directly.
@jarvis @ai
Feature: Jarvis Ops lookups

  Background:
    Given "Meera Iyer" is a GP user at "Demo Capital" with Jarvis on
    And Demo Capital has Ops records on the funds "Fund 1" and "One"

  @rack_test
  Scenario: The Ops tools are offered, read only, where their areas are open
    Then the declared tools include "list_approvals"
    And the declared tools include "list_side_letter_obligations"
    And the declared tools include "list_import_uploads"
    And the declared tools include "list_email_bounces"
    And no declared tool confirms or sends
    When Meera's approvals, imports and side letter switches are off
    Then the declared tools do not include "list_approvals"
    And the declared tools do not include "list_side_letter_obligations"
    And the declared tools do not include "list_import_uploads"
    And the How to use guide offers no "What is waiting for my approval?"

  @rack_test
  Scenario: What is waiting for my approval
    Given Meera holds the approver role
    When Meera starts a new Jarvis session
    And Meera forwards tool call "list_approvals" as "fc_1" for turn 1 with:
      """
      {"awaiting_my_approval": true}
      """
    Then the answer's titles are "Fund 1 open approval, One open approval"
    When Meera forwards tool call "show_table" as "fc_2" for turn 1 with:
      """
      {"call_ref": "fc_1", "columns": ["title", "about", "due_date"]}
      """
    Then the screen links "Fund 1 open approval" to its approval
    And the screen shows the header "waiting for my approval"
    And the How to use guide offers "What is waiting for my approval?"

  @rack_test
  Scenario: Someone who cannot approve is told so, not shown an empty list
    When Meera starts a new Jarvis session
    And Meera forwards tool call "list_approvals" as "fc_1" for turn 1 with:
      """
      {"awaiting_my_approval": true}
      """
    Then the answer for the model says "do not hold the approver role"

  @rack_test
  Scenario: Obligations due, limited to the page's fund
    When Meera starts Jarvis from the page of the fund "Fund 1"
    And Meera forwards tool call "list_side_letter_obligations" as "fc_1" for turn 1 with:
      """
      {"query": {"status_eq": "active", "next_due_date_lteq": "{next_month}"}, "sort": "next_due_date asc"}
      """
    Then the answer's titles are "Fund 1 ESG report"
    When Meera forwards tool call "show_table" as "fc_2" for turn 1 with:
      """
      {"call_ref": "fc_1", "columns": ["investor", "title", "next_due_date"]}
      """
    Then the screen links "Fund 1 ESG report" to its obligation
    And the screen shows the header "This page: Fund 1"

  @rack_test
  Scenario: Which uploads failed
    When Meera starts a new Jarvis session
    And Meera forwards tool call "list_import_uploads" as "fc_1" for turn 1 with:
      """
      {"failed_only": true}
      """
    Then the answer's names are "Fund 1 bad sheet, One bad sheet"
    When Meera forwards tool call "show_table" as "fc_2" for turn 1 with:
      """
      {"call_ref": "fc_1", "columns": ["name", "outcome", "failed_row_count", "first_error"]}
      """
    Then the screen shows "PAN is missing"
    And the screen shows "Partially failed"

  @rack_test
  Scenario: The page's fund limits uploads and approvals
    When Meera starts Jarvis from the page of the fund "Fund 1"
    And Meera forwards tool call "list_import_uploads" as "fc_1" for turn 1 with:
      """
      {"failed_only": true}
      """
    Then the answer's names are "Fund 1 bad sheet"
    When Meera forwards tool call "list_approvals" as "fc_2" for turn 1 with:
      """
      {}
      """
    Then the answer's titles are "Fund 1 open approval, Fund 1 done approval"

  @rack_test
  Scenario: Bounced emails, which have no fund, are refused on a fund's page
    When Meera starts a new Jarvis session
    And Meera forwards tool call "list_email_bounces" as "fc_1" for turn 1 with:
      """
      {"from_date": "{last_month}", "to_date": "{today}"}
      """
    Then the answer holds 1 rows for the model
    When Meera starts Jarvis from the page of the fund "Fund 1"
    And Meera forwards tool call "list_email_bounces" as "fc_2" for turn 1 with:
      """
      {"from_date": "{last_month}", "to_date": "{today}"}
      """
    Then the answer for the model says "can't be limited to Fund 1"
    And the lookup "fc_2" is recorded as "refused"

  @rack_test
  Scenario: Ops lookups count against the session's limit
    When Meera starts a new Jarvis session
    And Meera's session allows only 1 lookup
    And Meera forwards tool call "list_import_uploads" as "fc_1" for turn 1 with:
      """
      {}
      """
    And Meera forwards tool call "list_approvals" as "fc_2" for turn 1 with:
      """
      {}
      """
    Then the lookup "fc_2" is recorded as "refused"
    And the session counts 1 lookups
