# add-jarvis-console "This page pill" — Jarvis opened on a record's page only looks at that record, and the SERVER holds the limit.
# The owner asked on Fund 1's page for the portfolio investments by value and got rows of every fund. Worked examples:
# business-rules.md (H150–H153, E190–E195, X140–X143). Gemini is never called; the browser's relay is posted directly.
@jarvis @ai
Feature: Jarvis "This page" limit

  Background:
    Given "Meera Iyer" is a GP user at "Demo Capital" with Jarvis on
    And Demo Capital has the funds "Fund 1" and "One" with a portfolio investment each

  # H150 — Happy path: on Fund 1's page a lookup with no fund filter returns only Fund 1's rows, and the table says so
  @rack_test
  Scenario: Lookup limited to the page's fund
    When Meera starts Jarvis from the page of the fund "Fund 1"
    And Meera forwards tool call "list_portfolio_investments" as "fc_1" for turn 1 with:
      """
      {"sort": "fmv desc"}
      """
    Then Jarvis answers 200
    And the answer holds 1 rows for the model
    And the rows of the answer belong to the fund "Fund 1"
    When Meera forwards tool call "show_table" as "fc_2" for turn 1 with:
      """
      {"call_ref": "fc_1", "columns": ["portfolio_company_name", "fmv"]}
      """
    Then the screen shows the header "This page: Fund 1"

  # E190 — Edge case: the model names another fund (alone, alongside the page's, or behind an "or"). Nothing runs and the model is
  # told to ask the user to switch "This page" off: swapping in Fund 1 would have Jarvis read Fund 1's figures as the other fund's
  @rack_test
  Scenario Outline: The model asks about another fund
    When Meera starts Jarvis from the page of the fund "Fund 1"
    And Meera forwards tool call "list_portfolio_investments" as "fc_1" for turn 1 with:
      """
      {"query": <query>}
      """
    Then Jarvis answers 200
    And the model hears "a record other than Fund 1"
    And the lookup "fc_1" is recorded as "refused"
    And the session counts 0 lookups

    Examples:
      | query                                                                   |
      | {"fund_id_eq": {fund_one}}                                              |
      | {"fund_id_in": [{fund_one}, {fund_1}]}                                  |
      | {"m": "or", "fund_id_eq": {fund_one}, "portfolio_company_name_cont": ""} |

  # E190 — Edge case: a second fund beside the page's own, to compare with (other_fund_id), is outside the page too
  @rack_test
  Scenario: The model asks to compare the page's fund with another
    When Meera starts Jarvis from the page of the fund "Fund 1"
    And Meera forwards tool call "check_fund_formulas" as "fc_1" for turn 1 with:
      """
      {"view": "changes", "other_fund_id": {fund_one}}
      """
    Then Jarvis answers 200
    And the model hears "a record other than Fund 1"
    And the lookup "fc_1" is recorded as "refused"

  # E196 — Edge case: naming the page's own fund, or OR-ing other fields, still runs, limited to Fund 1
  @rack_test
  Scenario Outline: The model cannot widen the limit
    When Meera starts Jarvis from the page of the fund "Fund 1"
    And Meera forwards tool call "list_portfolio_investments" as "fc_1" for turn 1 with:
      """
      {"query": <query>}
      """
    Then the answer holds 1 rows for the model
    And the rows of the answer belong to the fund "Fund 1"

    Examples:
      | query                                                                    |
      | {"fund_id_eq": {fund_1}}                                                 |
      | {"m": "or", "portfolio_company_name_cont": "Acme"}                       |

  # H151 — Happy path: switching the pill off lets lookups cross funds; on again limits them again
  @rack_test
  Scenario: Pill off and on
    When Meera starts Jarvis from the page of the fund "Fund 1"
    And Meera switches "This page" off
    Then the page limit answers on "false"
    When Meera forwards tool call "list_portfolio_investments" as "fc_1" for turn 1 with:
      """
      {"query": {"quantity_gt": 0}}
      """
    Then the answer holds 2 rows for the model
    When Meera switches "This page" on
    And Meera forwards tool call "list_portfolio_investments" as "fc_2" for turn 1 with:
      """
      {}
      """
    Then the answer holds 1 rows for the model

  # E191 — Edge case: a lookup that cannot be limited to the record is not run, costs nothing and is recorded as refused
  @rack_test
  Scenario: Lookup that cannot be limited
    When Meera starts Jarvis from the page of the fund "Fund 1"
    And Meera forwards tool call "list_deals" as "fc_1" for turn 1 with:
      """
      {}
      """
    Then Jarvis answers 200
    And the answer for the model says "That lookup can't be limited to Fund 1. Ask the user to switch off 'This page' to look across records."
    And the lookup "fc_1" is recorded as "refused"
    And the session counts 0 lookups

  # E196 — Edge case (owner, Dec 19, 2026): a company belongs to a fund through its investments. On Fund 1's page the companies lookup
  # runs, limited to the companies Fund 1 holds; asking by name for one Fund 1 holds and one it does not returns only Fund 1's
  @rack_test
  Scenario: The fund's companies, through its investments
    When Meera starts Jarvis from the page of the fund "Fund 1"
    And Meera forwards tool call "list_portfolio_companies" as "fc_1" for turn 1 with:
      """
      {}
      """
    Then Jarvis answers 200
    And the answer's companies are "Acme Robotics"
    When Meera forwards tool call "list_portfolio_companies" as "fc_2" for turn 1 with:
      """
      {"query": {"investor_name_in": ["Acme Robotics", "Zeta Labs"]}}
      """
    Then the answer's companies are "Acme Robotics"

  # E197 — Edge case: a company's own page tools run for a company the fund holds, and are refused for one it does not
  @rack_test
  Scenario: A company's snapshot from the fund's page
    When Meera starts Jarvis from the page of the fund "Fund 1"
    And Meera asks for the snapshot of the company "Acme Robotics" as "fc_1"
    Then Jarvis answers 200
    And the lookup "fc_1" is recorded as "ok"
    When Meera asks for the snapshot of the company "Zeta Labs" as "fc_2"
    Then the answer for the model says "a record other than Fund 1"
    And the lookup "fc_2" is recorded as "refused"

  # E192 — Edge case: a name resolver is not limited; resolving "One" while on Fund 1 still works
  @rack_test
  Scenario: Resolvers are not limited
    When Meera starts Jarvis from the page of the fund "Fund 1"
    And Meera forwards tool call "resolve_fund" as "fc_1" for turn 1 with:
      """
      {"name": "One"}
      """
    Then Jarvis answers 200
    And the lookup "fc_1" is recorded as "ok"

  # E193 — Edge case: on a capital call's page a remittances lookup is limited to that call
  @rack_test
  Scenario: Capital call page
    Given Demo Capital has the fund "Fund II" with the capital call "Call 4" and 2 investors late
    And Demo Capital's capital call "Call 5" has 3 investors late
    When Meera starts Jarvis from the page of her call "Call 4"
    And Meera forwards tool call "list_capital_remittances" as "fc_1" for turn 1 with:
      """
      {}
      """
    Then the answer holds 2 rows for the model

  # E194 — Edge case: a screen (no record) has no limit and no pill
  @rack_test
  Scenario: List page has no limit
    When Meera starts Jarvis from the capital calls list
    Then Jarvis answers 201
    And the session has no page limit
    And Meera forwards tool call "list_portfolio_investments" as "fc_1" for turn 1 with:
      """
      {"query": {"quantity_gt": 0}}
      """
    And the answer holds 2 rows for the model

  # H152 — the instruction tells Gemini the limit exists and that it must say so
  @rack_test
  Scenario: The model is told
    When Meera starts Jarvis from the page of the fund "Fund 1"
    Then the instruction given to Gemini includes "pill starts ON"
    And the instruction given to Gemini includes "Fund 1"

  # H153 — the deep dive carries the page's record, as before
  @rack_test
  Scenario: Page limit is stored on the session
    When Meera starts Jarvis from the page of the fund "Fund 1"
    Then the session is limited to the fund "Fund 1"

  # Browser: the pill is on the record's page, not on the dashboard; clicking it flips the words and the server's limit (X143 sits in security)
  @javascript
  Scenario: The pill on a fund page
    When Meera visits the page of the fund "Fund 1"
    And Meera presses Alt+J
    Then Jarvis is open and listening
    And the "This page" pill is on and says "Included in your question"
    When Meera clicks the "This page" pill
    Then the "This page" pill is off and says "Left out — click to include"
    And the session's page limit is off on the server
    When Meera clicks the "This page" pill
    Then the session's page limit is on on the server
    And the fake Gemini was told "[Scope] Lookups are now limited to Fund 1."

  @javascript
  Scenario: No pill on the dashboard
    When Meera opens the dashboard
    And Meera presses Alt+J
    Then the panel state is "Listening"
    And there is no "This page" pill
