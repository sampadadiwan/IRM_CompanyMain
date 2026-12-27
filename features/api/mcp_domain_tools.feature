# add-support-assistant-coverage — the new lookups and the record types the notifications, change-history
# and workflow-status lookups now accept. Called over /mcp with a bearer token, as an external AI client
# calls them (the Support Assistant gets the same lookups in-process). Read-only, as the asking user.
# Worked examples: openspec/changes/add-support-assistant-coverage/business-rules.md (§ 2–5, § 7)
@api @ai
Feature: MCP lookups for deals, open-ended funds, side letters, fees, ledger, tasks and templates

  Background:
    Given there is a user "first_name=Meera;last_name=Iyer" for an entity "entity_type=Investment Fund;name=Golden Angels;currency=INR"
    And the user has the company_admin role
    And the user's entity has MCP enabled
    And the user has an MCP access token
    And Blue Peak, another firm, has the investor "Zoya Khan" and the formula "Blue Fee"

  # H24 — Happy path: a deal's change history — the target changed from ₹20 Cr to ₹25 Cr
  Scenario: Deal history
    Given "Golden Angels" has the deal "Nova Robotics Series B" with a target of "20,00,00,000"
    And Golden Angels changed the deal "Nova Robotics Series B" target to "25,00,00,000"
    When the MCP client calls "list_record_history" about the Deal "Nova Robotics Series B"
    Then the tool result names "amount_cents"
    And the tool result names "update"

  # H25 — Happy path: a dealing day's journey — its steps and the step it is on
  Scenario: Dealing day workflow
    Given Golden Angels has the open-ended fund "Golden Angels Open Fund" with a dealing day on "2027-01-29"
    When the MCP client calls "get_workflow_status" about the DealingDate "2027-01-29"
    Then the tool result names "Evergreen Dealing Date"
    And the tool result names "current_step"
    And the tool result names "Close dealing date"

  # E25 — Edge case: a record type nothing is notified about gives an empty list, not an error
  Scenario: Side-letter obligation with no notices
    Given Golden Angels has the side-letter agent on
    And Ravi Menon's side letter has the obligation "MFN notice"
    When the MCP client calls "list_notifications" about the SideLetterObligation "MFN notice"
    Then the tool result is an empty list

  # E26 — Edge case: a record type that keeps no change history says so
  Scenario: Financial statement keeps no history
    Given Golden Angels Fund I has the financial statement for "2026-07-01" to "2026-09-30"
    When the MCP client calls "list_record_history" about the FinancialStatement "Golden Angels Fund I Q3"
    Then the tool result is an error naming "FinancialStatement keeps no change history"

  # E27 — Edge case: an investor access's history opens for the company admin, not for an employee (as on screen)
  Scenario: Investor access history, admin and non-admin
    Given Golden Angels gave "ravi.menon@example.com" access as an investor contact
    And "Kiran Rao" is a Golden Angels employee without "enable_deals"
    When the MCP client calls "list_record_history" about the InvestorAccess "ravi.menon@example.com"
    Then the tool result names "first_name"
    When "Kiran" uses the MCP client
    And the MCP client calls "list_record_history" about the InvestorAccess "ravi.menon@example.com"
    Then the tool result is an error naming "not found or no access"

  # X22 — Error case: a type that is not on the list is refused, naming the list; nothing is constantized
  Scenario: Record type not on the list
    When the MCP client calls "list_record_history" with '{"record_type": "DealActivity", "record_id": 1}'
    Then the tool result is an error naming "record_type must be one of"
    When the MCP client calls "list_record_history" with '{"record_type": "Kernel", "record_id": 1}'
    Then the tool result is an error naming "record_type must be one of"

  # ---- Deals (H6–H8, E8, E9, X9) ------------------------------------------------------------------------

  # H6 — Happy path: a deal found by name, with its target and link
  Scenario: Deals
    Given "Golden Angels" has the deal "Nova Robotics Series B" with a target of "25,00,00,000"
    And "Golden Angels" has 30 more deals
    When the MCP client calls "list_deals" with '{"query": {"name_cont": "Nova"}}'
    Then the tool result names "Nova Robotics Series B"
    And the tool result names "Open"
    And the tool result names "/deals/"
    And the tool result lists 1 rows
    When the MCP client calls "list_deals" with '{"limit": 100}'
    Then the tool result lists 31 rows
    And that lookup runs at most 4 database queries

  # H7 — Happy path: the pipeline — each investor's step, amount and days idle
  Scenario: Pipeline
    Given "Golden Angels" has the deal "Nova Robotics Series B" with a target of "25,00,00,000"
    And the deal "Nova Robotics Series B" has the steps "Term sheet sent, Due diligence, Closing"
    And the deal "Nova Robotics Series B" treats 7 idle days as stuck
    And "Ravi Menon" is at "Term sheet sent" on the deal "Nova Robotics Series B", last contacted 15 days ago
    And 30 more investors are at "Due diligence" on the deal "Nova Robotics Series B", last contacted 2 days ago
    When the MCP client calls "list_deal_pipeline" with the deal "Nova Robotics Series B" and limit 100
    Then the tool result lists 31 rows
    And the tool result names '"investor_name":"Ravi Menon","status":"Active","current_step":"Term sheet sent"'
    And the tool result names '"days_idle":15,"stagnant":true'
    And the tool result names '"days_idle":2,"stagnant":false'
    And the tool result names '"primary_amount":"₹10,000,000.00"'
    And that lookup runs at most 18 database queries

  # H8 — Happy path: one investor's steps, in order, with their status and due date
  Scenario: Steps
    Given "Golden Angels" has the deal "Nova Robotics Series B" with a target of "25,00,00,000"
    And the deal "Nova Robotics Series B" has the steps "Term sheet sent, Due diligence, Closing"
    And "Ravi Menon" is at "Term sheet sent" on the deal "Nova Robotics Series B", last contacted 15 days ago
    When the MCP client calls "list_deal_steps" for the deal "Nova Robotics Series B" and "Ravi Menon"
    Then the tool result names '"title":"Term sheet sent","status":"Incomplete"'
    And the tool result names '"title":"Due diligence"'
    And the tool result names '"sequence":3'
    And the tool result lists 3 rows
    And that lookup runs at most 5 database queries

  # E8 — Edge case: an employee with Deals but no access to the deal does not see it
  Scenario: Deal without access right
    Given "Golden Angels" has the deal "Nova Robotics Series B" with a target of "25,00,00,000"
    And "Kiran Rao" is a Golden Angels employee
    And "Kiran" uses the MCP client
    When the MCP client calls "list_deals" with '{}'
    Then the tool result does not name "Nova Robotics Series B"

  # E9 — Edge case: idle days are judged against the deal's own threshold, not a fixed 7 days
  Scenario: Idle uses the deal's threshold
    Given "Golden Angels" has the deal "Nova Robotics Series B" with a target of "25,00,00,000"
    And the deal "Nova Robotics Series B" has the steps "Term sheet sent, Due diligence, Closing"
    And the deal "Nova Robotics Series B" treats 14 idle days as stuck
    And "Ravi Menon" is at "Term sheet sent" on the deal "Nova Robotics Series B", last contacted 10 days ago
    When the MCP client calls "list_deal_pipeline" for the deal "Nova Robotics Series B"
    Then the tool result names '"days_idle":10,"stagnant":false'

  # X9 — Error case: a search field the catalogue does not list is refused, naming the allowed ones
  Scenario: Unadvertised search field
    Given "Golden Angels" has the deal "Nova Robotics Series B" with a target of "25,00,00,000"
    When the MCP client calls "list_deals" with '{"query": {"entity_id_eq": 1}}'
    Then the tool result is an error naming "entity_id"
    And the tool result names "name"
    And the tool result does not name "Nova Robotics Series B"

  # H23 — Happy path: the notice sent when an investor moved to a step that tells the firm's admins
  Scenario: Pipeline move notices
    Given "Golden Angels" has the deal "Nova Robotics Series B" with a target of "25,00,00,000"
    And the deal "Nova Robotics Series B" has the steps "Term sheet sent, Due diligence, Closing"
    And "Ravi Menon" is at "Term sheet sent" on the deal "Nova Robotics Series B", last contacted 3 days ago
    And "Ravi Menon" was moved to "Due diligence" on the deal "Nova Robotics Series B"
    When the MCP client calls "list_notifications" about the DealInvestor "Ravi Menon"
    Then the tool result names "Meera Iyer"

  # ---- Tasks and notes (H9, H10, E12–E14) -------------------------------------------------------------

  # H9 — Happy path: the tasks about one investor, with due date, status and assignee
  Scenario: Tasks about an investor
    Given Ravi Menon has the tasks "Collect FATCA form, Resend call notice", due in 5 days
    And Golden Angels has the general task "Board pack"
    When the MCP client calls "list_tasks" about the Investor "Ravi Menon"
    Then the tool result names "Collect FATCA form"
    And the tool result names "Resend call notice"
    And the tool result names '"assigned_to":"Meera Iyer"'
    And the tool result names '"overdue":false'
    And the tool result does not name "Board pack"

  # E13 — Edge case: a task about no record is listed with no "about"
  Scenario: Task without an owner
    Given Golden Angels has the general task "Board pack"
    When the MCP client calls "list_tasks" with '{}'
    Then the tool result names '"details":"Board pack"'
    And the tool result names '"about":null'

  # E14 — Edge case: at most 100 rows, whatever limit is asked for
  Scenario: Limit capped
    Given Golden Angels has 120 open tasks
    When the MCP client calls "list_tasks" with '{"limit": 500}'
    Then the tool result has 100 rows and says it was cut from 120
    And that lookup runs at most 6 database queries

  # H10 — Happy path: a note about an investor — date, author, text, and the reminder's date only
  Scenario: Notes about an investor
    Given Meera wrote a note about Ravi Menon "Ravi asked for the Q3 letter early" with a reminder on "2026-12-10"
    And Meera wrote 30 more notes about Ravi Menon
    When the MCP client calls "list_notes" about the Investor "Ravi Menon"
    Then the tool result names "Ravi asked for the Q3 letter early"
    And the tool result names '"author":"Meera Iyer"'
    And the tool result names '"reminder_on":"2026-12-10"'
    And the tool result does not name "meera.reminders@example.com"
    And that lookup runs at most 7 database queries

  # E12 — Edge case: a long note is cut to 300 characters as plain text
  Scenario: Long note cut
    Given Meera wrote a note about Ravi Menon of 420 characters
    When the MCP client calls "list_notes" about the Investor "Ravi Menon"
    Then the note text in the tool result has 300 characters, ending "…"

  # ---- Email templates (H11, H12, E10, E11, X10, X11) -------------------------------------------------

  # H11 — Happy path: the call's own template applies, with its subject and opening text
  Scenario: Call's own template
    Given "Golden Angels Fund I" has the capital call "Capital Call 3"
    And Golden Angels Fund I has the call notice template "Golden Angels call notice"
    And the capital call "Capital Call 3" has its own call notice template "Call 3 notice"
    When the MCP client explains the call notice template of "Capital Call 3"
    Then the tool result names '"subject":"Call 3 notice"'
    And the tool result names '"from":"capital call"'
    And the tool result names "Dear investor, Call 3 notice."
    And the tool result has no field named like "password"

  # E10 — Edge case: a call with no template of its own uses the fund's
  Scenario: Fund's template as fallback
    Given "Golden Angels Fund I" has the capital call "Capital Call 3"
    And Golden Angels Fund I has the call notice template "Golden Angels call notice"
    When the MCP client explains the call notice template of "Capital Call 3"
    Then the tool result names '"subject":"Golden Angels call notice"'
    And the tool result names '"from":"fund"'

  # E11 — Edge case: no enabled template — CapHive's default text is used
  Scenario: No enabled template
    Given "Golden Angels Fund I" has the capital call "Capital Call 3"
    And Golden Angels Fund I has the call notice template "Golden Angels call notice"
    And the capital call "Capital Call 3" has its own call notice template "Call 3 notice"
    And every Golden Angels email template is disabled
    When the MCP client explains the call notice template of "Capital Call 3"
    Then the tool result names "No custom template applies; CapHive's default text is used."

  # H12 — Happy path: the firm's capital call templates, with subject, enabled and where each is set
  Scenario: Templates list
    Given "Golden Angels Fund I" has the capital call "Capital Call 3"
    And Golden Angels Fund I has the call notice template "Golden Angels call notice"
    And the capital call "Capital Call 3" has its own call notice template "Call 3 notice"
    And Golden Angels Fund I has 30 more call notice templates
    When the MCP client calls "list_notice_templates" with '{"query": {"for_type_eq": "CapitalCall"}, "limit": 100}'
    Then the tool result names "Golden Angels call notice"
    And the tool result names '"set_on":"CapitalCall Capital Call 3"'
    And the tool result lists 32 rows
    And that lookup runs at most 6 database queries

  # X10 — Error case: a record type that carries no templates is refused, naming the ones that do
  Scenario: Record type not allowed for templates
    When the MCP client calls "explain_notice_template" with '{"record_type": "User", "record_id": 1, "email_method": "x"}'
    Then the tool result is an error naming "record_type must be one of: CapitalCall, CapitalDistribution, Fund, Deal, Approval"

  # X11 — Error case: a non-admin does not see the firm-wide templates, as on the templates screen
  Scenario: Firm template for a non-admin
    Given Golden Angels has the firm-wide template "KYC request"
    And "Kiran Rao" is a Golden Angels employee
    When the MCP client calls "list_notice_templates" with '{}'
    Then the tool result names "KYC request"
    When "Kiran" uses the MCP client
    And the MCP client calls "list_notice_templates" with '{}'
    Then the tool result does not name "KYC request"

  # ---- Open-ended funds (H13–H15, E15–E17, X14) ---------------------------------------------------------

  # H13 — Happy path: the fund's NAVs in a window, newest first, draft labelled as such
  Scenario: NAVs
    Given Golden Angels has the open-ended fund "Golden Angels Open Fund"
    And the open-ended fund has the NAVs:
      | date       | status   | nav_per_unit | units  |
      | 2026-10-31 | approved | 10,412.50    | 52,000 |
      | 2026-11-30 | approved | 10,498.00    | 51,400 |
      | 2026-12-31 | draft    | 10,560.25    | 51,400 |
    When the MCP client calls "list_fund_navs" for the open-ended fund with '{"from_date": "2026-10-01", "to_date": "2026-12-31"}'
    Then the tool result lists 3 rows
    And the tool result names '"nav_date":"2026-12-31","unit_type":"A","status":"draft","nav_per_unit":"₹10,560.25"'
    And the tool result names '"units_outstanding":52000.0'

  # E15 — Edge case: a window longer than 366 days is refused, saying the limit
  Scenario: Window too long
    Given Golden Angels has the open-ended fund "Golden Angels Open Fund"
    When the MCP client calls "list_fund_navs" for the open-ended fund with '{"from_date": "2025-11-01", "to_date": "2026-12-05"}'
    Then the tool result is an error naming "at most 366 days"

  # E16 — Edge case: no dates means the last 90 days only
  Scenario: Default window
    Given Golden Angels has the open-ended fund "Golden Angels Open Fund"
    And the open-ended fund has dealing days 30 and 120 days ago
    When the MCP client calls "list_dealing_days" for the open-ended fund
    Then the tool result lists 1 rows

  # H14 — Happy path: a gated redemption — 1,000 units asked, 600 dealt, the rest queued for the next day
  Scenario: Part-filled redemption
    Given Golden Angels has the open-ended fund "Golden Angels Open Fund"
    And Ravi Menon asked to redeem 1000 units of the open-ended fund and 600 were dealt
    When the MCP client calls "list_dealing_orders" for the open-ended fund with '{"kind": "redemption"}'
    Then the tool result names '"investor":"Ravi Menon","kind":"redemption","status":"partially_filled"'
    And the tool result names '"requested_units":1000.0'
    And the tool result names '"dealt_units":600.0'
    And that lookup runs at most 8 database queries

  # H15, X14 — Happy path: the terms, without the fund's bank details
  Scenario: Terms without bank details
    Given Golden Angels has the open-ended fund "Golden Angels Open Fund"
    And the open-ended fund has a 12-month lock-up, a 10% gate and payment instructions "HDFC A/C 50200012345678"
    When the MCP client calls "get_evergreen_terms" for the open-ended fund
    Then the tool result names '"lock_up_months":12'
    And the tool result names '"percent":10.0'
    And the tool result names "class_terms"
    And the tool result does not name "50200012345678"
    And the tool result has no field named like "payment"

  # E17 — Edge case: a closed-ended fund has no open-ended terms
  Scenario: Not an open-ended fund
    Given Golden Angels has the open-ended fund "Golden Angels Open Fund"
    When the MCP client calls "get_evergreen_terms" for the fund "Golden Angels Fund I"
    Then the tool result is an error naming "Golden Angels Fund I is not an open-ended fund"

  # ---- Side letters (H16) -------------------------------------------------------------------------------

  # H16 — Happy path: what is owed under Ravi's side letter, with how often each was fulfilled
  Scenario: Obligations
    Given Golden Angels has the side-letter agent on
    And Ravi Menon's side letter has the obligation "Quarterly report"
    And Ravi Menon's side letter has the obligation "MFN notice"
    And Ravi Menon's side letter has the obligation "Fee discount"
    And the obligation "Quarterly report" was fulfilled on "2026-10-15"
    And Ravi Menon's side letter has 30 more obligations
    When the MCP client calls "list_side_letter_obligations" for Ravi Menon's side letter
    Then the tool result names '"title":"Quarterly report"'
    And the tool result names '"investor":"Ravi Menon","fulfilments":1'
    And the tool result names '"owner_team":"legal"'
    And that lookup runs at most 6 database queries
    When the MCP client calls "list_side_letters" with '{}'
    Then the tool result names '"investor":"Ravi Menon","fund":"Golden Angels Fund I","folio_id":"GA-7"'
    And the tool result names '"obligations":33'

  # ---- Fees (H17, H18, E18, E19) ------------------------------------------------------------------------

  # H17 — Happy path: a fund's classes and their fee rates
  Scenario: Fee rates
    Given Golden Angels Fund I's class "A" has a 2% management fee, 1% setup fee and 20% carry
    When the MCP client calls "list_fee_rates" for the fund "Golden Angels Fund I"
    Then the tool result names '"unit_class":"A","management_fee":2.0,"setup_fee":1.0,"carry":20.0'

  # E18 — Edge case: the fees a call collects, and the period each covers
  Scenario: Call fees
    Given "Golden Angels Fund I" has the capital call "Capital Call 3"
    And the capital call "Capital Call 3" collects "Management Fees" as "Fees Part Of Capital" for "2026-04-01" to "2026-09-30"
    When the MCP client calls "list_call_fees" for the capital call "Capital Call 3"
    Then the tool result names '"name":"Management Fees","fee_type":"Fees Part Of Capital","start_date":"2026-04-01","end_date":"2026-09-30"'

  # H18 — Happy path: the lines behind Ravi's fees — ₹1,00,000 management fee + ₹18,000 GST = ₹1,18,000
  Scenario: Remittance fee lines
    Given "Golden Angels Fund I" has the capital call "Capital Call 3"
    And Ravi Menon's remittance in "Capital Call 3" has the fee lines "Management Fees" 100000 and "GST on fees" 18000
    When the MCP client calls "explain_remittance_fees" for the remittance of "Ravi Menon" in "Capital Call 3"
    Then the tool result names '"name":"Management Fees","date":"2026-09-30","amount":"₹100,000.00"'
    And the tool result names '"name":"GST on fees","date":"2026-09-30","amount":"₹18,000.00"'
    And the tool result names '"total_fees":"₹118,000.00"'
    And the tool result does not name "never returned"

  # E19 — Edge case: a remittance with no fee lines says so
  Scenario: No fee lines
    Given "Golden Angels Fund I" has the capital call "Capital Call 3"
    And Ravi Menon's remittance in "Capital Call 3" has no fee lines
    When the MCP client calls "explain_remittance_fees" for the remittance of "Ravi Menon" in "Capital Call 3"
    Then the tool result names '"total_fees":"₹0.00"'
    And the tool result names "There are no fee lines on this remittance."

  # ---- Fund ledger and statements (H19, H20, E20) -------------------------------------------------------

  # H19 — Happy path: a fund's journals — status, who prepared it, lines by account, balanced
  Scenario: Journals
    Given Golden Angels has the firm feature "enable_fund_ledger" on
    And "Kiran Rao" is a Golden Angels employee
    And "Kiran" prepared the "submitted" journal "JV-17 custody fee" on "2026-08-15" with the lines "Bank:asset:-10000, Bank charges:expense:10000"
    And Golden Angels has 30 more journals on "2026-08-20"
    When the MCP client calls "list_ledger_journals" for Golden Angels Fund I from "2026-07-01" to "2026-09-30"
    Then the tool result names '"description":"JV-17 custody fee","status":"submitted","prepared_by":"Kiran Rao"'
    And the tool result names '{"account":"Bank charges","amount":"₹10,000.00"}'
    And the tool result names '"imbalance":"₹0.00","balanced":true'
    And the tool result lists 31 rows
    And that lookup runs at most 8 database queries

  # E20 — Edge case: an unbalanced draft says by how much
  Scenario: Unbalanced journal
    Given Golden Angels has the firm feature "enable_fund_ledger" on
    And "Kiran Rao" is a Golden Angels employee
    And "Kiran" prepared the "draft" journal "Audit fee" on "2026-09-10" with the lines "Audit fees:expense:10500, Bank:asset:-10000"
    When the MCP client calls "list_ledger_journals" for Golden Angels Fund I from "2026-07-01" to "2026-09-30"
    Then the tool result names '"imbalance":"₹500.00","balanced":false'

  # H20 — Happy path: the statement's checks — the cash check's bank and ledger figures, and why it can't lock yet
  Scenario: Statement checks
    Given "Golden Angels Fund I" has the financial statement for "2026-07-01" to "2026-09-30" whose cash check found bank 472000 vs statement 470000
    When the MCP client calls "get_statement_checks" for the "Golden Angels Fund I" statement ending "2026-09-30"
    # The check's name follows the firm's ledger terms (Bank / Cash reconciliation), so the key is asserted
    Then the tool result names '"key":"cash","status":"warning","diff":"₹2,000.00"'
    And the tool result names "reconciliation"
    And the tool result names '"bank":"₹472,000.00","statement":"₹470,000.00"'
    And the tool result names '"check":"Balance","key":"balance","status":"passed"'
    And the tool result names "not_lockable_because"
    And the tool result has no field named like "frozen"
