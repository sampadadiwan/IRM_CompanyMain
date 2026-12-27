# add-support-assistant — "why" answers built on the new lookups (phases 5–6), through the real window:
# the assistant reads the firm's records with the same MCP tools an external client gets.
# Worked examples: openspec/changes/add-support-assistant/business-rules.md (H25, H31)
@support_assistant @ai
Feature: Support Assistant why answers

  Background:
    Given "Meera Iyer" is a GP user at "Golden Angels" with the fund "Golden Angels Fund I" and the Support Assistant on

  # H25 — Happy path: why an investor got no notice — the notice was sent but the email bounced
  Scenario: Why no notice
    Given Golden Angels has the investor "Ravi Menon" in "Pune" with a verified KYC expiring on "2027-03-31"
    And Ravi Menon was sent the notice "Capital call 3 notice" which bounced
    And the model will look up "list_investors" with:
      """
      {"query": {"investor_name_cont": "Ravi"}}
      """
    And the model will look up the notifications for the investor "Ravi Menon"
    And the model will answer:
      """
      ## Summary
      Ravi Menon was sent the Capital call 3 notice, but the email bounced.

      ## What to do
      1. Open Stakeholders › Ravi Menon and correct his email, then resend the notice.
      """
    When Meera asks the Support Assistant "Why didn't Ravi get the call notice?"
    Then the Support Assistant answers "the email bounced"
    And the lookup "list_notifications" returned "Capital call 3 notice"
    And the answer recorded the steps "Looking up investors › Looking up notifications"

  # H31 — Happy path: why this fee — the formula's own rule, explained in words
  Scenario: Why this fee
    Given Golden Angels has the formula "Management Fee" described "2% a year on commitment"
    And the model will look up "list_fund_formulas" with:
      """
      {"query": {"name_cont": "Management"}}
      """
    And the model will look up the explanation of the formula "Management Fee"
    And the model will answer:
      """
      ## Summary
      The management fee is 2% a year of each investor's commitment.
      """
    When Meera asks the Support Assistant "Why is my management fee this amount?"
    Then the Support Assistant answers "2% a year of each investor's commitment"
    And the lookup "explain_fund_formula" returned "2% a year on commitment"
    # The app shows the formula itself, word for word from the record; the answer check still removes code the model writes
    And the Support Assistant answers "Formula: Management Fee"

  # H39 — Happy path: a Call Notice is one investor's, on their remittance in the call; the model is told
  # so, and is offered the remittance and notification lookups
  Scenario: Call notice for one investor
    Given the model will answer "Ravi's notice for Capital call 3 was not sent: the call is not approved yet."
    When Meera asks the Support Assistant "Why didn't Ravi get the call 3 notice?"
    Then the Support Assistant answers "Ravi's notice for Capital call 3 was not sent"
    And the model's instructions say "Call Notice**: the document generated for ONE investor's capital remittance in a capital call"
    And the model was offered "list_capital_remittances, list_notifications"

  # H40 — Happy path: a list of tasks links each task to its page; the model is told to link records by the
  # view_link its lookup returned, and the link opens the task
  Scenario: Task list links each task
    Given Golden Angels has the general task "Please send IC details"
    And the model will look up "list_tasks" with:
      """
      {}
      """
    And the model will answer with a table linking the task "Please send IC details"
    When Meera asks the Support Assistant "What are my pending tasks?"
    Then the Support Assistant answers "Please send IC details"
    And the lookup "list_tasks" returned "Please send IC details"
    And the model's instructions say "## Linking records"
    And the model's instructions say "Use only the view_link a lookup returned, exactly as returned. Never build or guess a link."
    And the Support Assistant answer links "Please send IC details" to its task
    When Meera follows the answer's link "Please send IC details"
    Then Meera is on the task "Please send IC details"

