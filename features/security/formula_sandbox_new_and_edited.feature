@funds @security
Feature: New and edited formulas must pass the formula allowlist, in every sandbox mode
  A formula saved after this change must pass the allowlist in config/formula_sandbox.yml, whatever FORMULA_SANDBOX
  says, so nothing new escapes it. The formulas stored before it are grandfathered: they keep saving and running
  exactly as they do, an edit is refused only for what it adds, and copying a fund's formulas inside the same firm
  keeps working. The run-time check (off / log / enforce) is unchanged.
  Brief: docs/security/eval_entry_points_fixes.md#sb1

  Background:
    Given Im logged in as a user "first_name=Meera" for an entity "entity_type=Investment Fund;enable_funds=true;currency=INR"
    And the user has role "company_admin"
    And the user has role "support"
    And there is a fund "name=Golden Angels Fund I" for the entity
    And the formula sandbox mode is "off"

  # SB1-X1 — Edge case: in off mode, a new formula that reads another fund's investments is refused on the New Fund
  # Formula screen; the same formula pinned to its own fund saves
  @security
  Scenario: SB1-X1 A new formula outside the allowlist is refused in off mode
    When I create the fund formula "Peer Investments" of type "GenerateAccountEntry" with "PortfolioInvestment.where(fund_id: 999).sum(:amount_cents)"
    Then I see "uses something formulas may not use: constant call PortfolioInvestment.where (not pinned to fund_id)"
    And the fund has no formula "Peer Investments"
    When I create the fund formula "Own Investments" of type "GenerateAccountEntry" with "PortfolioInvestment.where(fund_id: @fund.id).sum(:amount_cents)"
    Then I see "Fund formula was successfully created"

  # SB1-H1 — Happy path: a formula stored before the change, outside the allowlist, still saves when it is renamed and
  # when its text changes without adding anything new
  @security
  Scenario: SB1-H1 A stored formula keeps saving
    Given the fund has a stored "GenerateAccountEntry" formula "PortfolioInvestment.where(fund_id: capital_commitment.fund_id).pluck(:id).size"
    When I rename the fund formula "C2 stored GenerateAccountEntry" to "Investment Count"
    Then I see "Fund formula was successfully updated"
    When I change the formula of "Investment Count" to "PortfolioInvestment.where(fund_id: capital_commitment.fund_id).pluck(:id).size * 2"
    Then I see "Fund formula was successfully updated"
    And the stored formula is still "PortfolioInvestment.where(fund_id: capital_commitment.fund_id).pluck(:id).size * 2"

  # SB1-X2 — Edge case: an edit that adds a new kind of violation to a stored formula is refused, naming only what it
  # added; the stored text is unchanged
  @security
  Scenario: SB1-X2 An edit that adds a violation is refused
    Given the fund has a stored "GenerateAccountEntry" formula "PortfolioInvestment.where(fund_id: capital_commitment.fund_id).pluck(:id).size"
    When I change the formula of "C2 stored GenerateAccountEntry" to "PortfolioInvestment.where(fund_id: capital_commitment.fund_id).pluck(:id).size + CapitalRemittance.where(id: 1).count"
    Then I see "uses something formulas may not use: constant call CapitalRemittance.where (not pinned to fund_id)"
    And the stored formula is still "PortfolioInvestment.where(fund_id: capital_commitment.fund_id).pluck(:id).size"

  # SB1-X3 — Edge case: a stored Cumulate formula's text is a name, never evaluated; changing its rule type so the text
  # is evaluated counts as new code, with nothing grandfathered
  @security
  Scenario: SB1-X3 A rule type change that starts evaluating the text is checked
    Given the fund has a stored "CumulateAccountEntry" formula "PortfolioInvestment.where(fund_id: 999).count"
    When I change the rule type of "C2 stored CumulateAccountEntry" to "GenerateAccountEntry"
    Then I see "uses something formulas may not use: constant call PortfolioInvestment.where (not pinned to fund_id)"

  # SB1-H2 — Happy path: support copies formulas into another fund of the same firm from the Fund Formulas screen; a
  # stored formula outside the allowlist copies too (the firm already has that exact text)
  @security
  Scenario: SB1-H2 Copying formulas inside the firm keeps every formula
    Given the fund has a stored "GenerateAccountEntry" formula "PortfolioInvestment.where(fund_id: capital_commitment.fund_id).pluck(:id).size"
    And the firm has a second fund "Golden Angels Fund II"
    When I copy the formulas of "Golden Angels Fund I" into "Golden Angels Fund II"
    Then I see "1 formula copied from Golden Angels Fund I"
    And "Golden Angels Fund II" has the formula "C2 stored GenerateAccountEntry"

  # SB1-X4 — Edge case: the Copy formulas screen offers only this firm's funds that have formulas: never another
  # firm's fund, so a formula never copies across firms
  @security
  Scenario: SB1-X4 The copy screen offers only this firm's funds
    Given the fund has a formula "Own Count" of type "GenerateAccountEntry" with "PortfolioInvestment.where(fund_id: @fund.id).count"
    And the firm has a second fund "Golden Angels Fund II"
    And another firm has the fund "Other Firm Fund" with a formula
    When I open Copy formulas for "Golden Angels Fund II"
    Then the funds to copy from are "Golden Angels Fund I"

  # SB1-X7 — Edge case: Copy formulas is for CapHive support only; a company admin sees no button, and opening the
  # screen directly is refused
  @security
  Scenario: SB1-X7 Copy formulas is support only
    Given the fund has a formula "Own Count" of type "GenerateAccountEntry" with "PortfolioInvestment.where(fund_id: @fund.id).count"
    And the firm has a second fund "Golden Angels Fund II"
    And the user no longer has the role "support"
    When I open the formulas of "Golden Angels Fund II"
    Then the Fund Formulas screen has no "Copy formulas" button
    When I open Copy formulas for "Golden Angels Fund II" by its address
    Then the copy screen is refused

  # SB1-X5 — Edge case: in off mode, support editing a formula call fee cannot add a method outside the allowlist; a
  # change that stays inside it saves
  @security
  Scenario: SB1-X5 An edited call-fee formula is checked in off mode
    Given there is an existing investor "" with "1" users
    And the investors are added to the fund
    And there are capital commitments of "orig_folio_committed_amount_cents=100000000" from each investor
    And there is a capital call "percentage_called=10"
    And the call has a formula fee "Setup Fee" with the formula "capital_commitment.committed_amount_cents * 0.01"
    When I open the edit form of the call
    And I change the notes of the fee "Setup Fee" to "capital_commitment.committed_amount_cents.fdiv(100)"
    And I save the call form
    Then I see "uses something formulas may not use: method fdiv"
    And the fee "Setup Fee" has the notes "capital_commitment.committed_amount_cents * 0.01"
    When I open the edit form of the call
    And I change the notes of the fee "Setup Fee" to "capital_commitment.committed_amount_cents * 0.02"
    And I save the call form
    Then I see "Capital call was successfully updated"
    And the fee "Setup Fee" has the notes "capital_commitment.committed_amount_cents * 0.02"

  # SB1-X6 — Edge case: in off mode, a new Calculation custom field outside the allowlist is refused; one inside it is not
  @security
  Scenario: SB1-X6 A new Calculation field is checked in off mode
    When I validate a Calculation custom field with meta_data "GC.stat.size"
    Then the custom field is refused by the formula sandbox with "constant call GC.stat"
    When I validate a Calculation custom field with meta_data "(committed_amount_cents * 25 / 100.0).round(2)"
    Then the custom field has no formula sandbox error
