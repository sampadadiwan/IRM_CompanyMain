# integrations/dynamics Specification

## Purpose

Connects a firm's Dynamics 365: LP figures out to a CapHive commitment table, won opportunities in for review.

## Requirements

### Requirement: Connect
A company admin SHALL be able to connect the firm's Dynamics 365 org, entered as its org URL, through Microsoft Entra ID; only `https://<name>.crm[N].dynamics.com` org URLs SHALL be accepted, before any redirect. Without the region's app credentials Dynamics 365 SHALL show "Not set up in this region" with a simulated connection offered instead.

#### Scenario: Connect with an org URL
- **WHEN** Meera connects with `https://beta.crm4.dynamics.com`
- **THEN** a Connected connection "Dynamics 365 · beta.crm4.dynamics.com" exists, and the token was asked for that org only

### Requirement: Figures out
For each commitment of a matched investor the system SHALL keep one row in Dynamics 365 (by default the `cap_commitment` table, keyed by its alternate key `cap_caphiveid`, with `cap_accountid` set to the investor's account), upserted on call approval, verified payment, distribution approval and Send all figures, at most 100 rows per request, and SHALL NOT resend unchanged figures.

#### Scenario: Payment updates the row
- **WHEN** an LP's remittance becomes paid
- **THEN** that commitment's row shows CapHive's current paid figure, linked to the LP's account

### Requirement: Won deals in
The system SHALL fetch opportunities closed as Won (by default `statecode = 1`) changed since the last fetch, following the result pages, with their account and owner, into the connection's review list.

#### Scenario: Won opportunity fetched
- **WHEN** an opportunity is closed as Won and an admin clicks Sync now
- **THEN** the opportunity is in Review with its account, amount and owner

### Requirement: Matches
Investors SHALL be paired with Dynamics 365 accounts by the connection's match keys; suggestions are saved only when an admin confirms them.

#### Scenario: Suggest by name
- **WHEN** an admin suggests and confirms
- **THEN** investors are matched to the accounts of the same name

### Requirement: Sign-in kept
An expired access token SHALL be renewed once, storing the rotated refresh token; a refused renewal SHALL move the connection to Needs reconnecting with one alert; a reconnect SHALL be refused when it signs in to a different org.

#### Scenario: Token renewed, rotated
- **WHEN** the access token has expired and figures are sent
- **THEN** they are delivered after one renewal and the new refresh token is kept

### Requirement: Simulated
A simulated Dynamics 365 SHALL answer with Dataverse's URLs, shapes, errors and throttling, refuse OData it does not support with Dataverse's error shape, log every call, and let a tester close an opportunity as Won.

#### Scenario: Close as won in the console
- **WHEN** a tester closes an opportunity as Won and syncs
- **THEN** the opportunity is in Review
