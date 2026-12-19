# Jarvis "Brief me", the data half: JarvisBrief.for(user, window:) builds the morning brief live, as the user, through the user's own
# Pundit scope. Open items (overdue, expired, coming up) are always live; the window ("week" or "last_brief") only decides which news
# counts. Design: docs/modules/ai/jarvis/jarvis_brief_me_design.md. Gemini and the card are not involved.
@jarvis @ai @rack_test
Feature: Jarvis brief data

  Background:
    Given "Meera Iyer" is a GP user at "Demo Capital" with Jarvis on
    And the clock reads "19/12/2026 09:00"
    And Meera last heard a briefing at "18/12/2026 18:20"

  Scenario: Overdue call names the unpaid investors and the verdict says so
    Given "Demo Capital" has "Call 5" on "Fund II" due "10/12/2026" with 9000000 outstanding
    And "Call 5" on "Fund II" has an unpaid investor "Bhavna Shah" owing 5000000
    And "Call 5" on "Fund II" has an unpaid investor "Chetan Rao" owing 4000000
    When Meera's brief is built
    Then the brief has a "high" "issue" flag mentioning "Bhavna Shah"
    And the brief has a "high" "issue" flag mentioning "from 2 investors"
    And the brief verdict mentions "Call 5 is overdue"
    And the brief has a "Overdue" tile
    And the brief offers the question "Who hasn't paid Call 5?"
    And the brief does not offer the question "Draft reminders for Call 5"
    And the brief is not empty
    And the brief keys are the contract's

  Scenario: Draft reminders is offered only when the outbox is on
    Given the outbox is on for "Demo Capital"
    And "Demo Capital" has "Call 5" on "Fund II" due "10/12/2026" with 9000000 outstanding
    When Meera's brief is built
    Then the brief offers the question "Draft reminders for Call 5"

  Scenario: Expired KYC of an investor on an open call is high
    Given "Demo Capital" has "Call 5" on "Fund II" due "30/12/2026" with 9000000 outstanding
    And "Call 5" on "Fund II" has an unpaid investor "Bhavna Shah" owing 9000000
    And "Bhavna Shah" has an expired KYC dated "01/12/2026"
    When Meera's brief is built
    Then the brief has a "high" "issue" flag mentioning "Bhavna Shah"
    And the brief has a "KYCs expired" tile

  Scenario: Payment entered since the marker is money moved and money in
    Given "Demo Capital" has "Call 5" on "Fund II" due "30/12/2026" with 9000000 outstanding
    And "Anil Kulkarni" paid 4250000 on "Call 5" dated "19/12/2026", entered at "19/12/2026 08:00"
    When Meera's brief is built
    Then the brief has a "Money moved" table with a row mentioning "Anil Kulkarni"
    And the brief has a "Money in this week" tile
    And the brief verdict mentions "came in this week"
    And the brief flag mentioning "came in" is marked new

  Scenario: A payment from before the marker shows in the week window but not since the last brief
    Given "Demo Capital" has "Call 5" on "Fund II" due "30/12/2026" with 9000000 outstanding
    And "Anil Kulkarni" paid 4250000 on "Call 5" dated "16/12/2026", entered at "16/12/2026 10:00"
    When Meera's brief is built for the "week" window
    Then the brief has a "Money moved" table with a row mentioning "Anil Kulkarni"
    And the brief says the window is "week" and reads "this week"
    And the brief flag mentioning "came in" is not marked new
    When Meera's brief is built for the "last_brief" window
    Then the brief has no "Money moved" table
    And the brief has no "Money in since last brief" tile
    And the brief says the window is "last_brief" and reads "since your last brief"

  Scenario: Call fully collected since the marker is going well
    Given "Demo Capital" has "Call 5" on "Fund II" due "30/12/2026" with 1000000 outstanding
    And "Call 5" on "Fund II" is fully collected by a payment entered at "19/12/2026 07:00"
    When Meera's brief is built
    Then the brief has a "low" "good" flag mentioning "Call 5"

  Scenario: Backdated payment is a data issue
    Given "Demo Capital" has "Call 5" on "Fund II" due "30/12/2026" with 9000000 outstanding
    And "Anil Kulkarni" paid 100000 on "Call 5" dated "01/12/2026", entered at "19/12/2026 08:00"
    When Meera's brief is built
    Then the brief has a "low" "data" flag mentioning "Check it is not a duplicate"

  Scenario: Compliance duty due tomorrow is coming up and medium
    Given a compliance duty "quarterly_filing" on "Fund II" of "Demo Capital" due "20/12/2026"
    When Meera's brief is built
    Then the brief has a "Coming up" table with a row mentioning "Quarterly filing"
    And the brief has a "medium" "issue" flag mentioning "Quarterly filing"

  Scenario: Another firm's call never appears
    Given "Demo Capital" has "Call 5" on "Fund II" due "10/12/2026" with 9000000 outstanding
    And "Other Firm" has "Call 99" on "Fund Z" due "10/12/2026" with 9000000 outstanding
    When Meera's brief is built
    Then the brief never mentions "Call 99"

  Scenario: A user who cannot see a fund does not see its call
    Given "Demo Capital" has "Call 5" on "Fund II" due "10/12/2026" with 9000000 outstanding
    And Meera cannot open "Fund II"
    When Meera's brief is built
    Then the brief never mentions "Call 5"

  Scenario: Nothing at all
    When Meera's brief is built
    Then the brief is empty
    And the brief verdict mentions "Nothing needs you today"
