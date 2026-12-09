# Spec Delta

## Purpose

Lets a fund connect its own US bank account through Plaid so CapHive reads the account's posted deposits on its own,
keeps the connection healthy (reconnect, consent expiry, withdrawn deposits) and stops reading on disconnect.

## ADDED Requirements

### Requirement: Plaid is offered only where it can work
The system SHALL offer the Plaid bank feed only on a site that has Plaid credentials, to a firm with Integrations on and
the Plaid connector switched on, for a fund whose currency is USD; elsewhere it SHALL NOT show a Connect action.

#### Scenario: USD fund on the US site
- **WHEN** a fund-side admin of a firm with Plaid on opens a USD fund on the US site
- **THEN** the fund page shows a Bank feed card with a Connect bank button

#### Scenario: Non-USD fund
- **WHEN** the same admin opens an INR fund
- **THEN** the Bank feed card says "Bank feeds need a USD fund on the US site" and has no Connect bank button

#### Scenario: Site without Plaid credentials
- **WHEN** the site has no Plaid credentials
- **THEN** the Plaid connector shows "Coming soon" in the Integrations catalogue and no fund shows a Bank feed card

#### Scenario: Connector switched off for the firm
- **WHEN** CapHive support switches Plaid off for the firm
- **THEN** no Connect bank button is shown, existing connections stop reading, and their settings and history are kept

### Requirement: Connecting a fund's bank
The system SHALL let a user who may manage the fund's connections connect a bank through Plaid's popup, SHALL store the
access it receives encrypted on a connection owned by the fund, and SHALL refuse a second connection for the same bank
account on the same fund.

#### Scenario: Successful connect
- **WHEN** the admin clicks Connect bank, signs in at Chase in Plaid's popup and approves checking ****4521
- **THEN** a connection "Chase ****4521" owned by the fund is Connected and the card shows it

#### Scenario: Popup cancelled
- **WHEN** the admin closes Plaid's popup without approving
- **THEN** no connection is created and the page shows "Connection cancelled"

#### Scenario: Same account again
- **WHEN** the admin connects Chase ****4521 again for the same fund
- **THEN** it is refused with "Chase ****4521 is already connected to Alpha Growth Fund I" and the first connection is unchanged

#### Scenario: Account already feeding another fund
- **WHEN** the admin of a second USD fund shares Chase ****4521, which already feeds Alpha Growth Fund I, with or without other accounts
- **THEN** it is refused with "Chase ****4521 is already connected to Alpha Growth Fund I" — each bank account feeds one fund only, compared account by account (same bank, same last four digits)

#### Scenario: User without connection rights
- **WHEN** a fund-side user who may not manage the fund's connections opens the fund
- **THEN** the card shows the status only, and a direct request to connect is refused

#### Scenario: Investor
- **WHEN** an investor user of the fund opens any fund or call page
- **THEN** no Bank feed card or bank feed information is shown

#### Scenario: Support signed in as a user
- **WHEN** CapHive support signed in as a firm user clicks Connect bank
- **THEN** it is refused with "Bank connections can't be made while CapHive support is signed in as you"

### Requirement: Posted deposits are read and kept
The system SHALL read the connection's changes since its last read, SHALL keep only posted money-in transactions in the
fund's currency on the accounts chosen at connect, SHALL skip and count pending, outgoing and other-currency
transactions, and SHALL keep each bank transaction once.

#### Scenario: First read
- **WHEN** a connection is made
- **THEN** CapHive reads the last 90 days and keeps every posted USD deposit on the chosen accounts

#### Scenario: Pending deposit
- **WHEN** a read returns a deposit marked pending
- **THEN** it is not kept and Activity counts it skipped

#### Scenario: Pending becomes posted
- **WHEN** a later read removes the pending deposit and adds its posted version
- **THEN** only the posted deposit is kept

#### Scenario: Outgoing payment
- **WHEN** a read returns a $40,000 payment out of the account
- **THEN** it is not kept and Activity counts it skipped

#### Scenario: Other currency
- **WHEN** a read returns a EUR deposit on a USD fund
- **THEN** it is not kept and Activity counts it skipped with "other currency"

#### Scenario: Same transaction twice
- **WHEN** two reads both return the same posted deposit
- **THEN** it is kept once

#### Scenario: Read interrupted
- **WHEN** a read fails part-way
- **THEN** the next read starts from the same point and no deposit is lost or kept twice

