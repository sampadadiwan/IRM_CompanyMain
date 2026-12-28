@funds
Feature: Key concepts: a short introduction to loans and to compliance
  Someone new sees how the ideas of an area fit together before reading the rules. Three slides in a popup, opened by
  a click only, with the detail of each idea behind its ⓘ.

  # The Loans tab loads after the fund page, so this also covers a popup that arrives late
  @javascript
  Scenario: Key concepts of loans, from the fund page
    Given today is "2027-03-31"
    And Alpha Capital lends from Alpha Credit Fund I
    And I am working on loans as Meera
    And the Alpha Credit Fund loans
    When I open the loans Overview
    Then no key concepts popup is open
    When I open the key concepts of "loans"
    Then I can read these key concepts of "loans" to the end:
      | How the pieces fit          | Draw, Receipt, Terms, Payments due, Covenants, Status |
      | A loan from start to finish | Agree the terms, Record the draw, Loan closes         |
      | When a borrower stops paying | Watch, Default, Restructure, Write off              |
    When I open the key concepts of "loans"
    Then the key concepts of "loans" start at "How the pieces fit"

  @javascript
  Scenario: Key concepts of compliance, from Compliance home
    Given the Horizon compliance setup
    And I am signed in to compliance as "Meera"
    When I open Compliance home
    Then no key concepts popup is open
    When I open the key concepts of "compliance"
    Then I can read these key concepts of "compliance" to the end:
      | How the pieces fit             | Pack, Checks, Duties, Register, Digest           |
      | How a rule becomes a result    | Pass, Breach, Needs review, Could not check      |
      | What happens to a breach       | Open, In progress, Fix it, Explain it, Approvals |
    When I open the key concepts of "compliance"
    Then the key concepts of "compliance" start at "How the pieces fit"

  # A fund with no pack: where many people meet compliance first. The tab loads after the fund page
  @javascript
  Scenario: Key concepts of compliance, from a fund's Compliance tab
    Given the Horizon compliance setup
    And I am signed in to compliance as "Meera"
    When I open the Compliance tab of the fund page of "Horizon Growth Fund I"
    Then no key concepts popup is open
    When I open the key concepts of "compliance"
    Then I can read these key concepts of "compliance" to the end:
      | How the pieces fit          | Pack, Checks, Duties |
      | How a rule becomes a result | Pass, Breach         |
      | What happens to a breach    | Fix it, Explain it   |
