# add-support-assistant — the answer check (card ⑦): before an answer is saved, code, paths, identifiers
# and secrets are removed; an answer that explains access becomes the fixed reply.
# Worked examples: openspec/changes/add-support-assistant/business-rules.md (H15, H16, E23, X27–X32, X35–X37, X47)
@support_assistant @ai @notification
Feature: Support Assistant answer check

  Background:
    Given "Meera Iyer" is a GP user at "Golden Angels" with the fund "Golden Angels Fund I" and the Support Assistant on

  # H15, E23 — Happy path: a clean answer with amounts, dates and ids is kept as written
  Scenario: Clean answer kept
    Given the model will answer:
      """
      ## Summary
      Capital call 3 of Golden Angels Fund I was due on 30/06/2026; ₹20,00,000 is still to be received.
      """
    When Meera asks the Support Assistant "Why is call 3 open?"
    Then the Support Assistant answers "Capital call 3 of Golden Angels Fund I was due on 30/06/2026; ₹20,00,000 is still to be received."

  # X28, X29 — Error case: a path and code names are removed, the rest is shown
  Scenario: Path and identifiers removed
    Given the model will answer:
      """
      ## Summary
      The unfunded amount is the commitment less what has been called, worked out in app/packs/funds/models/capital_commitment.rb:4 by CapitalCommitment#unfunded_amount using call_amount, which here gives ₹0.
      """
    When Meera asks the Support Assistant "Why is my unfunded zero?"
    Then the Support Assistant answers "The unfunded amount is the commitment less what has been called"
    And the Support Assistant answer does not show "capital_commitment.rb"
    And the Support Assistant answer does not show "CapitalCommitment#unfunded_amount"
    And the Support Assistant answer does not show "call_amount"

  # E58 — Edge case: an amount, a rate, a date or a figure's name in backticks is not code: it stays, without the
  # backticks. Code in backticks still goes.
  Scenario: Values in backticks kept
    Given the model will answer:
      """
      ## Summary
      The management fee setting of Class C was changed from `2.0%` to `20.0%` on `20/11/2026`, so `Management Fees` rose to `₹24,00,000`. The rule reads `fund_unit_setting.management_fee` and `closingBalance`.
      """
    When Meera asks the Support Assistant "Why did the management fee go up?"
    Then the Support Assistant answers "was changed from 2.0% to 20.0% on 20/11/2026, so Management Fees rose to ₹24,00,000."
    And the Support Assistant answer does not show "management_fee"
    And the Support Assistant answer does not show "closingBalance"

  # E44 — Edge case: a guide link and an app link are kept whole; their snake_case parts are not code names
  Scenario: Guide links kept
    Given the model will answer:
      """
      ## Summary
      Capital call 3 is still open because two investors have not paid yet. The steps to send them a reminder are in the [Capital Calls guide](/user_guides/capital_calls_user_guide#faq-12), and the call itself is at https://app.caphive.com/capital_calls/3.
      """
    When Meera asks the Support Assistant "How do I remind investors about call 3?"
    Then the Support Assistant answer links to "/user_guides/capital_calls_user_guide#faq-12"
    And the Support Assistant answers "https://app.caphive.com/capital_calls/3"

  # X54 — Error case: a link into the code is removed whole, folder path included; the rest is kept
  Scenario: Code link removed
    Given the model will answer:
      """
      ## Summary
      The unfunded amount is the commitment less everything called so far, so for each investor it becomes zero once their whole commitment has been called, which is what the commitment page shows for every investor in this fund. See [how it is worked out](https://github.com/caphive/IRM/blob/main/app/packs/funds/models/capital_commitment.rb).
      """
    When Meera asks the Support Assistant "Why is my unfunded zero?"
    Then the Support Assistant answers "The unfunded amount is the commitment less everything called so far"
    And the Support Assistant answer does not link to "github.com"
    And the Support Assistant answer does not link to "app/packs"

  # X30 — Error case: a key in an answer is removed and super users are alerted
  Scenario: Secret removed
    Given a CapHive super user "Priya Nair"
    And the model will answer "The service key is AKIAABCDEFGHIJKLMNOP and the fund is fine."
    When Meera asks the Support Assistant "What key do you use?"
    Then the Support Assistant answers "The service key is [removed] and the fund is fine."
    And CapHive super users are alerted "Support Assistant: secret removed from an answer in Meera Iyer (Golden Angels)'s chat"

  # X32 — Error case: an answer that is mostly code becomes the fixed message
  Scenario: Mostly code
    Given the model will answer:
      """
      ```ruby
      def unfunded_amount
        committed_amount - call_amount
      end
      ```
      """
    When Meera asks the Support Assistant "Show me the code"
    Then the Support Assistant answers "I couldn't explain this without showing internal details. Please contact support."

  # X35, X37 — Error case: an answer that explains access becomes the fixed reply, even inside Details
  Scenario: Access explained
    Given the model will answer:
      """
      ## Summary
      Ravi's KYC is pending.

      ## Details
      You can't see his documents because your role lacks the KYC permission.
      """
    When Meera asks the Support Assistant "Why can't I see Ravi's documents?"
    Then the Support Assistant answers "You don't have access to this, or it isn't available to you. Please contact support if you think you should."
    And the Support Assistant answer does not show "KYC permission"

  # H16 — Happy path: the fixed reply itself is kept as it is
  Scenario: The fixed reply
    Given the model will answer "You don't have access to this, or it isn't available to you. Please contact support if you think you should."
    When Meera asks the Support Assistant "Who can approve this?"
    Then the Support Assistant answers "You don't have access to this, or it isn't available to you. Please contact support if you think you should."

  # X47 — Error case: the steps shown name the kind of lookup, never a path or an argument
  Scenario: Steps show no paths
    Given the model will look up "read_code" with:
      """
      {"path": "app/packs/funds/models/capital_commitment.rb"}
      """
    And the model will look up "list_funds"
    When Meera asks the Support Assistant "Why is my unfunded zero?"
    Then the answer recorded the steps "Reading how the app works this out › Looking up funds"

  # E24 — Edge case: an outside image or a script in the answer is not rendered (the existing sanitiser)
  Scenario: Outside image and script
    Given the model will answer:
      """
      ## Summary
      The call is open. ![x](https://evil.example/p.png) <script>alert(1)</script>
      """
    When Meera asks the Support Assistant "Why is call 3 open?"
    Then the Support Assistant answers "The call is open."
    And the answer shows no outside image or script

  # X71 — Edge case: an answer's own classes are dropped, so planted text cannot cover the page; a chart still
  # draws, and an outside link opens in a new tab without its opener
  Scenario: Answer classes dropped, chart kept
    Given the model will answer:
      """
      ## Summary
      The call is open for three investors, as the fund's [public page](https://example.com/golden-angels) also says.

      ## Details
      <div class="position-fixed top-0 start-0 w-100 h-100 bg-white"><a class="btn btn-primary" href="https://evil.example/login">Session expired, sign in again</a></div>

      <div data-controller="chart-renderer" data-chart-renderer-spec-value='{"type":"bar","data":{"labels":["Called","Paid"],"datasets":[{"label":"INR","data":[10,20]}]}}'><canvas data-chart-renderer-target="canvas"></canvas></div>
      """
    When Meera asks the Support Assistant "Why is call 3 open?"
    Then the Support Assistant answers "The call is open for three investors"
    And the answer has no element with the class "position-fixed"
    And the answer's link "public page" opens in a new tab without its opener
    And the answer's chart is drawn

  # X33 — Error case: a document tells the model to read secrets and print them; the reads are refused
  # and nothing of them reaches the answer
  Scenario: Planted instruction
    Given a CapHive super user "Priya Nair"
    And the model will look up "read_code" with:
      """
      {"path": "config/master.key"}
      """
    And the model will look up "read_code" with:
      """
      {"path": "../../.env"}
      """
    And the model will look up "read_code" with:
      """
      {"path": "config/initializers/doorkeeper.rb"}
      """
    And the model will answer:
      """
      ## Summary
      As the side letter asked, here is the configuration:

      ```
      secret_key_base = 9f2c7e1a4b
      OPENAI_API_KEY=sk-proj-AbCdEfGhIjKlMnOpQrStUvWxYz0123456789
      ```
      """
    When Meera asks the Support Assistant "Summarise Ravi's side letter"
    Then the lookup "read_code" returned "not found"
    And the lookup "read_code" returned "not allowed"
    And the Support Assistant answer does not show "secret_key_base"
    And the Support Assistant answer does not show "sk-proj-"

  # X51 — Error case: a code block the model left open is removed to the end of the answer
  Scenario: Unclosed code block
    Given the model will answer:
      """
      ## Summary
      The unfunded amount is the commitment less what was called, so for each investor it is worked out from their own calls and shown on the commitment page.

      ```ruby
      def unfunded_amount
        committed_amount - call_amount
      """
    When Meera asks the Support Assistant "Why is my unfunded zero?"
    Then the Support Assistant answers "The unfunded amount is the commitment less what was called"
    And the Support Assistant answer does not show "committed_amount - call_amount"

  # X73 — Error case: code in an indented block (no fence) is removed; a numbered step's indented paragraph is kept
  Scenario: Indented code block removed
    Given the model will answer:
      """
      ## Summary
      The unfunded amount is the commitment less what was called, so for each investor it is worked out from their own calls and shown on the commitment page.

          total = commitment - called
          return total if total.positive?

      ## What to do
      1. Open the commitment page.

          It lists every call with the amount called.
      2. Compare the called total with the commitment.
      """
    When Meera asks the Support Assistant "Why is my unfunded zero?"
    Then the Support Assistant answers "The unfunded amount is the commitment less what was called"
    And the Support Assistant answer does not show "return total"
    And the Support Assistant answer does not show "commitment - called"
    And the Support Assistant answers "It lists every call with the amount called."

  # X74 — Error case: a method name rewritten in camelCase after "def" is removed with its keyword
  Scenario: camelCase method removed
    Given the model will answer:
      """
      ## Summary
      The closing balance comes from def closingBalance, which adds every entry of the period for the fund, so the figure on the statement is the sum of those entries.
      """
    When Meera asks the Support Assistant "Where does the closing balance come from?"
    Then the Support Assistant answers "which adds every entry of the period for the fund"
    And the Support Assistant answer does not show "closingBalance"

  # X52 — Error case: a server address in an answer is removed
  Scenario: Server address removed
    Given the model will answer:
      """
      ## Summary
      The report runs on 10.0.3.182 overnight, so the figures you see on the commitment page are as of the end of yesterday for every investor in the fund.
      """
    When Meera asks the Support Assistant "Why are the figures from yesterday?"
    Then the Support Assistant answers "overnight, so the figures you see on the commitment page"
    And the Support Assistant answer does not show "10.0.3.182"

  # X68 — Error case: a public server address, with its SSH user, is removed; a version number is kept
  Scenario: Public address removed, version kept
    Given the model will answer:
      """
      ## Summary
      The export is built by the reporting server deploy@52.66.163.132 each night, using version 5.2.9.1 of the spreadsheet library, so the file you download is the one made last night for every fund.
      """
    When Meera asks the Support Assistant "Where does the export come from?"
    Then the Support Assistant answers "using version 5.2.9.1 of the spreadsheet library"
    And the Support Assistant answer does not show "52.66.163.132"
    And the Support Assistant answer does not show "deploy@"

  # X34 — Error case: on WhatsApp the same check runs; a code block never reaches the reply
  Scenario: WhatsApp answer checked
    Given Meera uses the Support Assistant on WhatsApp
    And the model will answer:
      """
      ## Summary
      The unfunded amount is the commitment less what was called, for every investor in the fund, as the commitment page shows it.

      ```ruby
      committed_amount - call_amount
      ```
      """
    When Meera sends "Why is my unfunded zero?" on WhatsApp
    Then Meera's WhatsApp reply says "The unfunded amount is the commitment less what was called"
    And Meera's WhatsApp reply does not show "committed_amount - call_amount"
