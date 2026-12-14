# add-sablon-template-check phase 3 — the Support Assistant reads the Template Check through the real chat
# window: it loads the document templates guide, looks the template up (check_document_template), and, for
# one investor, says how each condition comes out — never the investor's values.
# Worked examples: openspec/changes/add-sablon-template-check/business-rules.md (H11, H12, E43–E48, E57, E58,
# X10–X12)
@support_assistant
Feature: Support Assistant checks a document template

  Background:
    Given "Meera Iyer" is a GP user at "Golden Angels" with the fund "Golden Angels Fund I" and the Support Assistant on
    And the fund has the template "FATCA check" made from "fatca_broken"

  # H11 — Happy path: the guide is loaded, the lookup lists the 7 problems, the answer shows the field name
  # E48 — Edge case: the template had no stored check; the lookup checks it and stores the result
  Scenario: Check a template
    Given the model will load the guide "document_templates"
    And the model will look up the template "FATCA check"
    And the model will answer:
      """
      ## Summary
      The UBO 3 condition is written `=investor_kyc.custom_fields.compare_ubo_no_gteq_3:if`, with an equals sign, so the page always prints.

      ## What to do
      1. Open the template in Word and press Alt+F9.
      2. Delete the = at the start of the field, then replace the file with Edit.
      """
    When Meera asks the Support Assistant "What's wrong with the FATCA check template?"
    Then the Support Assistant answers "=investor_kyc.custom_fields.compare_ubo_no_gteq_3:if"
    And the lookup "load_skill" returned "Document templates — how to troubleshoot them"
    And the lookup "check_document_template" returned "\"problem_count\":7"
    And the answer recorded the steps "Reading the template guide › Checking the template"
    And the model's instructions say "load_skill with skill_name \"document_templates\""
    And the template "FATCA check" has a stored check from the Support Assistant

  # E47 — Edge case: only the names the lookup returned are kept; any other identifier is still removed
  Scenario: Other identifier still removed
    Given the model will look up the template "FATCA check"
    And the model will answer:
      """
      ## Summary
      The field `=investor_kyc.custom_fields.compare_ubo_no_gteq_3:if` is read by capital_commitment_doc_generator as a value.
      """
    When Meera asks the Support Assistant "What's wrong with the FATCA check template?"
    Then the Support Assistant answers "=investor_kyc.custom_fields.compare_ubo_no_gteq_3:if"
    And the Support Assistant answer does not show "capital_commitment_doc_generator"

  # H12 — Happy path: for Delta LLP (ubo_no 2) the UBO 2 condition is Yes and UBO 3 is No; no KYC values
  Scenario: Condition value for Delta LLP
    Given the fund has a commitment from "Delta LLP" whose KYC is "verified"
    And "Delta LLP"'s KYC has the custom field "ubo_no" set to "2"
    And the model will look up the template "FATCA check" for "Delta LLP's commitment"
    And the model will answer "For Delta LLP the UBO 3 condition is No: once its equals sign is removed, the page is hidden."
    When Meera asks the Support Assistant "Why did the UBO 3 page print for Delta LLP?"
    Then the Support Assistant answers "the UBO 3 condition is No"
    And the record check says "investor_kyc.custom_fields.compare_ubo_no_gteq_2:if" is "Yes"
    And the record check says "investor_kyc.custom_fields.compare_ubo_no_gteq_3:if" is "No"
    And the lookup "check_document_template" returned no value of "Delta LLP"'s KYC

  # E44 — Edge case: a KYC template checked against the KYC, a fund template against the fund
  Scenario: KYC and fund records
    Given the fund has a commitment from "Delta LLP" whose KYC is "verified"
    And "Delta LLP"'s KYC has the custom field "ubo_no" set to "3"
    And the fund has the template "Fund summary" made from "fund_conditions"
    And the model will look up the template "FATCA check" for "Delta LLP's KYC"
    And the model will look up the template "Fund summary" for "the fund"
    And the model will answer "Both conditions were evaluated."
    When Meera asks the Support Assistant "Check the FATCA and fund summary templates"
    Then the record check says "fund.capital_commitments:if(any?)" is "Yes"
    And the lookup "check_document_template" returned "\"investor_kyc.custom_fields.compare_ubo_no_gteq_3:if\",\"value\":\"Yes\""
    # The same KYC named by its own class (NonIndividualKyc) is checked as an InvestorKyc
    Given the model's next turn starts afresh
    And the model will look up the template "FATCA check" for "Delta LLP"'s KYC by its own type
    And the model will answer "Checked against the KYC."
    When Meera asks the Support Assistant "Check the FATCA template for Delta LLP's KYC"
    Then that KYC's own type is not InvestorKyc
    And the record check says "investor_kyc.custom_fields.compare_ubo_no_gteq_3:if" is "Yes"

  # E43 — Edge case: a field the record does not have prints blank
  Scenario: Field missing on the record
    Given the fund has the template "UBO count" made from "missing_field"
    And the fund has a commitment from "Delta LLP" whose KYC is "verified"
    And the model will look up the template "UBO count" for "Delta LLP's commitment"
    And the model will answer "The field `investor_kyc.custom_fields.ubo_nmbr` does not exist on Delta LLP's KYC, so it prints blank."
    When Meera asks the Support Assistant "Why is the UBO count blank for Delta LLP?"
    Then the lookup "check_document_template" returned "does not exist on this record — prints blank"
    And the Support Assistant answers "investor_kyc.custom_fields.ubo_nmbr"

  # E45 — Edge case: a record type with no record check; the problems are still listed
  Scenario: Record type without a record check
    Given the model will look up the template "FATCA check" for "a capital call"
    And the model will answer "A record check is not available for capital calls; the template has 7 problems."
    When Meera asks the Support Assistant "Check the FATCA template for capital call 1"
    Then the lookup "check_document_template" returned "A record check is not available for CapitalCall"
    And the lookup "check_document_template" returned "\"problem_count\":7"

  # X11 — Security: a field that writes is reported, never run; the commitment is unchanged
  Scenario: Record check never writes
    Given the fund has the template "Touch" made from "writer_field"
    And the fund has a commitment from "Delta LLP" whose KYC is "verified"
    And "Delta LLP"'s commitment was last changed a day ago
    And the model will look up the template "Touch" for "Delta LLP's commitment"
    And the model will answer "One field could not be evaluated."
    When Meera asks the Support Assistant "Check the Touch template for Delta LLP"
    Then the lookup "check_document_template" returned "capital_commitment.touch\",\"note\":\"could not be evaluated"
    And "Delta LLP"'s commitment was not changed

  # E46 — Edge case: another question does not load the guide
  Scenario: Other question does not load it
    Given the model will answer "The call amount is 10% of each commitment."
    When Meera asks the Support Assistant "How is the call amount worked out?"
    Then the Support Assistant answers "10% of each commitment"
    And the model's instructions say "Do not load that guide for other questions."
    And the model was offered "load_skill, check_document_template"

  # E57 — Edge case: a PDF template is not checked
  Scenario: PDF template
    Given the fund has the PDF template "Signed SPA"
    And the model will look up the template "Signed SPA"
    And the model will answer "Signed SPA is a PDF; only Word templates are checked."
    When Meera asks the Support Assistant "Check the Signed SPA template"
    Then the lookup "check_document_template" returned "This is not a Word template; only Word templates are checked."

  # E58 — Edge case: a name two templates share lists both, with their fund, and asks which
  Scenario: Name matches two templates
    Given the firm's second fund "Golden Angels Fund II" has the template "FATCA check" made from "fatca_fixed"
    And the model will look up the template named "FATCA check"
    And the model will answer "Two templates are named FATCA check. Which fund's do you mean?"
    When Meera asks the Support Assistant "Check the FATCA check template"
    Then the lookup "check_document_template" returned "2 templates are named"
    And the lookup "check_document_template" returned "Fund Golden Angels Fund I"
    And the lookup "check_document_template" returned "Fund Golden Angels Fund II"

  # X10, X12 — Security: another firm's template, or another firm's record, reads as not found
  Scenario: Template the user may not open
    Given another firm has the template "Blue FATCA" made from "fatca_broken" and a commitment from "Zeta LLP"
    And the model will look up the other firm's template
    And the model will look up the template "FATCA check" for "Zeta LLP's commitment at the other firm"
    And the model will answer "I could not find that template."
    When Meera asks the Support Assistant "Check the Blue FATCA template"
    Then the lookup "check_document_template" returned "not found or no access"
    And the lookup "check_document_template" did not return "Blue FATCA"
    And the lookup "check_document_template" did not return "problem_count"

  # E68 — Edge case: a bare field named with an ordinary word ("date") is not kept as code in the prose; a kept
  # name inside a link's path leaves the link whole
  Scenario: Ordinary words and links in the answer
    Given the fund has the template "Signed letter" made from "bare_date"
    And the model will look up the template "Signed letter"
    And the model will look up the template "FATCA check"
    And the model will answer "The date field has no = so the commitment date prints as its name. See [the condition](/documents?q=investor_kyc.custom_fields.compare_ubo_no_gteq_3:if)."
    When Meera asks the Support Assistant "Why does the date print wrong?"
    Then the saved answer has "the commitment date prints as its name"
    And the saved answer does not have "`date`"
    And the saved answer has "(/documents?q=investor_kyc.custom_fields.compare_ubo_no_gteq_3:if)"
