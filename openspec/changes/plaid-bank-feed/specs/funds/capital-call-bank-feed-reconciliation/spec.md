# Spec Delta

## Purpose

Matches the deposits a fund's bank feed brings in against the fund's open capital calls with the existing remittance
reconciliation rules, without double-recording a deposit that an uploaded statement also shows.

## ADDED Requirements

### Requirement: New deposits are matched against every open call
The system SHALL, after a read that keeps new or changes kept deposits, run the remittance reconciliation on each open
capital call of the fund (an approved call with money still due), oldest call first, and SHALL NOT run it after a read
that changed nothing.

#### Scenario: New deposit, one open call
- **WHEN** a read keeps a new $250,000 deposit and Call #3 is the fund's only open call
- **THEN** a reconciliation runs on Call #3 and its Reconciliation tab reloads with the result

#### Scenario: Read with nothing new
- **WHEN** a read keeps no new deposit and changes none
- **THEN** no reconciliation runs

#### Scenario: Two open calls
- **WHEN** Calls #3 and #4 are both open and a read keeps a new deposit
- **THEN** Call #3 is reconciled first, then Call #4

#### Scenario: No open call
- **WHEN** a read keeps a new deposit and the fund has no open call
- **THEN** the deposit is kept and no reconciliation runs

#### Scenario: Reconciliation agent not set up
- **WHEN** a read keeps a new deposit and the firm has no Remittance Reconciliation agent
- **THEN** the deposit is kept, no reconciliation runs, and the Bank feed card says "Set up the Remittance Reconciliation agent to match deposits"

### Requirement: A feed run covers the call's whole window
The system SHALL give each bank-feed reconciliation every kept deposit of the fund dated on or after the call's date
minus 7 days, so the call's latest results always show every relevant deposit, not only the newest.

#### Scenario: Earlier review row stays visible
- **WHEN** Rivera's $499,975 deposit (Dec 2) is Needs review and a new deposit arrives Dec 3
- **THEN** Call #3's latest results show both Rivera's row and the new deposit

#### Scenario: Deposit before the window
- **WHEN** Call #3 is dated Dec 1 and a deposit is dated Nov 20
- **THEN** that deposit is not part of Call #3's results

### Requirement: Same matching rules as an upload
The system SHALL score, tier, auto-apply, report and allow Confirm, Reassign and Undo on bank-feed deposits exactly as
on uploaded-statement deposits, using the firm's Remittance Reconciliation settings.

#### Scenario: Exact with auto-apply on
- **WHEN** Smith Family Trust's $250,000 deposit names folio 1042 and auto-apply exact matches is Yes
- **THEN** a $250,000 payment dated Dec 3 is recorded on the trust's Call #3 remittance

#### Scenario: Exact with auto-apply off
- **WHEN** the same deposit arrives and auto-apply exact matches is No
- **THEN** the row shows as matched with Confirm, and no payment is recorded

#### Scenario: Within-tolerance shortfall
- **WHEN** Rivera's $499,975 deposit meets a $500,000 due with tolerance $0
- **THEN** the row is Needs review and no payment is recorded until someone confirms it

#### Scenario: Internal transfer
- **WHEN** a $1,000,000 book transfer from the fund's own money market account arrives
- **THEN** it is shown as internal and not matched to any investor

### Requirement: A deposit is recorded once
The system SHALL never record two payments from the same bank-feed deposit, across reads, runs or calls.

#### Scenario: Re-run
- **WHEN** Call #3 is reconciled from the bank feed twice
- **THEN** the trust's deposit has one payment and the second run shows it as already recorded

#### Scenario: Recorded on another call
- **WHEN** the trust's deposit was recorded on Call #3 and Call #4 is reconciled
- **THEN** Call #4 shows it as already recorded on Call #3 and records nothing

### Requirement: Feed and upload never double-record
The system SHALL send a deposit to Needs review, with the reason, instead of auto-recording it, when the remittance it
matches already holds a payment of the same amount on the same date that came from the other source (bank feed vs
uploaded statement).

#### Scenario: Upload first, then feed
- **WHEN** payment #8812 for $250,000 on Dec 3 was recorded from an uploaded statement and the bank feed then brings the same wire
- **THEN** the feed row is Needs review with "may already be recorded from an uploaded statement (payment #8812)" and no second payment exists

#### Scenario: Feed first, then upload
- **WHEN** the feed recorded the trust's $250,000 on Dec 3 and a statement showing that wire is uploaded
- **THEN** the upload row is Needs review with "may already be recorded from the bank feed (payment #…)" and no second payment exists

### Requirement: Run Reconciliation offers the bank feed
The system SHALL offer, in a call's Run Reconciliation, "Use the bank feed" (default) whenever the fund has a bank
connection and "Upload a statement" always, SHALL disable the bank feed choice while the connection needs
reconnecting, and SHALL name the source on the results.

#### Scenario: Connected fund
- **WHEN** Sam opens Run Reconciliation on Call #3 of a fund with a healthy bank connection
- **THEN** "Use the bank feed" is selected, with the bank, last read time and window start shown

#### Scenario: Run from the feed
- **WHEN** Sam runs with "Use the bank feed"
- **THEN** the results show "Source: Bank feed · Chase ****4521 · read <time> (deposits since <date>)" without any file uploaded

#### Scenario: Connection needs reconnecting
- **WHEN** the fund's bank connection needs reconnecting
- **THEN** "Use the bank feed" is disabled with "Bank feed stopped — reconnect first" and "Upload a statement" is selected

#### Scenario: Fund with no bank connection
- **WHEN** the fund has no bank connection
- **THEN** the modal is unchanged from today (upload only)

### Requirement: Report email only on change
The system SHALL send the reconciliation report email for a bank-feed run (when the report email setting is on) only
when the run's results differ from the call's previous results.

#### Scenario: Results changed
- **WHEN** a feed run records the trust's payment
- **THEN** the report email is sent to the configured address

#### Scenario: Results unchanged
- **WHEN** a feed run brings no new or changed row for Call #4
- **THEN** no email is sent for Call #4
