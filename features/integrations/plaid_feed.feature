@integrations @integration_stubs
Feature: Plaid bank feed — reading deposits, Plaid's messages, health and disconnect
  A connected fund's bank feed reads posted money-in transactions from the saved cursor (Sync now, Plaid's signed
  messages, the 6-hour safety net), keeps them as the fund's deposits, and reports the bank's problems on the connection.
  Worked examples: openspec/changes/plaid-bank-feed/business-rules.md § 2

  Background:
    Given Orbit Capital has Alpha Growth Fund I with Call #3 for the bank feed
    And Alpha Growth Fund I has a simulated bank feed on "4521"

  # H4 — Happy path: A posted deposit is kept
  Scenario: H4 A posted deposit is kept
    Given the bank has the "Trust wire"
    When Dana clicks Sync now on the bank feed
    Then the fund has 1 kept deposit
    And the kept deposit is "$250,000" dated "03/12/2026" on ****4521
    And the newest read counts read 1, written 1, skipped 0

  # H5 — Happy path: Bank asks to sign in again
  Scenario: H5 Bank asks to sign in again
    Given Plaid refuses access with "ITEM_LOGIN_REQUIRED"
    When Dana clicks Sync now on the bank feed
    Then the bank feed is "needs_reconnect"
    And the admins got 1 "needs_reconnect" alert
    When I open "Call #3"'s Reconciliation tab
    Then the Bank feed card offers "Reconnect"

  # H6 — Happy path: Plaid's signed message triggers a read
  Scenario: H6 Plaid's signed message triggers a read
    Given the bank has the "Trust wire"
    When Plaid posts a signed message for the bank login
    Then Plaid's message was 202 "sync"
    And the fund has 1 kept deposit

  # H7 — Happy path: Disconnect
  Scenario: H7 Disconnect
    Given the bank has the "Trust wire"
    And the bank feed has been read
    When Dana disconnects the bank feed
    Then the bank feed holds no credentials
    And the bank was asked to forget the login
    And the fund has 1 kept deposit

  # E9 — Edge case: Pending skipped
  Scenario: E9 Pending skipped
    Given the bank has the "Trust wire" still pending
    When Dana clicks Sync now on the bank feed
    Then the fund has 0 kept deposits
    And the newest read counts read 1, written 0, skipped 1
    And the newest read says "1 pending"

  # E10 — Edge case: Pending then posted
  Scenario: E10 Pending then posted
    Given the bank has the "Trust wire" still pending
    And the bank feed has been read
    And the pending "Trust wire" has posted
    When Dana clicks Sync now on the bank feed
    Then the fund has 1 kept deposit
    And the kept deposit is "$250,000" dated "03/12/2026" on ****4521

  # E11, E12, E13 — Edge cases: money out, another currency, an account not chosen
  Scenario: E11 E12 E13 Money out, other currency and other account skipped
    Given the bank has these transactions:
      | account | date       | amount    | description                   | currency | counterparty |
      | 4521    | 04/12/2026 | 40000.00  | WIRE OUT LEGAL FEES           | USD      |              |
      | 4521    | 04/12/2026 | -10000.00 | FX CREDIT EUR                 | EUR      |              |
      | 7788    | 04/12/2026 | -50000.00 | BOOK TRANSFER CREDIT SAVINGS  | USD      |              |
    When Dana clicks Sync now on the bank feed
    Then the fund has 0 kept deposits
    And the newest read counts read 3, written 0, skipped 3
    And the newest read says "1 outgoing"
    And the newest read says "1 other currency"
    And the newest read says "1 other account"

  # E14 — Edge case: Same transaction twice
  Scenario: E14 Same transaction twice
    Given the bank has the "Trust wire"
    And the bank feed has been read
    And the bank feed is read from the start again
    When Dana clicks Sync now on the bank feed
    Then the fund has 1 kept deposit
    And the newest read counts read 1, written 0, skipped 1

  # E15 — Edge case: Mutation during pagination
  Scenario: E15 Mutation during pagination
    Given the bank has these transactions:
      | account | date       | amount     | description                      | currency | counterparty |
      | 4521    | 02/12/2026 | -100000.00 | ACH CREDIT ORIG CO NAME:LEE FAMILY OFFICE ORIG ID:9 | USD |  |
      | 4521    | 03/12/2026 | -250000.00 | FEDWIRE CREDIT VIA: WELLS FARGO BANK/121000248 B/O: SMITH FAMILY TRUST OBI=CALL 3 | USD | |
      | 4521    | 04/12/2026 | -499975.00 | FEDWIRE CREDIT VIA: CITIBANK/021000089 B/O: RIVERA HOLDINGS LLC OBI=CALL 3 | USD | |
    And the bank pages 1 transaction at a time and changes them during page 2
    When Dana clicks Sync now on the bank feed
    Then the fund has 3 kept deposits
    And the newest read is "Completed"

  # E16 — Edge case: Read interrupted
  Scenario: E16 Read interrupted
    Given the bank has the "Trust wire"
    And the bank feed's cursor is noted
    And Plaid answers "unavailable" to every call
    When Dana clicks Sync now on the bank feed
    Then the fund has 0 kept deposits
    And the bank feed kept its cursor
    Given Plaid's fault is cleared
    When Dana clicks Sync now on the bank feed again
    Then the fund has 1 kept deposit

  # E17 — Edge case: Burst of messages
  Scenario: E17 Burst of messages
    When Plaid posts 5 signed messages for the bank login within a minute
    Then 1 read was started at once and 1 a minute later

  # E18 — Edge case: Message for unknown item
  Scenario: E18 Message for unknown item
    When Plaid posts a signed message for a bank login CapHive doesn't have
    Then Plaid's message was 200 ""
    And no read ran

  # E19 — Edge case: Message while paused (200, not 409 — Plaid retries anything else for a day)
  Scenario: E19 Message while paused
    Given the bank feed is paused
    When Plaid posts 1 signed messages for the bank login
    Then Plaid's message was 200 "not_syncing"
    And no read ran

  # E20 — Edge case: Consent ending
  Scenario: E20 Consent ending
    Given the bank's consent ends in 5 days
    When Dana clicks Sync now on the bank feed
    And Dana clicks Sync now on the bank feed again
    Then the admins got 1 "consent_expiring" alert
    When I open "Call #3"'s Reconciliation tab
    Then the Bank feed card says "to keep the bank feed running"
    And the Bank feed card offers "Reconnect"

  # E21 — Edge case: Withdrawn, not recorded
  Scenario: E21 Withdrawn, not recorded
    Given the bank has the "Trust wire"
    And the bank feed has been read
    And the bank withdraws the "Trust wire"
    When Dana clicks Sync now on the bank feed
    Then the fund has 0 kept deposits

  # E22 — Edge case: Withdrawn after recording
  Scenario: E22 Withdrawn after recording
    Given the bank has the "Trust wire"
    And the bank feed has been read
    And the kept "Trust wire" is recorded as a payment
    And the bank withdraws the "Trust wire"
    When Dana clicks Sync now on the bank feed
    And Dana clicks Sync now on the bank feed again
    Then the recorded payment is still there
    And the kept "Trust wire" is marked withdrawn
    And the fund has 0 kept deposits
    And the admins got 1 "deposit_withdrawn" alert

  # E23 — Edge case: Disconnect while Plaid down
  Scenario: E23 Disconnect while Plaid down
    Given Plaid answers "unavailable" to every call
    When Dana disconnects the bank feed
    Then the bank feed holds no credentials

  # E24 — Edge case: Plaid switched off later (Sync now is hidden then, so the 6-hour read is the trigger)
  Scenario: E24 Plaid switched off later
    Given the bank has the "Trust wire"
    And the bank feed is a real bank login
    And Plaid is not enabled for Orbit Capital
    When the scheduled read of the bank feed runs
    Then the fund has 0 kept deposits
    And the connection's settings are kept
    Given I am logged in as Dana for the bank feed
    When I open "Call #3"'s Reconciliation tab
    Then the Bank feed card says "switched off for your firm"

  # E25 — Edge case: Access revoked at the bank
  Scenario: E25 Access revoked at the bank
    Given the bank has the "Trust wire"
    And the bank feed has been read
    And Plaid refuses access with "USER_PERMISSION_REVOKED"
    When Dana clicks Sync now on the bank feed
    Then the bank feed is "needs_reconnect"
    And the fund has 1 kept deposit

  # X6 — Error case: Unsigned message
  Scenario: X6 Unsigned message
    When someone posts an unsigned message for the bank login
    Then Plaid's message was refused

  # X7 — Error case: Tampered body
  Scenario: X7 Tampered body
    When someone changes a signed message's body before posting it
    Then Plaid's message was refused

  # X8 — Error case: Stale signature
  Scenario: X8 Stale signature
    When someone replays a message signed 10 minutes ago
    Then Plaid's message was refused

  # S5 — Security: Webhook flood
  Scenario: S5 Webhook flood
    When someone posts 61 forged messages for the bank login within a minute
    Then the last forged message was turned away as too many
    And CapHive asked Plaid for at most 60 signing keys

  # X9 — Error case: Plaid temporarily down
  Scenario: X9 Plaid temporarily down
    Given the bank has the "Trust wire"
    And Plaid answers "unavailable" to the next call
    When Dana clicks Sync now on the bank feed
    Then the newest read is "Completed" after 2 attempts
    And the fund has 1 kept deposit

  # X10 — Error case: Plaid rejects for another reason
  Scenario: X10 Plaid rejects for another reason
    Given Plaid answers "field_rejected" to the next call
    When Dana clicks Sync now on the bank feed
    Then the newest read is "Failed"
    And the bank feed is "connected"
