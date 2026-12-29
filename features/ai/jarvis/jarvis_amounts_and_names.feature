# CFO review (docs/modules/ai/jarvis/jarvis_cfo_review.md) rows B2 and B3: every amount the model may say arrives with its words, and a name
# that matches one record exactly is that record. Business rules: openspec/changes/add-jarvis-wow/business-rules.md (H421, E444-E451, X419).
# Gemini is never called; the browser's relay is posted directly.
@jarvis @ai @rack_test
Feature: Jarvis amounts in words and exact names

  Background:
    Given "Meera Iyer" is a GP user at "Demo Capital" with Jarvis on

  # H421 — CFO review B2: a list longer than the spoken-words limit still carries words, and no raw rupee figure reaches the model
  Scenario: Long list carries spoken words
    Given the KPI tool will answer 60 rows of "₹36,00,00,000.00" each
    And Meera has started Jarvis
    When Meera forwards tool call "list_portfolio_kpis" as "fc_l1" for turn 1 with:
      """
      {}
      """
    Then the row of "Holding 059" says "fmv_spoken" as "36.0 crore rupees"
    And the row of "Holding 059" has no "fmv"
    And the answer for the model has no raw money in its rows
    # KPI values are as at a date: they are never added up into a spoken total (review finding 12, 2026-12-20)
    And the answer for the model has no spoken total of "fmv"

  # E444 — CFO review B2: a short list keeps the exact figure beside its words
  Scenario: Short list keeps both
    Given the KPI tool will answer 3 rows of "₹36,00,00,000.00" each
    And Meera has started Jarvis
    When Meera forwards tool call "list_portfolio_kpis" as "fc_l2" for turn 1 with:
      """
      {}
      """
    Then the row of "Holding 000" says "fmv" as "₹36,00,00,000.00"
    And the row of "Holding 000" says "fmv_spoken" as "36.0 crore rupees"

  # E445 — CFO review B2: a KPI of 7,560 crore is said in crore, never as billions
  Scenario: KPI in crores
    Given the KPI tool will answer the rows:
      """
      [{"investor": "Acme", "value": 7560.0, "data_type": "money", "denomination": "crores", "currency": "INR", "unit": "crores"}]
      """
    And Meera has started Jarvis
    When Meera forwards tool call "list_portfolio_kpis" as "fc_k1" for turn 1 with:
      """
      {}
      """
    Then the row of "Acme" says "value_spoken" as "7,560 crore rupees"

  # E446 — CFO review B2: a KPI with no unit is a plain number, "units not recorded", and the result tells the model so
  Scenario: KPI without a unit
    Given the KPI tool will answer the rows:
      """
      [{"investor": "Acme", "value": 9300.0}]
      """
    And Meera has started Jarvis
    When Meera forwards tool call "list_portfolio_kpis" as "fc_k2" for turn 1 with:
      """
      {}
      """
    Then the row of "Acme" says "value_spoken" as "9,300, units not recorded"
    And the summary says "units not recorded"

  # E447 — CFO review B2: percentages and counts are said with their own unit, and a dollar KPI in millions stays in millions
  Scenario: KPI percentage and dollar millions
    Given the KPI tool will answer the rows:
      """
      [{"investor": "Pct", "value": 12.5, "data_type": "percentage", "unit": "%"},
       {"investor": "Usd", "value": 42.0, "data_type": "money", "denomination": "millions", "currency": "USD"},
       {"investor": "Cnt", "value": 120, "data_type": "numeric", "unit": "number"}]
      """
    And Meera has started Jarvis
    When Meera forwards tool call "list_portfolio_kpis" as "fc_k3" for turn 1 with:
      """
      {}
      """
    Then the row of "Pct" says "value_spoken" as "12.5 percent"
    And the row of "Usd" says "value_spoken" as "42 million dollars"
    And the row of "Cnt" says "value_spoken" as "120"

  # E448 — CFO review B3: "fund one" is Fund 1 alone, not Fund 1 and Showcase Fund I
  Scenario: Fund one
    Given Demo Capital has the funds "Fund 1", "Showcase Fund I" and "Fund II"
    And Meera has started Jarvis
    When Meera asks "resolve_fund" for the name "fund one" as "r1"
    Then the name resolves to "one" with the names "Fund 1"

  # E449 — CFO review B3: "Private Limited", "Pvt Ltd" and a short look-alike: only the exact name once folded
  Scenario: Private Limited
    Given Demo Capital has the investors "S Pvt Ltd", "SS" and "Arora Holdings"
    And Meera has started Jarvis
    When Meera asks "resolve_investor" for the name "S Private Limited" as "r1"
    Then the name resolves to "one" with the names "S Pvt Ltd"

  # E450 — CFO review B3: a one-letter word matches whole words only, never inside another name
  Scenario: Investor A
    Given Demo Capital has the investors "Investor A", "Arjun Mehta" and "Investor B"
    And Meera has started Jarvis
    When Meera asks "resolve_investor" for the name "Investor A" as "r1"
    Then the name resolves to "one" with the names "Investor A"
    When Meera asks "resolve_investor" for the name "Investor C" as "r2"
    Then the answer names no "Arjun Mehta"

  # E451 — CFO review B3: the page the user is on breaks a tie between two exact names
  Scenario: Page breaks the tie
    Given Demo Capital has the funds "Fund 1", "Fund I" and "Fund II"
    And Meera has started Jarvis
    When Meera is on the page of fund "Fund I" and asks "resolve_fund" for the name "fund one" as "r1"
    Then the name resolves to "one" with the names "Fund I"

  # X419 — CFO review B3: two exact names and no page still ask which
  Scenario: Two exact names ask
    Given Demo Capital has the funds "Fund 1", "Fund I" and "Fund II"
    And Meera has started Jarvis
    When Meera asks "resolve_fund" for the name "fund one" as "r1"
    Then the name resolves to "several" with the names "Fund 1, Fund I"
