@funds
Feature: Fund ledger — availability, settings, system accounts and switching on
  The optional derived ledger is offered per entity (CapHive support) and switched on per fund once its system accounts,
  settles-against rules and an approved opening balance are in place and no mapping rule conflicts with it.
  Worked examples: openspec/changes/fund-ledger-derived/business-rules.md#1-availability-mode-and-switch-on--phase-1
  Amounts are in ₹ lakh.

  Background:
    Given Alpha AIF I is set up for the ledger

  # H1 — Happy path: support enables the permission; ⚙ Setup shows the ledger "Off", and the tabs stay those of a fund
  # without the ledger (fund-ledger-simplify: Close the period and Journal vouchers appear once it is on)
  @javascript
  Scenario: H1 Setup offers the ledger when the entity has the permission
    Given I am logged in as Meera for the ledger
    When I open the Financial Statements Accounts tab
    Then the Financial Statements tabs are "Statements · Accounts"
    When I open the ledger Setup
    Then I see the ledger status says "Off"

  # H2 — Happy path: setting a system account from ⚙ Setup comes back to Setup with the System accounts card refreshed
  @javascript
  Scenario: H2 Meera sets the Bank system account on Setup
    Given I am logged in as Meera for the ledger
    When I open the ledger Setup
    And I set the "Bank" system account to "HDFC Current A/c 0123" on Setup
    Then the system account "Bank" shows "HDFC Current A/c 0123"

  # H3 — Happy path: an expense account settles against the bank
  Scenario: H3 Professional fees settles against the bank account
    When Meera sets "Bank and custody charges" to settle against "HDFC Current A/c 0123"
    Then the rule is saved

  # H4 — Happy path: fees called with capital can be collected for the manager
  Scenario: H4 Fee treatment is saved
    When Meera sets the drawdown fee treatment to "manager"
    Then the drawdown fee treatment is "Collected for the manager"

  # H5 — Happy path: with every precondition met the ledger switches on from ⚙ Setup, the fund lands on Close the period
  # with the ledger's four tabs, and Fund accounting is told
  @javascript
  Scenario: H5 Switching the ledger on from Setup
    Given the ledger system accounts are set
    And the opening balance is approved
    And I am logged in as Meera for the ledger
    When I open the ledger Setup
    And I click Switch on and confirm
    Then the header says the ledger is on from "01/04/2026"
    And the Financial Statements tabs are "Close the period · Statements · Journal vouchers · Accounts"
    And Ravi has 1 fund ledger notification
    And Ravi's fund ledger notification says "was switched on by Meera"

  # H6 — Happy path: a Cash In Hand rule into Bank becomes the bank statement balance and stops conflicting
  @javascript
  Scenario: H6 Use as bank statement balance resolves the cash conflict
    Given the ledger system accounts are set
    And the opening balance is approved
    And the mapping rule "Cash In Hand" "Cash In Hand" sends entries to "HDFC Current A/c 0123"
    And I am logged in as Meera for the ledger
    When I open the ledger Setup
    And I click Use as bank statement balance for "Cash In Hand · Cash In Hand"
    Then the bank statement balance is "Cash In Hand" "Cash In Hand"
    And the rule "Cash In Hand · Cash In Hand" is excluded
    And the conflict list does not name "Cash In Hand · Cash In Hand"

  # H38 — Happy path: with the ledger on, the top of the Accounts tab says mapping rules cover uploads only, and its
  # button opens How CapHive records events (the posting rules)
  @javascript
  Scenario: H38 The Accounts tab points to how CapHive records events while the ledger is on
    Given the ledger is on
    And I am logged in as Meera for the ledger
    When I open the Financial Statements Accounts tab
    Then the top of the Accounts tab says "Mapping rules are for uploaded entries only"
    When I click How CapHive records events on the Accounts tab
    Then I see How CapHive records events

  # E92 — Edge case: with the ledger off, uploads are the only source, so the Accounts tab has no posting rules note
  @javascript
  Scenario: E92 No posting rules note while the ledger is off
    Given I am logged in as Meera for the ledger
    When I open the Financial Statements Accounts tab
    Then the Accounts tab has no posting rules note

  # E95 — Edge case: while the ledger is off, Close the period (the old Ledger tab's address, still in emails and
  #       bookmarks) opens ⚙ Setup, which offers the layouts and statement settings as well as the ledger
  @rack_test
  Scenario: E95 With the ledger off, the old Ledger tab address opens Setup
    Given I am logged in as Meera for the ledger
    When I open the Close the period tab
    Then I am on the ledger Setup
    And Setup lists the layouts and the statement settings
    And I see the ledger status says "Off"

  # E1 — Edge case: an entity without the permission sees no ledger on Setup, and the ledger page itself is refused
  @javascript
  Scenario: E1 No ledger without the permission
    Given the entity does not offer the fund ledger
    And I am logged in as Meera for the ledger
    When I open the ledger Setup
    Then Setup does not offer the ledger
    When I open the Close the period tab
    Then the ledger request is refused

  # E3 — Edge case: go-live in the middle of an April financial year is refused, naming the next year start
  Scenario: E3 Go-live must be a financial-year start
    When Meera sets go-live of "Alpha AIF I" to "2026-10-01"
    Then go-live is refused with "Ledger start date must be the first day of a financial year (e.g. 01/04/2027)"

  # E4 — Edge case: a January-year fund can go live on 1 January
  Scenario: E4 A January financial year goes live on 1 January
    Given Golden Capital's fund "Beta Fund" has a January financial year
    When Meera sets go-live of "Beta Fund" to "2027-01-01"
    Then go-live is accepted

  # E5 — Edge case: a locked statement set ending after go-live blocks switching on
  Scenario: E5 A locked quarter after go-live blocks switching on
    Given the ledger system accounts are set
    And the opening balance is approved
    And the statement set "2026-04-01" to "2026-06-30" is locked
    When Meera switches the ledger on
    Then switching on is refused with "Unlock 01/04/2026 – 30/06/2026 first"

  # E6 — Edge case: a locked set ending the day before go-live is not affected and does not block
  Scenario: E6 A locked quarter before go-live does not block
    Given the ledger system accounts are set
    And the opening balance is approved
    And the statement set "2026-01-01" to "2026-03-31" is locked
    When Meera switches the ledger on
    Then the ledger is on from "2026-04-01"

  # E7 — Edge case: TDS payable is needed only when a distribution since go-live withheld tax
  Scenario: E7 No taxed distribution, no TDS payable gap
    Given the ledger system accounts are set except "TDS payable"
    Then the gap list does not name "TDS payable"

  # E8 — Edge case: a distribution with tax makes TDS payable a required system account
  Scenario: E8 A taxed distribution makes TDS payable a gap
    Given the ledger system accounts are set except "TDS payable"
    And a distribution since go-live withheld tax
    Then the gap list names "TDS payable"

  # E9 — Edge case: investment system accounts are needed only when the fund has holdings
  Scenario: E9 No holdings, no investment system-account gaps
    Given the ledger system accounts are set except "Investments at cost"
    Then the gap list does not name "Investments at cost"
    When the fund has a portfolio investment
    Then the gap list names "Investments at cost"

  # E10 — Edge case: a rule into a liability conflicts (balance-sheet accounts are ledger-only)
  Scenario: E10 A rule into Payables is a conflict
    Given the ledger system accounts are set
    And the mapping rule "Expense" "Accrued Audit" sends entries to "Payables"
    Then the conflict list names "Expense · Accrued Audit"

  # E11 — Edge case: an uploaded gain into the Realised gain system account conflicts with the sale recipe
  Scenario: E11 An uploaded realised gain is a conflict
    Given the ledger system accounts are set
    And the mapping rule "Gain" "Realised Gain" sends entries to "Realised gain on investments"
    Then the conflict list names "Gain · Realised Gain"
    And the conflict for "Gain · Realised Gain" says "which the ledger fills from portfolio sales and valuations"

  # E12 — Edge case: an excluded rule never conflicts
  Scenario: E12 Excluded rules are not conflicts
    Given the ledger system accounts are set
    Then the conflict list does not name "Portfolio Allocation · (any name)"

  # E13 — Edge case: switching on twice changes nothing the second time and notifies once
  Scenario: E13 A second Switch on is a no-op
    Given the ledger system accounts are set
    And the opening balance is approved
    When Meera switches the ledger on
    And Meera switches the ledger on
    Then the ledger is on from "2026-04-01"
    And Ravi has 1 fund ledger notification

  # X1 — Error case: a system account must be an account of its type
  Scenario: X1 Bank can't be an expense account
    When Meera sets the "Bank" system account to "Professional fees"
    Then the system account is refused with "Bank must be an asset account"

  # X2 — Error case: an income or expense account without settles-against blocks switching on
  Scenario: X2 An account with no settles-against rule blocks switching on
    Given the ledger system accounts are set
    And the opening balance is approved
    And the account "Directors' fees" of type "expense" has no settles-against rule
    When Meera switches the ledger on
    Then switching on is refused with "Set the offset account of Directors' fees"

  # X3 — Error case: the opening balance must be approved first
  Scenario: X3 An unapproved opening balance blocks switching on
    Given the ledger system accounts are set
    And the opening balance is entered but not approved
    When Meera switches the ledger on
    Then switching on is refused with "Approve the opening balance first"

  # X4 — Error case: a conflicting mapping rule blocks switching on and says why
  Scenario: X4 A Cash In Hand rule into Bank blocks switching on
    Given the ledger system accounts are set
    And the opening balance is approved
    And the mapping rule "Cash In Hand" "" sends entries to "HDFC Current A/c 0123"
    When Meera switches the ledger on
    Then switching on is refused with "Resolve 1 mapping conflict"
    And the conflict for "Cash In Hand · (any name)" says "Bank would count your cash twice"

  # X6 — Error case: settles against must be an asset or liability
  Scenario: X6 Settling against an expense account is refused
    When Meera sets "Professional fees" to settle against "Management fee"
    Then the rule is refused with "Offset account must be an asset or liability account"

  # X7 — Error case: only income and expense accounts settle
  Scenario: X7 A balance-sheet account can't have a settles-against rule
    When Meera sets "HDFC Current A/c 0123" to settle against "Payables"
    Then the rule is refused with "Offset account is only for income and expense accounts"

  # X9 — Error case: go-live can't move while the ledger is on
  Scenario: X9 Changing go-live while on is refused
    Given the ledger system accounts are set
    And the opening balance is approved
    And Meera switches the ledger on
    When Meera sets go-live of "Alpha AIF I" to "2027-04-01"
    Then go-live is refused with "Switch the ledger off to change the ledger start date"

  # E49 — Edge case: go-live stays put once an opening balance is approved (it is dated on that go-live's eve)
  Scenario: E49 Go-live fixed after an approved opening balance
    Given the ledger system accounts are set
    And the opening balance is approved
    When Meera sets go-live of "Alpha AIF I" to "2027-04-01"
    Then go-live is refused with "An approved opening balance is dated 31/03/2026, so the ledger start date stays 01/04/2026"

  # E50 — Edge case: a system account can't change to a type its kind doesn't allow
  Scenario: E50 Bank account can't become a liability
    Given the ledger system accounts are set
    When Meera changes the type of "HDFC Current A/c 0123" to "liability"
    Then the type change is refused with "is the Bank system account"

  # E52 — Edge case: switching off a fund that was never on does nothing and tells nobody
  Scenario: E52 Switch off on a never-on fund
    Given Golden Capital has a fund "Gamma AIF II" with no statement accounts
    When Meera switches the ledger off for "Gamma AIF II"
    Then "Gamma AIF II" has no ledger settings row
    And Ravi has 0 fund ledger notifications
