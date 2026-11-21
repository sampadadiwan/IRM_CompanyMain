# Spec Delta

## Purpose

Connects a firm's Salesforce org to CapHive: LP commitment figures pushed onto matched Accounts, won opportunities pulled for review, and a simulated Salesforce for demos and tests.

## ADDED Requirements

### Requirement: Sign in to Salesforce
The system SHALL connect a firm's Salesforce org by Salesforce sign-in, SHALL keep the access renewed without the admin, and SHALL move the connection to Needs reconnecting when renewal is refused.

#### Scenario: Connect
- **WHEN** an admin signs in to Salesforce and allows access
- **THEN** the connection is Connected and names the org

#### Scenario: Session expired, renewed
- **WHEN** Salesforce answers that the session expired and renewal succeeds
- **THEN** the request is repeated once and succeeds; the admin sees nothing

#### Scenario: Renewal refused
- **WHEN** renewal is refused
- **THEN** the connection is Needs reconnecting and admins get one alert

### Requirement: Commitment figures are pushed for matched investors
The system SHALL keep one CapHive commitment record per commitment of each matched investor in Salesforce, with fund, folio, currency, committed, called, paid, unfunded, distributed and a CapHive link, updated after a call is approved, a remittance becomes Paid, a distribution is approved, or Send all figures; unchanged figures SHALL NOT be sent again.

#### Scenario: Payment updates figures
- **WHEN** a matched investor's remittance becomes Paid
- **THEN** that commitment's record shows the new paid and unfunded figures

#### Scenario: Call approved updates every LP of the fund
- **WHEN** a call is approved on a fund with 20 matched commitments
- **THEN** all 20 records are updated in at most one request per 200 records

#### Scenario: Unmatched investor
- **WHEN** an unmatched investor pays
- **THEN** nothing is sent for them and Activity counts them "not matched"

#### Scenario: Unchanged figures
- **WHEN** Send all figures runs twice with no change in between
- **THEN** the second run sends nothing and counts them skipped

#### Scenario: Object not installed
- **WHEN** the CapHive commitment object is missing in the org
- **THEN** sending fails with "Install the CapHive commitment object in Salesforce first" and the connection stays Connected

### Requirement: Won opportunities are pulled for review
The system SHALL read opportunities that became Closed Won since the last fetch and SHALL add each to the review list with its name, account, amount, currency, close date and owner.

#### Scenario: Won opportunity fetched
- **WHEN** an opportunity is marked Closed Won and the next fetch runs
- **THEN** it is in the review list with its details

#### Scenario: Opportunity not won
- **WHEN** an opportunity changes but is not won
- **THEN** it is not added

### Requirement: Salesforce's limits and errors are explained
The system SHALL skip a fetch when less than 10% of the org's daily API calls remain, SHALL treat Salesforce's limit answers as temporary, and SHALL record field rejections with the field name.

#### Scenario: Limit low
- **WHEN** Salesforce reports 8% of daily calls left
- **THEN** the fetch is Skipped "Salesforce API limit low (8% left)"

#### Scenario: Field rejected
- **WHEN** Salesforce rejects a field
- **THEN** the entry is Failed "Salesforce rejected field <name>" and the connection stays Connected

### Requirement: A simulated Salesforce runs the real connector
The system SHALL provide a simulated Salesforce whose API answers in Salesforce's formats and errors, with a console listing Accounts, Contacts, Opportunities and CapHive commitments, a Mark Closed Won action, faults and reset, and SHALL never contact Salesforce for a simulated connection.

#### Scenario: Simulated connect and push
- **WHEN** an admin creates a simulated Salesforce connection, matches an investor and records a payment
- **THEN** the simulated org holds that commitment's record with the new figures, and no request left CapHive

#### Scenario: Mark Closed Won in the console
- **WHEN** an admin marks a simulated opportunity Closed Won and clicks Sync now
- **THEN** the opportunity is in the review list
