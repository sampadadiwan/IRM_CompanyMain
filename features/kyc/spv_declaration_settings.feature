# Each firm's own US declaration: wording, choices, statements to tick, validity and reuse
# (openspec/changes/us-spv-investor-onboarding/business-rules.md, section 5).
@kyc @us_spv
Feature: Declaration settings of a US SPV

  Background:
    Given Juniper Ventures runs the US SPV "Northstar SPV I"
    And the firm has the SPV feature
    And "Maya Chen" is an individual investor with a KYC

  # H18 — Happy path: the investor reads the firm's words, the meaning decides, and the exact words are kept
  @us_site
  Scenario: The firm's own wording
    Given "Maya Chen" has committed $100000 to "Northstar SPV I"
    When I change the declaration of the SPV "Northstar SPV I" to:
      | statement | I have read the Northstar terms & "risks" <b>twice</b>. |
      | income    | I earn over $200,000 a year                              |
      | months    | 24                                                       |
    Then the declaration settings of "Northstar SPV I" read "Your own wording, valid 24 months"
    When the investor "Maya Chen" answers the declaration of "Northstar SPV I" with "I earn over $200,000 a year"
    Then the declaration page of "Maya Chen" shows the statement and the choice "I earn over $200,000 a year"
    When I am back as the fund and accept the declaration of "Maya Chen"
    Then the declaration of "Maya Chen" means "income" and is valid for 24 months
    And the member "Maya Chen" of "Northstar SPV I" is "Eligible"

  # H19 — Happy path: a required statement holds signing until ticked; the answers keep the words, who and when
  @us_site
  Scenario: Statements ticked once for the SPV
    Given the investor "Maya Chen" has an accepted declaration
    And "Maya Chen" has an approved agreement to sign for "Northstar SPV I"
    When I add the required statement "I have read the offering documents" and the optional "Send me updates" to "Northstar SPV I"
    Then the member "Maya Chen" of "Northstar SPV I" is "Blocked" because "1 required statement not ticked yet"
    And the member "Maya Chen" of "Northstar SPV I" is "Blocked" because "Ask the investor to tick the statements on their KYC page"
    When I open the agreement of "Maya Chen"
    Then there is no send button and the page says "1 required statement not ticked yet"
    When the investor "Maya Chen" ticks "I have read the offering documents" for "Northstar SPV I"
    Then the KYC of "Maya Chen" says "Nothing: ready to sign" for "Northstar SPV I"
    And the statements of "Maya Chen" for "Northstar SPV I" are kept as "I have read the offering documents" agreed and "Send me updates" not ticked
    When I am back as the fund
    And I open the agreement of "Maya Chen"
    Then the send button is offered

  # H20 — Happy path: a new SPV starts with its template's declaration; a later template edit leaves it alone
  @us_site
  Scenario: Copied from the template
    Given the SPV template "US co-invest" without a source fund
    When I change the declaration of the template "US co-invest" to the statement "Template words"
    And I create the SPV "Juniper SPV II" from the template "US co-invest"
    Then the declaration screen of "Juniper SPV II" shows the statement "Template words"
    When I change the declaration of the template "US co-invest" to the statement "Later words"
    Then the declaration screen of "Juniper SPV II" shows the statement "Template words"

  # H21 — Happy path: identical wording of the firm's own is reused, but the statements are ticked for each SPV
  @us_site
  Scenario: Reused where the wording is identical
    Given there is the US SPV "Juniper SPV III"
    And both "Northstar SPV I" and "Juniper SPV III" have the statement "Our words" and the required checkbox "I accept the terms"
    And the investor "Maya Chen" has an accepted declaration given for "Northstar SPV I"
    And "Maya Chen" has committed $50000 to "Northstar SPV I"
    And "Maya Chen" has committed $50000 to "Juniper SPV III"
    When the investor "Maya Chen" ticks "I accept the terms" for "Northstar SPV I"
    Then the KYC of "Maya Chen" says "Nothing: ready to sign" for "Northstar SPV I"
    And the KYC of "Maya Chen" says "Tick 1 required statement" for "Juniper SPV III"

  # H22 — Happy path: a required statement holds a payment as other blocks do
  @us_site
  Scenario: Statement holds a capital call payment
    Given "J. Romero" is an individual investor with a KYC
    And "Lee Park" is an individual investor with a KYC
    And the investor "Maya Chen" has an accepted declaration
    And an approved call of "Northstar SPV I" with "Maya Chen", "J. Romero" and "Lee Park"
    When I add the required statement "I have read the offering documents" and the optional "Send me updates" to "Northstar SPV I"
    And I record a payment from "Maya Chen"
    Then the payment is refused because "Maya Chen is Blocked for this SPV — 1 required statement not ticked yet"

  # E29 — Edge case: a declaration from before wording was kept still counts, and reads as the standard wording
  @us_site
  Scenario: Existing declarations stay valid
    Given the investor "Maya Chen" has an accepted declaration
    And the declarations of "Maya Chen" are from before wording was kept
    And "Maya Chen" has committed $100000 to "Northstar SPV I"
    Then the member "Maya Chen" of "Northstar SPV I" is "Eligible"
    And the declaration page of "Maya Chen" shows the choice "Income over $200,000 in each of the last two years, and expected this year"
    When I save the declaration of the SPV "Northstar SPV I" unchanged
    Then the member "Maya Chen" of "Northstar SPV I" is "Eligible"

  # E30 — Edge case: changed wording is asked again, in that SPV only, and the old words stay on the old declaration
  @us_site
  Scenario: Different wording needs a new declaration
    Given the investor "Maya Chen" has an accepted declaration
    And there is the US SPV "Juniper SPV III"
    And "Maya Chen" has committed $50000 to "Northstar SPV I"
    And "Maya Chen" has committed $50000 to "Juniper SPV III"
    When I change the declaration of the SPV "Northstar SPV I" to:
      | income | I earn over $200,000 a year |
    Then the member "Maya Chen" of "Northstar SPV I" is "Blocked" because "This SPV's declaration has its own wording: a new one is needed"
    And the member "Maya Chen" of "Juniper SPV III" is "Eligible"
    And the KYC of "Maya Chen" says "Complete a declaration" for "Northstar SPV I"
    And the declaration page of "Maya Chen" shows the choice "Income over $200,000 in each of the last two years, and expected this year"

  # E31 — Edge case: each SPV counts its own months from the acceptance, and its own expiry is told once
  @us_site
  Scenario: Validity differs between SPVs
    Given the investor "Maya Chen" has a declaration accepted 7 months and 10 days ago
    And there is the US SPV "Juniper SPV III"
    And Dana is tagged Compliance at the firm
    And "Maya Chen" has committed $50000 to "Northstar SPV I"
    And "Maya Chen" has committed $50000 to "Juniper SPV III"
    When I change the declaration of the SPV "Northstar SPV I" to:
      | months | 6 |
    Then the member "Maya Chen" of "Northstar SPV I" is "Blocked" because "Eligibility evidence expired on"
    And the member "Maya Chen" of "Juniper SPV III" is "Eligible"
    When I change the declaration of the SPV "Northstar SPV I" to:
      | months | 8 |
    Then the member "Maya Chen" of "Northstar SPV I" is "Eligible"
    When the nightly SPV compliance job runs
    And the nightly SPV compliance job runs
    Then Dana has 1 notice saying "Northstar SPV I: the eligibility evidence of Maya Chen expires on"
    And Dana has 0 notices saying "Juniper SPV III: the eligibility evidence"

  # E32 — Edge case: a statement whose words change is a new statement; the old answer is kept
  @us_site
  Scenario: Changed statement is asked again
    Given the investor "Maya Chen" has an accepted declaration
    And "Maya Chen" has committed $100000 to "Northstar SPV I"
    And the SPV "Northstar SPV I" has the required checkbox "I accept the terms" already ticked by "Maya Chen"
    When I change the statement "I accept the terms" of "Northstar SPV I" to "I accept the terms of June"
    Then the member "Maya Chen" of "Northstar SPV I" is "Blocked" because "1 required statement not ticked yet"
    And the statements page of "Maya Chen" for "Northstar SPV I" lists "I accept the terms" as agreed

  # E33 — Edge case: an event disclosed on another SPV's wording counts here until the fund has reviewed it
  @us_site
  Scenario: Disqualifying event disclosed elsewhere
    Given the investor "Maya Chen" has an accepted declaration
    And there is the US SPV "Juniper SPV III"
    And the SPV "Juniper SPV III" has the statement "Other words"
    And "Maya Chen" has committed $50000 to "Northstar SPV I"
    And the investor "Maya Chen" disclosed a disqualifying event in a newer declaration for "Juniper SPV III"
    Then the member "Maya Chen" of "Northstar SPV I" is "Needs review" because "A disqualifying event on another declaration is waiting for review"
    When I accept the declaration of "Maya Chen"
    Then the member "Maya Chen" of "Northstar SPV I" is "Blocked" because "Disclosed a disqualifying event on another declaration"

  # E34 — Edge case: owners are counted from the declaration given on this SPV's own wording
  @us_site
  Scenario: Limits use this SPV's own declaration
    Given "Cedar Ridge LLC" is a company investor with a KYC
    And there is the US SPV "Juniper SPV III"
    And the SPV "Juniper SPV III" has the statement "Other words"
    And the investor "Cedar Ridge LLC" has an accepted declaration counting 5 owners
    And the investor "Cedar Ridge LLC" has an accepted declaration given for "Juniper SPV III"
    And "Cedar Ridge LLC" has committed $50000 to "Northstar SPV I"
    When I open the members tab of "Northstar SPV I"
    Then the SPV counts 5 of 100 investors, "no warning"

  # E35 — Edge case: before any commitment the standard wording is offered only if an SPV of the firm uses it
  @us_site
  Scenario: No commitment yet and every SPV has its own wording
    Given the SPV "Northstar SPV I" has the statement "Our words"
    Then the KYC page of "Maya Chen" says a declaration comes with a commitment
    Given there is the US SPV "Juniper SPV III"
    Then the KYC page of "Maya Chen" offers the declaration

  # E36 — Edge case: the firm changes the words while the form is open; nothing is recorded until they are read again
  @us_site
  Scenario: Wording changed while answering
    Given "Maya Chen" has committed $100000 to "Northstar SPV I"
    When the investor "Maya Chen" opens the declaration of "Northstar SPV I", which then gets the statement "New words"
    And the open declaration is sent
    Then the page asks to read "New words" again and nothing is recorded for "Maya Chen"
    When the open declaration is sent
    Then "Maya Chen" has 1 declaration with the statement "New words"

  # E37 — Edge case: with reuse off, identical wording is not enough
  @us_site
  Scenario: Reuse switched off
    Given the investor "Maya Chen" has an accepted declaration
    And "Maya Chen" has committed $100000 to "Northstar SPV I"
    When I switch off reuse for the SPV "Northstar SPV I"
    Then the member "Maya Chen" of "Northstar SPV I" is "Blocked" because "This SPV needs its own declaration"
    When the investor "Maya Chen" answers the declaration of "Northstar SPV I" with "Income over $200,000 in each of the last two years, and expected this year"
    And I am back as the fund and accept the declaration of "Maya Chen"
    Then the member "Maya Chen" of "Northstar SPV I" is "Eligible"

  # E38 — Edge case: a hidden choice is not shown; an added one follows the meaning it was given
  @us_site
  Scenario: Hidden and added choices
    Given "Maya Chen" has committed $100000 to "Northstar SPV I"
    When I hide "income" and add "I would rather not say" meaning "None of these (blocks)" on the SPV "Northstar SPV I"
    And the investor "Maya Chen" answers the declaration of "Northstar SPV I" with "I would rather not say"
    Then the declaration page of "Maya Chen" does not mention "Income over $200,000 in each"
    When I am back as the fund and accept the declaration of "Maya Chen"
    Then the member "Maya Chen" of "Northstar SPV I" is "Blocked" because "Does not qualify as an accredited investor"

  # X11 — Error case: "None of these" cannot be dropped, and somebody must be able to qualify
  @us_site
  Scenario: Choices that cannot be saved
    When I hide every choice for people on the SPV "Northstar SPV I"
    Then the declaration settings are refused with "People: offer at least one choice that qualifies"
    When I post declaration settings without "None of these" for "Northstar SPV I"
    Then the SPV "Northstar SPV I" still has the standard wording

  # X12 — Error case: a declaration lasts 1 to 60 months
  @us_site
  Scenario: Months out of range
    When I post declaration settings lasting 61 months for "Northstar SPV I"
    Then the SPV "Northstar SPV I" still has the standard wording

  # X13 — Error case: a required statement left out is refused by the server too
  @us_site
  Scenario: Required statement not ticked
    Given the investor "Maya Chen" has an accepted declaration
    And "Maya Chen" has committed $100000 to "Northstar SPV I"
    And the SPV "Northstar SPV I" has the required checkbox "I accept the terms"
    When the investor "Maya Chen" sends the statements of "Northstar SPV I" with nothing ticked
    Then the statements are refused with "Tick every required statement to go on"

  # X14 — Error case: a choice this SPV hides is refused whoever posts it
  @us_site
  Scenario: Hidden choice posted
    Given "Maya Chen" has committed $100000 to "Northstar SPV I"
    And the SPV "Northstar SPV I" hides the choice "income"
    When I post a declaration for "Maya Chen" in "Northstar SPV I" with the choice "income"
    Then "Maya Chen" has 0 declarations

  # E39 — Edge case: the India site has them too: the firm's SPV switch decides, not the site
  Scenario: India site has declaration settings
    Then the declaration screen of "Northstar SPV I" shows the statement ""

  # E40 — Edge case: no SPV switch, no declaration settings
  Scenario: SPV feature switched off
    Given the firm's SPV feature is switched off
    Then there are no declaration settings for "Northstar SPV I"
