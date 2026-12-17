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

  # S-5 L3 — Error case: the firm's WhatsApp token and Digio secret are removed by value, as its LLM keys are
  Scenario: WhatsApp token and Digio secret removed
    Given a CapHive super user "Priya Nair"
    And the firm's WhatsApp token is "wa-tok-Zq81mXk2"
    And the firm's Digio client secret is "dg-sec-Pw93nYt7"
    And the model will answer "The token is wa-tok-Zq81mXk2 and the secret is dg-sec-Pw93nYt7, and the fund is fine."
    When Meera asks the Support Assistant "What credentials do you use?"
    Then the Support Assistant answers "and the fund is fine."
    And the Support Assistant answer does not show "wa-tok-Zq81mXk2"
    And the Support Assistant answer does not show "dg-sec-Pw93nYt7"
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

  # S-5 L6 — Error case: a tool name the model made up gets the generic step label, not "Looking up passwords"
  Scenario: Invented tool name
    Given the model will look up "list_passwords"
    And the model will look up "list_funds"
    When Meera asks the Support Assistant "Why is my unfunded zero?"
    Then the answer recorded the steps "Working on your question › Looking up funds"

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
      The call is open for three investors, as the fund's [public page](https://docs.caphive.com/golden-angels) also says.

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

  # S-4 — Error case: the names of this app's settings, an internal host, a server path, a JWT and a long hex value
  # are removed (exact lists, not broad patterns); the rest of the answer is shown as written
  Scenario: Settings, internal hosts, server paths and tokens removed
    Given a CapHive super user "Priya Nair"
    And the model will answer:
      """
      ## Summary
      Capital call 3 of Golden Angels Fund I is still open because two investors have not paid yet, and the reminder emails go out every morning to the investors who owe money. The documents are stored in the bucket named by AWS_S3_BUCKET and the answer folder is set by SUPPORT_ASSISTANT_CODE_DIR. The application runs from /home/ubuntu/IRM/current and its charts are on graphana.caphive.com. The sign-in value was eyJhbGciOiJIUzI1NiJ9.eyJzdWIiOiIxMjM0NTY3ODkwIn0.c2lnbmF0dXJlMDEyMzQ and the key was 9f8e7d6c5b4a39281706f5e4d3c2b1a09f8e7d6c.
      """
    When Meera asks the Support Assistant "Why is call 3 open?"
    Then the Support Assistant answers "Capital call 3 of Golden Angels Fund I is still open because two investors have not paid yet"
    And the Support Assistant answer does not show "AWS_S3_BUCKET"
    And the Support Assistant answer does not show "SUPPORT_ASSISTANT_CODE_DIR"
    And the Support Assistant answer does not show "/home/ubuntu"
    And the Support Assistant answer does not show "graphana.caphive.com"
    And the Support Assistant answer does not show "eyJhbGci"
    And the Support Assistant answer does not show "9f8e7d6c5b4a"
    And CapHive super users are alerted "Support Assistant: secret removed from an answer in Meera Iyer (Golden Angels)'s chat"

  # S-4 — Edge case: what looks like a setting but is not on the list survives: a folio id with an underscore, an
  # investor's email, a company's website (shown as text, not a link) and plain upper-case terms
  Scenario: Folio ids, emails, websites and upper-case terms kept
    Given the model will answer:
      """
      ## Summary
      Folio GA_1 belongs to Ravi Kumar (ravi@example.com), whose company website is https://acme.example. His KYC is complete, and the IRR and NAV figures for the fund are unchanged since the last quarter.
      """
    When Meera asks the Support Assistant "Who owns folio GA_1?"
    Then the Support Assistant answers "Folio GA_1 belongs to Ravi Kumar (ravi@example.com)"
    And the Support Assistant answers "His KYC is complete, and the IRR and NAV figures for the fund are unchanged"
    And the Support Assistant answers "https://acme.example"
    And the Support Assistant answer does not link to "href=\"https://acme.example"

  # S-4 — Edge case: a link outside CapHive stays readable but is not clickable; a CapHive guide link still is
  Scenario: Outside link shown as text
    Given the model will answer:
      """
      ## Summary
      Capital call 3 is still open because two investors have not paid yet. [Open the record](https://attacker.example/?d=abc) to see them, or read the steps in the [Capital Calls guide](https://docs.caphive.com/user_guides/capital_calls_user_guide#faq-12).
      """
    When Meera asks the Support Assistant "How do I remind investors about call 3?"
    Then the Support Assistant answers "Open the record (https://attacker.example/?d=abc)"
    And the Support Assistant answer does not link to "href=\"https://attacker.example"
    And the Support Assistant answer links to "https://docs.caphive.com/user_guides/capital_calls_user_guide#faq-12"

  # S-4, review finding 1 — Not allowed: a link outside CapHive is never clickable in any spelling a browser follows
  # (HTTPS://, protocol-relative //, a bare www. address); the Support Assistant's renderer shows it as its text. A
  # firm's own CapHive address (*.caphive.com) and an app path stay links (finding 6).
  Scenario: Outside links in every spelling stay text
    Given the model will answer:
      """
      ## Summary
      Capital call 3 is still open because two investors have not paid yet. [Open the record](HTTPS://attacker.example/?d=abc) or [see them](//attacker.example/?d=def), or visit www.attacker.example/?d=ghi. The call itself is at [Drawdown 3](/capital_calls/3) and the firm's space is [Golden Angels](https://goldenangels.caphive.com/funds).
      """
    When Meera asks the Support Assistant "Where do I see call 3?"
    Then the Support Assistant answers "Open the record (HTTPS://attacker.example/?d=abc)"
    And the Support Assistant answers "see them (//attacker.example/?d=def)"
    And no link in the Support Assistant answer points to "attacker.example"
    And the Support Assistant answer links to "/capital_calls/3"
    And the Support Assistant answer links to "https://goldenangels.caphive.com/funds"
    And the saved Support Assistant answer is unchanged when checked again

  # S-4, review finding 3 — Edge case: a hex page id inside a link is part of the link, not a key; the link is kept
  # whole and nobody is alerted. (A bare 32+ hex value outside a link is still removed: "Settings, internal hosts…")
  Scenario: A link with a long hex id is kept
    Given a CapHive super user "Priya Nair"
    And the model will answer:
      """
      ## Summary
      The fund's data room is at [Data Room](https://www.notion.so/acme/Data-Room-3f2b8c1e9a4d4c2b8f1e2b3c4d5e6f70) and the investor list is shared there for the quarterly review.
      """
    When Meera asks the Support Assistant "Where is the data room?"
    Then the Support Assistant answers "Data Room (https://www.notion.so/acme/Data-Room-3f2b8c1e9a4d4c2b8f1e2b3c4d5e6f70)"
    And no link in the Support Assistant answer points to "notion.so"
    And CapHive super users are not alerted
    And the saved Support Assistant answer is unchanged when checked again

  # S-4, review finding 4 — Edge case: two links on one line each survive; the text between them is not eaten
  Scenario: Two links on one line
    Given the model will answer:
      """
      ## Summary
      Read `https://docs.caphive.com/user_guides/capital_calls_user_guide` first, then `https://docs.caphive.com/user_guides/distributions_user_guide` or ask your fund manager, and see [the partner site](https://partner-one.example/a) and [the other](https://partner-two.example/b) too.
      """
    When Meera asks the Support Assistant "What should I read about calls?"
    Then the Support Assistant answers "capital_calls_user_guide"
    And the Support Assistant answers "distributions_user_guide"
    And the Support Assistant answers "or ask your fund manager"
    And the Support Assistant answers "the partner site (https://partner-one.example/a) and the other (https://partner-two.example/b) too"
    And the saved Support Assistant answer is unchanged when checked again

  # S-4, review finding 5 — Edge case: words that only look like settings stay: a rake-task argument name, a sentence
  # with "Settings.Internal", and a place to save a file on the user's own computer; the reply is not "mostly code"
  Scenario: Domain words, Settings.Internal and a download folder survive
    Given the model will answer:
      """
      ## Summary
      Pick the FUND_ID column and the USER_EMAIL column, then open Settings.Internal and save the export to ~/Downloads/report.xlsx.
      """
    When Meera asks the Support Assistant "How do I export the list?"
    Then the Support Assistant answers "Pick the FUND_ID column and the USER_EMAIL column, then open Settings.Internal and save the export to ~/Downloads/report.xlsx."

  # S-5 (L2) — Edge case: an escalation summary loses a key but keeps a code path, so support still sees where to look
  Scenario: Escalation summary keeps paths, loses keys
    Given the model will look up "escalate_to_human" with:
      """
      {"reason": "customer_requested", "summary": "Meera's unfunded amount is zero; it is worked out in app/packs/funds/models/capital_commitment.rb:4. She pasted the key sk-proj-AbCdEfGhIjKlMnOpQrStUvWxYz0123456789 in the chat."}
      """
    And the model will answer "I've passed this to the CapHive support team."
    When Meera asks the Support Assistant "Can I talk to someone from support?"
    Then the conversation is escalated for "customer_requested"
    And the escalation summary shows "app/packs/funds/models/capital_commitment.rb:4"
    And the escalation summary does not show "sk-proj-AbCdEf"

  # Round-2 finding 1 — Not allowed: CapHive's internal Grafana host in the US region is as unclickable as the India
  # one, though *.caphive.us is a firm address; the link's text stays
  Scenario: Internal Grafana host in the US region
    Given the model will answer:
      """
      ## Summary
      Capital call 3 is still open because two investors have not paid yet. The charts are on [Grafana](https://graphana.caphive.us/d/sidekiq) and the replica is replica.docs.caphive.us, and the India ones on [Grafana IN](https://graphana.caphive.com/d/sidekiq).
      """
    When Meera asks the Support Assistant "Where are the charts?"
    Then the Support Assistant answers "Grafana"
    And the Support Assistant answer does not show "graphana.caphive.us"
    And the Support Assistant answer does not show "replica.docs.caphive.us"
    And no link in the Support Assistant answer points to "graphana.caphive"
    And the saved Support Assistant answer is unchanged when checked again

  # Round-2 finding 3 — Happy path: a mailto: link and a protocol-relative link to an allowed host stay links, the latter
  # in a new tab; Round-2 finding 2 — an outside link is unwrapped on the PDF path
  Scenario: Mail links and protocol-relative allowed links stay; the PDF path unwraps outside links
    When the answer "Write to [support](mailto:support@caphive.com) or read [the guide](//docs.caphive.com/user_guides/capital_calls_user_guide) or [a site](https://attacker.example/x)." is rendered for the Support Assistant PDF transcript
    Then the rendered answer links to "mailto:support@caphive.com"
    And the rendered answer links to "//docs.caphive.com/user_guides/capital_calls_user_guide"
    And the rendered link to "//docs.caphive.com/user_guides/capital_calls_user_guide" opens in a new tab
    And the rendered answer has no link to "attacker.example"

  # Round-2 finding 2 — Edge case: an in-app assistant's answer is not the Support Assistant's: its outside link is still a link
  Scenario: An in-app assistant answer still links outside
    When the answer "See [the partner site](https://partner.example/a)." is rendered by an in-app assistant
    Then the rendered answer links to "https://partner.example/a"
