# add-support-assistant phases 5–7 — the twelve new MCP tools, called over /mcp with a bearer token as
# an external AI client calls them (the Support Assistant gets the same tools in-process). Each reads
# only what the user may see, returns named fields only, and refuses another firm's ids alike.
# Worked examples: openspec/changes/add-support-assistant/business-rules.md (H19–H32, E30–E36, X40–X46)
@api @ai
Feature: MCP coverage tools for the Support Assistant

  Background:
    Given there is a user "first_name=Meera" for an entity "entity_type=Investment Fund;name=Golden Angels;currency=INR"
    And the user has the company_admin role
    And the user's entity has MCP enabled
    And the user has an MCP access token
    And Golden Angels has the investor "Ravi Menon" in "Pune" with a verified KYC expiring on "2027-03-31"
    And Blue Peak, another firm, has the investor "Zoya Khan" and the formula "Blue Fee"

  # The twelve tools are offered to external clients through the same registry
  Scenario: The new tools are listed
    When the MCP client posts the JSON-RPC method "tools/list"
    Then the MCP reply should list the "list_investors" tool
    And the MCP reply should list the "list_investor_kycs" tool
    And the MCP reply should list the "list_record_history" tool
    And the MCP reply should list the "explain_account_entry" tool

  # H19 — Happy path: the firm's investors, named fields, another firm's never
  Scenario: Investors
    When the MCP client calls "list_investors" with '{"query": {"investor_name_cont": "Ravi"}}'
    Then the tool result names "Ravi Menon"
    When the MCP client calls "list_investors" with '{"query": {"investor_name_cont": "Zoya"}}'
    Then the tool result is an empty list

  # H20, X40 — Happy path: KYC status and expiry, never PAN or bank details
  Scenario: KYCs
    When the MCP client calls "list_investor_kycs" with '{"query": {"verified_eq": true}}'
    Then the tool result names "2027-03-31"
    And the tool result has no field named like "pan, bank, address, birth"

  # "Unverified KYCs of a fund" is answered by the lookup itself: Jarvis shows every row it returns
  Scenario: Unverified KYCs of one fund
    Given Golden Angels Fund I has an unverified KYC for "Asha Rao" and a verified KYC for "Vikram Bose"
    And Golden Angels has an unverified KYC for "Nila Das" outside Fund I
    When the MCP client calls "list_investor_kycs" for the unverified KYCs of Fund I
    Then the tool result names "Asha Rao"
    And the tool result does not name "Vikram Bose"
    And the tool result does not name "Nila Das"

  Scenario: Investors of one fund
    Given Golden Angels Fund I has an unverified KYC for "Asha Rao" and a verified KYC for "Vikram Bose"
    And Golden Angels has an unverified KYC for "Nila Das" outside Fund I
    When the MCP client calls "list_investors" for Fund I
    Then the tool result names "Asha Rao"
    And the tool result does not name "Nila Das"

  Scenario: KYCs where the CKYC check failed
    Given Golden Angels has an unverified KYC for "Nila Das" outside Fund I
    And the CKYC check of "Nila Das" failed
    When the MCP client calls "list_investor_kycs" with '{"query": {"ckyc_state_eq": "failed"}}'
    Then the tool result names "Nila Das"
    And the tool result does not name "Ravi Menon"

  # Not spelled out in the ontology: read from the linked investor record
  Scenario: KYCs filtered on a field of their investor
    Given Golden Angels has an unverified KYC for "Nila Das" outside Fund I
    When the MCP client calls "list_investor_kycs" with '{"query": {"investor_city_eq": "Pune"}}'
    Then the tool result names "Ravi Menon"
    And the tool result does not name "Nila Das"

  Scenario: Personal data stays unfilterable through a link
    When the MCP client calls "list_capital_commitments" with '{"query": {"investor_kyc_PAN_eq": "ABCDE1234F"}}'
    Then the tool result is an error naming "investor_kyc_PAN"

  # The company's "Show in filter" custom fields, as on the KYC page
  Scenario: KYCs filtered on a custom field
    Given Golden Angels has an unverified KYC for "Nila Das" outside Fund I
    And Golden Angels filters individual KYCs by the custom field "Risk Band", which is "High" for "Nila Das"
    When the MCP client calls "list_investor_kycs" with '{"query": {"risk_band_eq": "High"}}'
    Then the tool result names "Nila Das"
    And the tool result does not name "Ravi Menon"

  # E13 — Edge case: an attribute the ontology does not advertise is refused with the valid ones
  Scenario: Unknown filter
    When the MCP client calls "list_investor_kycs" with '{"query": {"PAN_eq": "ABCDE1234F"}}'
    Then the tool result is an error naming "PAN"

  # H21 — Happy path: the notices sent about a record, read or not, bounced or not
  Scenario: Notifications about a record
    Given Ravi Menon was sent the notice "Capital call 3 notice" which bounced
    When the MCP client calls "list_notifications" with the investor "Ravi Menon"
    Then the tool result names "Capital call 3 notice"
    And the tool result names "\"email_bounced\":true"

  # E30, X42 — Error case: a record type outside the allow-list is refused
  Scenario: Disallowed record type
    When the MCP client calls "list_notifications" with '{"record_type": "User", "record_id": 1}'
    Then the tool result is an error naming "record_type must be one of"

  # X41, X45 — Error case: another firm's record reads as not found
  Scenario: Another firm's record
    When the MCP client calls "list_record_history" with Blue Peak's investor "Zoya Khan"
    Then the tool result is an error naming "not found or no access"

  # H22, E31 — Happy path and edge case: bounces in a window of at most 90 days
  Scenario: Email bounces
    Given an email to "ravi@example.com" bounced on "2026-11-12"
    When the MCP client calls "list_email_bounces" with '{"from_date": "2026-11-01", "to_date": "2026-11-30"}'
    Then the tool result names "ravi@example.com"
    When the MCP client calls "list_email_bounces" with '{"from_date": "2026-01-01", "to_date": "2026-11-30"}'
    Then the tool result is an error naming "at most 90 days"

  # H23 — Happy path: a fund's allocation runs
  Scenario: Allocation runs
    Given Golden Angels has an allocation run for "2026-04-01" to "2026-06-30" that succeeded
    When the MCP client calls "list_allocation_runs" with '{"sort": "end_date desc"}'
    Then the tool result names "2026-06-30"
    And the tool result names "Success"

  # H24, H26, X43 — Happy path: formulas and one formula's rule; another firm's formula is not found
  Scenario: Formulas
    Given Golden Angels has the formula "Management Fee" described "2% a year on commitment"
    When the MCP client calls "list_fund_formulas" with '{"query": {"enabled_eq": true}}'
    Then the tool result names "Management Fee"
    And the tool result does not name "Blue Fee"
    When the MCP client calls "explain_fund_formula" for the formula "Management Fee"
    Then the tool result names "2% a year on commitment"
    And the tool result names "rule_in_words"
    And the tool result names "\"formula\":"
    When the MCP client calls "explain_fund_formula" for the formula "Blue Fee"
    Then the tool result is an error naming "not found or no access"

  # H28 — Happy path: approvals with their response counts
  Scenario: Approvals
    Given Golden Angels has the approval "Side letter consent" with 2 approved and 1 pending
    When the MCP client calls "list_approvals" with '{}'
    Then the tool result names "Side letter consent"
    And the tool result names "\"pending_count\":1"

  # H30 — Happy path: an upload's row counts and its first errors
  Scenario: Import uploads
    Given Golden Angels uploaded "KYC batch" with 10 rows, 2 failing with "PAN is invalid"
    When the MCP client calls "list_import_uploads" with '{"sort": "created_at desc"}'
    Then the tool result names "KYC batch"
    And the tool result names "PAN is invalid"

  # H32, E36 — Happy path: a record's changes, newest first, hidden fields left out
  Scenario: Record history
    Given Ravi Menon's city was changed to "Mumbai"
    When the MCP client calls "list_record_history" with the investor "Ravi Menon"
    Then the tool result names "Pune → Mumbai"

  # E34 — Error case: an account entry the user cannot see reads as not found
  Scenario: Explain an unknown account entry
    When the MCP client calls "explain_account_entry" with '{"id": 999999, "reporting_date": "2026-06-30"}'
    Then the tool result is an error naming "not found or no access"

  # H29 — Happy path: a record with no workflow says so
  Scenario: Workflow status without a workflow
    When the MCP client calls "get_workflow_status" with the investor "Ravi Menon"
    Then the tool result names "No workflow is running"

  # X48 — Error case: a KYC's history leaves out its address and other personal details
  Scenario: History hides personal details
    Given Ravi Menon's KYC address was changed to "12 Hill Road, Pune"
    When the MCP client calls "list_record_history" with the KYC of "Ravi Menon"
    Then the tool result does not name "12 Hill Road"
    And the tool result has no field named like "address, birth, bank, ifsc, email, phone, response"

  # X49 — Error case: an employee who may not allocate the fund sees none of its runs
  Scenario: Runs need allocate rights
    Given Golden Angels has an allocation run for "2026-04-01" to "2026-06-30" that succeeded
    And Meera is an employee with no fund access
    When the MCP client calls "list_allocation_runs" with '{}'
    Then the tool result does not name "2026-06-30"

  # X50 — Error case: working as an investor, Meera sees none of the firm's runs
  Scenario: Investor persona sees no runs
    Given Golden Angels has an allocation run for "2026-04-01" to "2026-06-30" that succeeded
    And Meera works as an investor
    When the MCP client calls "list_allocation_runs" with '{}'
    Then the tool result does not name "2026-06-30"

  # E39 — Edge case: with each switch off, an external client gets the same refusal as before the change
  Scenario Outline: External client refusals unchanged
    Given the MCP switch "<switch>" is off for Golden Angels
    When the MCP client posts the JSON-RPC method "tools/list"
    Then the MCP HTTP status should be 403
    And the MCP reply should be a JSON-RPC error with code <code> mentioning "<message>"

    Examples:
      | switch                 | code   | message                                                                                                   |
      | CapHive permission     | -32000 | MCP is not available for this organization. Contact CapHive to enable AI client integration.             |
      | the firm's own switch  | -32001 | MCP is not enabled for this organization. Contact your administrator to enable AI client integration.    |
      | Meera's role           | -32002 | Your role does not have MCP access. Contact your administrator to update allowed roles.                  |

  # X62 — Error case: an LP who may open another firm's fund sees only the notices sent to them on it,
  # never the notices that firm sent its own staff or other LPs (the notifications screen's rule)
  Scenario: An LP sees only their own notices on a GP's fund
    Given Blue Peak's LP "Zoya Khan" has an MCP token and can open Blue Peak's fund
    And Blue Peak sent "Partner fee memo" to its partner "Bina Rao" and "Your Q3 statement" to the LP about its fund
    When the MCP client calls "list_notifications" with Blue Peak's fund
    Then the tool result names "Your Q3 statement"
    And the tool result does not name "Partner fee memo"
    And the tool result does not name "Bina Rao"

  # X63 — Error case: an LP who may open another firm's fund reads none of that firm's change history
  Scenario: An LP reads no history of a GP's fund
    Given Blue Peak renamed its fund to "Blue Peak Fund One"
    And Blue Peak's LP "Zoya Khan" has an MCP token and can open Blue Peak's fund
    When the MCP client calls "list_record_history" with Blue Peak's fund
    Then the tool result is an empty list

  # S-1b, review finding — Happy path: an external /mcp client gets a document's signed download link; the Support
  # Assistant's own tools, running the same call, never do (they would be removed by the answer check as keys), and
  # still return the in-app view_link
  Scenario: Signed document links stay on /mcp
    Given Golden Angels has the portfolio company "Acme Robotics" with the document "Board Deck"
    When the MCP client lists the documents of the portfolio company
    Then the tool result names "download_file_url"
    And the tool result names "Board Deck"
    And the Support Assistant's tools return the same documents without "download_file_url" and with "view_link"
