@funds
Feature: Demo fund manager rake task (irm:seed_demo_entity)
  Builds one complete fund manager from scratch — people, investors, KYCs, two closed-ended funds with a ledger and quarterly
  statements, a debt fund with its loans, compliance rules, a portfolio with KPIs, side letters, custom notifications, every module and AI feature on — and lets the app work out units, fees, FMV, cash and ratios. The trouble real funds
  meet is planted on purpose. Dry run unless EXECUTE=1. Logic: lib/tasks/support/demo_entity.rb, docs/engineering/demo_entity.md

  # DE1 — Edge case: the dry run only prints the plan
  Scenario: DE1 Dry run writes nothing
    When the demo entity task runs as a dry run
    Then the demo entity output mentions "DRY RUN — nothing created"
    And no demo entity was created

  # DE2 — Error case: without any Gemini key the firm would have Jarvis on and unusable, so nothing is built
  Scenario: DE2 No Gemini key
    When the demo entity task runs without a Gemini key
    Then the demo entity task fails with "No Gemini key"
    And no demo entity was created

  # DE3 — Happy path: the whole build; every figure the app worked out ties to the raw records, and each planted problem is
  # really there. One scenario on purpose: the build takes a couple of minutes.
  Scenario: DE3 Full build ties out and carries the planted problems
    When the demo entity task builds the firm
    Then every demo entity check passes
    And the demo folio "BR1-005" is "Overdue" on "Call 4"
    And the demo folio "BR1-007" is "Overdue" on "Call 4"
    And the demo folio "BR1-009" is "Overpaid" on "Call 3"
    And the demo folio "BR1-003" was not asked to pay "Call 4"
    And the demo folios "BR1-009" and "BR1-011" hold the same units
    And the demo fund's TVPI is above 1 and the successor fund's is below 1
    And the written-off demo company is worth nothing and still has a cost
    And the demo KPIs show red, amber and green against budget
    # The debt fund: good loans next to every kind of trouble a lender meets
    And the demo credit fund's loan book, as Meera sees it, is:
      | Nila Foods Pvt Ltd        | Active               |
      | Kaveri Logistics Pvt Ltd  | Active               |
      | Orion Textiles Ltd        | In default           |
      | Tapti Packaging Pvt Ltd   | Watch                |
      | Mandovi Hotels Pvt Ltd    | Restructured         |
      | Sarayu Chemicals Ltd      | Waiting for approval |
      | Palar Ceramics Pvt Ltd    | Draft                |
    And the demo credit fund has overdue money, a loss that was written off and a loan in "USD"
    # The ledger and the quarter close work the same figures out by two routes; the statements compare them
    And the demo fund has several quarters of statements, all locked but the newest
    And the demo fund's newest statements show the bank difference and one unmapped entry
    And the demo fund's compliance breaches are "lpa_ic_amount, lpa_ic_note, lpa_single_company"
    And the demo fund has 3 computed what-if scenarios, 1 of them published
    And the demo deal "Project Monsoon" has 5 investors and shows "Ganga Endowment Fund" as silent and "Vridhi Insurance Co Ltd" as declined
    And the panel of the demo deal investor "Bharat Pension Trust" shows its details, notes, tasks, documents and users
    # Custom notifications: a call's own wording, then the fund's; Call 5's own one is switched off
    And the demo "Call 6" notice uses the wording of the "CapitalCall"
    And the demo "Call 5" notice uses the wording of the "Fund"
    And the demo "Call 4" notice uses the wording of the "Fund"
    # Nobody can be messaged: emails stay in the sandbox, WhatsApp is off for everyone
    And the demo firm is in sandbox mode with WhatsApp off for every investor access and user
    # E — building it again under the same name is refused
    When the demo entity task builds the firm again
    Then the demo entity task fails with "already exists"

  # DE5 — Error case: a currency the story has no amounts for is refused before anything is built
  Scenario: DE5 Unknown currency
    When the demo entity task runs in "EUR"
    Then the demo entity task fails with "CURR must be one of INR, USD, SGD, AED, THB"
    And no demo entity was created

  # DE6 — Happy path: a dollar firm. Amounts shrink with the currency, and India's rules (GST, SEBI, April year) are left out
  Scenario: DE6 Full build in US dollars
    When the demo entity task builds the firm in "USD"
    Then every demo entity check passes
    And the demo firm, its closed-ended funds and its ledger are in "USD" on a calendar year
    And the demo credit fund is in "USD", with a loan in "SGD" and a floating loan on "SOFR"
    And the demo folio "BR1-001" commits 8400000 and "BR1-008" commits in "SGD"
    And the demo firm has no GST and no SEBI rules
    And the written-off demo company is worth nothing and still has a cost

  # DE7 — Happy path: only the debt fund, in a firm that already works. Its own fund, rates and people stay as they were
  Scenario: DE7 Debt fund added to a firm already there
    Given a firm of its own with a fund, a repo rate and two people
    When only the debt fund is added to that firm
    Then every demo entity check passes
    And the added fund's floating loan follows "SOFR" and the firm's repo rate is unchanged
    And the firm's administrator sees "Nila Foods Pvt Ltd" in the added fund's loan book
    # E — a second time under the same name is refused, and nothing is half built
    When only the debt fund is added to that firm
    Then the demo entity task fails with "already has a fund called"

  # DE8 — Error case: a firm that lacks what the fund needs is told everything at once, and nothing is created
  Scenario: DE8 Debt fund refused in a firm that isn't ready
    Given a firm of its own without an approver
    When only the debt fund is added to that firm
    Then the demo entity task fails with "no active approver"
    And that firm has no funds and loans are still off

  # DE9 — Happy path: only the US SPVs, in a demo firm already there, on the India site. A second run adds nothing
  Scenario: DE9 SPVs added to a demo firm already there
    Given a sandboxed demo firm with two people and SPVs off
    When only the SPVs are added to that firm
    Then every demo entity check passes
    And the SPV "Northstar Robotics SPV" has 6 members, called 2000000 and collected 1600000 dollars
    And the SPV "Lakefront Storage SPV" has 3 members, called 750000 and collected 750000 dollars
    And the demo entity output mentions "Left out: eligibility answers and tax forms"
    When only the SPVs are added to that firm
    Then nothing was added to that firm a second time
    # The opportunity left for the user is converted on the screen
    When the firm's administrator converts the opportunity "Halyard Bio" into an SPV
    Then the SPV "Halyard Bio SPV" has 4 members, called 0 and collected 0 dollars
    # E — a run after that leaves the user's own SPV alone
    When only the SPVs are added to that firm
    Then every demo entity check passes

  # DE10 — Happy path: on the US site the members also have eligibility answers and tax forms, with made-up tax numbers
  @us_site
  Scenario: DE10 SPVs on the US site
    Given a sandboxed demo firm with two people and SPVs off
    When only the SPVs are added to that firm
    Then every demo entity check passes
    And no demo tax number could be a real one
    And the firm's administrator sees the members' eligibility and the filings of "Northstar Robotics SPV"

  # DE11 — Error case: a firm that is not a sandboxed test firm is refused
  Scenario: DE11 SPVs refused in a firm that isn't a demo firm
    Given a firm of its own without an approver
    When only the SPVs are added to that firm
    Then the demo entity task fails with "not a sandboxed test firm"
    And that firm has no funds and SPV templates

  # DE4 — Regression: agent setup stopped for every new firm on the Presentation Analyst's "llm_model" field
  Scenario: DE4 Support agents can be set up for a new firm
    Given a new firm without support agents
    When the support agents are set up for it
    Then it has a "PresentationAnalystAgent" and a "CustomerSupportAgent"