### Requirement: Plaid's messages only trigger a read
The system SHALL accept Plaid's messages only when Plaid's signature checks out, SHALL use them only to schedule a read
of the matching connection (at most one a minute), and SHALL never take deposit data from the message itself.

#### Scenario: Valid message
- **WHEN** Plaid sends a signed "new transactions" message for the connection's bank login
- **THEN** a read of that connection starts within a minute

#### Scenario: Burst of messages
- **WHEN** Plaid sends 5 messages for the same connection within 10 seconds
- **THEN** at most two reads run

#### Scenario: Unsigned or forged message
- **WHEN** a message arrives without a valid Plaid signature
- **THEN** it is refused and nothing is read

#### Scenario: Unknown bank login
- **WHEN** a validly signed message names a bank login no connection holds
- **THEN** it is accepted and ignored

### Requirement: Scheduled safety-net reads
The system SHALL also read each connected bank feed on a schedule, so a missed Plaid message never leaves deposits
unread for more than the interval.

#### Scenario: No message received
- **WHEN** Plaid sends no message for 6 hours
- **THEN** a scheduled read runs and picks up any new deposits

### Requirement: Broken bank access is visible and recoverable
The system SHALL move a connection whose bank access is refused to Needs reconnecting with one alert to the firm's
admins, SHALL let an allowed user reconnect through Plaid's popup, and SHALL read everything missed once reconnected.

#### Scenario: Bank asks to sign in again
- **WHEN** a read is refused because the bank needs a new sign-in
- **THEN** the connection is Needs reconnecting, the firm's admins get one email, and the card shows Reconnect

#### Scenario: Reconnect
- **WHEN** the admin clicks Reconnect and signs in again at the bank
- **THEN** the connection is Connected and the next read returns the deposits posted while it was broken

#### Scenario: Access revoked at the bank
- **WHEN** Plaid reports that the account holder revoked CapHive's access
- **THEN** the connection is Needs reconnecting with one alert, and kept deposits stay

### Requirement: Consent expiry is warned ahead
The system SHALL show a warning and send one email to the firm's admins when Plaid reports that the bank's consent
ends within 7 days.

#### Scenario: Consent ends soon
- **WHEN** Plaid reports the consent for Chase ****4521 ends on Dec 17
- **THEN** the card shows "Reconnect before Dec 17, 2026 to keep the bank feed running" and one email is sent

### Requirement: Withdrawn deposits are handled
The system SHALL drop a kept deposit that the bank withdraws if it was not recorded as a payment, and SHALL keep the
payment and warn the firm's admins if it was.

#### Scenario: Withdrawn, not recorded
- **WHEN** a read removes a kept deposit no payment was recorded from
- **THEN** the deposit is no longer kept

#### Scenario: Withdrawn after recording
- **WHEN** a read removes a kept deposit that payment #8812 was recorded from
- **THEN** payment #8812 stays, Activity shows a warning, and the firm's admins get "Chase withdrew a deposit already recorded as payment #8812 — check it"

### Requirement: Disconnect removes access
The system SHALL, on Disconnect, ask Plaid to remove CapHive's access, delete the stored access, stop reading, and keep
kept deposits, recorded payments and reconciliation results.

#### Scenario: Disconnect
- **WHEN** the admin confirms Disconnect on the connection
- **THEN** the connection is Disconnected, no further reads run, and Call #3's payments and results are unchanged

#### Scenario: Plaid unreachable on disconnect
- **WHEN** Plaid can't be reached during Disconnect
- **THEN** the connection is still Disconnected and its stored access deleted

### Requirement: Bank access is never exposed
The system SHALL keep the bank access key encrypted, SHALL NOT show, log, export or audit it, and SHALL keep the
fund's bank deposits out of investor views.

#### Scenario: Connection page
- **WHEN** an admin opens the connection page or its Activity
- **THEN** no access key or bank login secret appears

### Requirement: Simulated bank for demos and tests
The system SHALL offer a simulated Plaid bank whose connect, reads, refusals and disconnect behave like Plaid's, so the
feature can be shown and tested without a real bank.

#### Scenario: Simulated connection
- **WHEN** an admin makes a simulated Plaid connection and adds a simulated $250,000 deposit
- **THEN** the next read keeps it and it is matched like a real deposit
