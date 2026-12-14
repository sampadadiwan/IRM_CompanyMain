@integrations @integration_stubs
Feature: Capital call reconciliation from the fund's bank feed
  New deposits from a USD fund's bank feed are matched to each open capital call by the firm's Remittance Reconciliation
  agent — the same scoring, tiers, auto-apply, report and email as an uploaded statement; only the input differs.
  Worked examples: openspec/changes/plaid-bank-feed/business-rules.md § 3

  Background:
    Given Orbit Capital has Alpha Growth Fund I with Call #3 for the bank feed
    And Alpha Growth Fund I has a simulated bank feed on "4521"

  # H8 — Happy path: Exact wire recorded
  Scenario: H8 Exact wire recorded
    Given the bank has the "Trust wire"
    When Dana clicks Sync now on the bank feed
    And I open "Call #3"'s Reconciliation tab
    Then the "SMITH FAMILY TRUST" row shows "Matched"
    And the "SMITH FAMILY TRUST" row shows "Payment recorded"
    And the Trust's payment is "$250,000" dated "03/12/2026" with a bank feed reference
    And the results say "Source: Bank feed · Chase · ****4521 (deposits since 24/11/2026)"

  # H9 — Happy path: Auto-apply off
  Scenario: H9 Auto-apply off
    Given auto-apply of Matched deposits is off
    And the bank has the "Trust wire"
    When Dana clicks Sync now on the bank feed
    And I open "Call #3"'s Reconciliation tab
    Then the "SMITH FAMILY TRUST" row shows "Matched"
    And the Trust has 0 payments
    When I confirm the "SMITH FAMILY TRUST" row
    Then the Trust has 1 payment

  # H10 — Happy path: Run from the feed in the modal
  Scenario: H10 Run from the feed in the modal
    Given the bank has the "Trust wire"
    And the bank feed has been read and matched
    And I am logged in as Dana for the bank feed
    When I run reconciliation from the bank feed
    Then new reconciliation results were saved
    And the newest results were read from the bank feed
    And the "SMITH FAMILY TRUST" row shows "Matched"

  # H11 — Happy path: Two open calls, oldest first
  Scenario: H11 Two open calls, oldest first
    Given Call #4 is also open and the Trust owes on it
    And the bank has the "Trust wire"
    When Dana clicks Sync now on the bank feed
    Then the Trust has 1 payment
    And the Trust's payment is on "Call #3"
    When I open "Call #4"'s Reconciliation tab
    Then the "SMITH FAMILY TRUST" row shows "Recorded on another call"

  # H12 — Happy path: Upload still works
  Scenario: H12 Upload still works
    Given I am logged in as Dana for the bank feed
    When I run reconciliation uploading the JPMorgan statement with the Trust wire
    Then the results say "Source: Uploaded statement"
    And the "SMITH FAMILY TRUST" row shows "Payment recorded"
    And the Trust has 1 payment

  # H13 — Happy path: Report emailed on change
  Scenario: H13 Report emailed on change
    Given the bank has the "Trust wire"
    When Dana clicks Sync now on the bank feed
    Then "ops@orbit.example" got the reconciliation report

  # E26 — Edge case: Window edge (Call #3 on 01/12/2026: the window starts 24/11/2026)
  Scenario: E26 Window edge
    Given the bank has these transactions:
      | account | date       | amount    | description                              | currency | counterparty |
      | 4521    | 24/11/2026 | -10000.00 | BOOK TRANSFER CREDIT B/O: EARLY BIRD LLC | USD      |              |
      | 4521    | 23/11/2026 | -20000.00 | BOOK TRANSFER CREDIT B/O: TOO EARLY LLC  | USD      |              |
    And the bank feed has been read and matched
    And I am logged in as Dana for the bank feed
    When I run reconciliation from the bank feed
    Then the "EARLY BIRD LLC" row shows "No match"
    And there is no "TOO EARLY LLC" row

  # E27 — Edge case: Earlier review row stays
  Scenario: E27 Earlier review row stays
    Given the bank has the "Rivera wire"
    And the bank feed has been read and matched
    And the bank has the "Trust wire"
    When Dana clicks Sync now on the bank feed
    And I open "Call #3"'s Reconciliation tab
    Then the "RIVERA HOLDINGS LLC" row shows "Likely match"
    And the "SMITH FAMILY TRUST" row shows "Matched"

  # E28 — Edge case: No open call
  Scenario: E28 No open call
    Given Call #3 is fully paid
    And I note the reconciliation results and emails
    And the bank has the "Trust wire"
    When Dana clicks Sync now on the bank feed
    Then the fund has 1 kept deposit
    And no new reconciliation results were saved

  # E29 — Edge case: Nothing new
  Scenario: E29 Nothing new
    Given the bank has the "Trust wire"
    And the bank feed has been read and matched
    When Dana clicks Sync now on the bank feed
    Then no new reconciliation results were saved
    And no reconciliation report was emailed

  # E30 — Edge case: Unchanged rows, no email
  Scenario: E30 Unchanged rows, no email
    Given the bank has the "Trust wire"
    And the bank feed has been read and matched
    And I am logged in as Dana for the bank feed
    When I run reconciliation from the bank feed
    Then new reconciliation results were saved
    And no reconciliation report was emailed

  # E31 — Edge case: Agent missing (switched off after connecting: the tab goes, Activity says why)
  Scenario: E31 Agent missing
    Given the Remittance Reconciliation agent is switched off
    And I note the reconciliation results and emails
    And the bank has the "Trust wire"
    When the scheduled read of the bank feed runs
    Then the fund has 1 kept deposit
    And the newest read says "Set up the Remittance Reconciliation agent to match deposits"
    And no new reconciliation results were saved

  # E32 — Edge case: Name-only wire
  Scenario: E32 Name-only wire
    Given the bank has the "Rivera wire"
    When Dana clicks Sync now on the bank feed
    And I open "Call #3"'s Reconciliation tab
    Then the "RIVERA HOLDINGS LLC" row shows "Likely match"
    And Rivera has no payment

  # E33 — Edge case: Counterparty fallback
  Scenario: E33 Counterparty fallback
    Given the bank has these transactions:
      | account | date       | amount     | description   | currency | counterparty       |
      | 4521    | 03/12/2026 | -250000.00 | WIRE IN 77812 | USD      | SMITH FAMILY TRUST |
    When Dana clicks Sync now on the bank feed
    And I open "Call #3"'s Reconciliation tab
    Then the "WIRE IN 77812" row shows "Likely match"
    And the newest results note "name from Plaid's counterparty" on the "WIRE IN 77812" row
    And the Trust has 0 payments

  # E34 — Edge case: Internal sweep
  Scenario: E34 Internal sweep
    Given the bank has these transactions:
      | account | date       | amount      | description                         | currency | counterparty |
      | 4521    | 03/12/2026 | -1000000.00 | DEPOSIT SWEEP RETURN FROM MMF 0042  | USD      |              |
    When Dana clicks Sync now on the bank feed
    And I open "Call #3"'s Reconciliation tab
    Then the "DEPOSIT SWEEP RETURN" row shows "Internal"

  # E35 — Edge case: Upload first, then feed
  Scenario: E35 Upload first, then feed
    Given the Trust's $250,000 was recorded from an uploaded statement on 03/12/2026
    And the bank has the "Trust wire"
    When Dana clicks Sync now on the bank feed
    And I open "Call #3"'s Reconciliation tab
    Then the "SMITH FAMILY TRUST" row shows "Needs review"
    And the "SMITH FAMILY TRUST" row's reason says "may already be recorded from an uploaded statement"
    And the Trust's uploaded payment is the one it may duplicate
    And the Trust has 1 payment

  # E36 — Edge case: Feed first, then upload
  Scenario: E36 Feed first, then upload
    Given the bank has the "Trust wire"
    And the bank feed has been read and matched
    And I am logged in as Dana for the bank feed
    When I run reconciliation uploading the JPMorgan statement with the Trust wire
    Then the "SMITH FAMILY TRUST" row shows "Needs review"
    And the "SMITH FAMILY TRUST" row's reason says "may already be recorded from the bank feed"
    And the Trust has 1 payment

  # E37 — Edge case: Re-run never doubles
  Scenario: E37 Re-run never doubles
    Given the bank has the "Trust wire"
    And the bank feed has been read and matched
    And I am logged in as Dana for the bank feed
    When I run reconciliation from the bank feed
    Then the "SMITH FAMILY TRUST" row shows "Payment recorded"
    And the Trust has 1 payment

  # E38 — Edge case: HTML in a narration
  Scenario: E38 HTML in a narration
    Given the bank has these transactions:
      | account | date       | amount    | description                         | currency | counterparty |
      | 4521    | 03/12/2026 | -5000.00  | BOOK TRANSFER CREDIT <b>SMITH</b> X | USD      |              |
    When Dana clicks Sync now on the bank feed
    And I open "Call #3"'s Reconciliation tab
    Then the row shows the narration "<b>SMITH</b>" as text

  # E39 — Edge case: Feed stopped in the modal
  Scenario: E39 Feed stopped in the modal
    Given the bank feed needs reconnecting before the run
    And I am logged in as Dana for the bank feed
    When I open the run modal
    Then the run modal offers "Use the bank feed" disabled with "Bank feed stopped — reconnect first"

  # E40 — Edge case: No connection in the modal
  Scenario: E40 No connection in the modal
    Given the bank feed is disconnected
    And I am logged in as Dana for the bank feed
    When I open the run modal
    Then the run modal offers only an upload

  # X11 — Error case: Shortfall with no tolerance (an exact sender account, $25 short: Matched and Partial, recorded as
  # received under the existing rule — the remittance keeps the $25 due)
  Scenario: X11 Shortfall with no tolerance
    Given the bank has these transactions:
      | account | date       | amount     | description                                                                                            | currency | counterparty |
      | 4521    | 02/12/2026 | -499975.00 | FEDWIRE CREDIT VIA: CITIBANK/021000089 B/O: RIVERA HOLDINGS LLC ORG=/7700112233 RIVERA HOLDINGS LLC OBI=CALL 3 | USD |  |
    When Dana clicks Sync now on the bank feed
    And I open "Call #3"'s Reconciliation tab
    Then the "RIVERA HOLDINGS LLC" row shows "Matched"
    And the "RIVERA HOLDINGS LLC" row shows "Partial payment"
    And Rivera has a payment of "$499,975"

  # X12 — Error case: Feed requested with no connection
  Scenario: X12 Feed requested with no connection
    Given the bank feed is disconnected
    When Dana posts a bank feed run for Call #3 directly
    Then the newest results are blocked with "This fund has no bank feed"

  # E43 — Edge case: Demo data for a simulated feed (rake plaid:demo_feed) — one deposit of each kind, matched by the real agent
  Scenario: E43 Demo deposits for a simulated feed
    Given the Plaid demo feed is added for Orbit Capital
    And I am logged in as Dana for the bank feed
    When I open "Call #3"'s Reconciliation tab
    Then the Trust has 1 payment
    And the "RIVERA HOLDINGS LLC" row shows "Likely match"
    And the "HARBOR LANE PARTNERS LLC" row shows "No match"
    And the "DEPOSIT SWEEP RETURN" row shows "Internal"
    And the demo feed's read skipped 2 transactions

  # E44 — Edge case: Where a bank feed row came from (the deposit as the bank sent it, and its connection)
  Scenario: E44 See where a bank feed row came from
    Given the bank has the "Trust wire"
    When Dana clicks Sync now on the bank feed
    And I open "Call #3"'s Reconciliation tab
    Then the results' Source links to the bank feed's connection
    When I view the deposit of the "SMITH FAMILY TRUST" row
    Then the deposit popup shows "FEDWIRE CREDIT VIA: WELLS FARGO BANK/121000248 B/O: SMITH FAMILY TRUST ORG=/4417889210"
    And the deposit popup shows "250,000.00 USD"
    And the deposit popup shows "****4521"
    And the deposit popup shows "Posted"
    When I open the connection from the deposit popup
    Then I am on the bank feed's connection page

  # E45 — Edge case: Source for a fund-side user who can't open connections (the deposit, no connection link)
  Scenario: E45 Source for a user without connection rights
    Given the bank has the "Trust wire"
    And the bank feed has been read and matched
    And Sam Lee works on Alpha Growth Fund I without being a company admin
    And I am logged in as Sam
    When I open "Call #3"'s Reconciliation tab
    Then the results' Source is not a link
    When I view the deposit of the "SMITH FAMILY TRUST" row
    Then the deposit popup shows "250,000.00 USD"
    And the deposit popup offers no Open connection
