# integrations/hubspot Specification

## Purpose

Connects a firm's HubSpot: LP figures out to a CapHive commitment object, won deals in for review.

## Requirements

### Requirement: Connect
A company admin SHALL be able to connect the firm's HubSpot portal through HubSpot's OAuth app install; without the region's app credentials HubSpot SHALL show "Not set up in this region" with a simulated connection offered instead.

#### Scenario: Connect
- **WHEN** Meera connects and HubSpot grants portal 4417012
- **THEN** a Connected connection "HubSpot · Portal 4417012" exists and a security event is recorded

### Requirement: Figures out
For each commitment of a matched investor the system SHALL keep one record in HubSpot (by default the `p_caphive_commitment` object, keyed by its unique `caphive_id` property), upserted on call approval, verified payment, distribution approval and Send all figures, associated with the investor's company when created, and SHALL NOT resend unchanged figures.

#### Scenario: Payment updates the record
- **WHEN** an LP's remittance becomes paid
- **THEN** that commitment's HubSpot record shows CapHive's current paid and unfunded figures

### Requirement: Won deals in
The system SHALL fetch deals in the won stage (by default `dealstage = closedwon`) changed since the last fetch, with their company and owner, into the connection's review list.

#### Scenario: Won deal fetched
- **WHEN** a deal moves to closedwon and an admin clicks Sync now
- **THEN** the deal is in Review with its company, amount, close date and owner

### Requirement: Matches
Investors SHALL be paired with HubSpot companies by the connection's match keys; suggestions are saved only when an admin confirms them.

#### Scenario: Suggest by name
- **WHEN** an admin suggests and confirms
- **THEN** investors are matched to the companies of the same name

### Requirement: Sign-in kept
An expired access token SHALL be renewed once without the admin noticing; a refused renewal or missing scopes SHALL move the connection to Needs reconnecting with one alert; a reconnect SHALL be refused when it signs in to a different portal.

#### Scenario: Renewal refused
- **WHEN** HubSpot refuses the renewal
- **THEN** the delivery fails with "HubSpot refused CapHive's access" and the connection needs reconnecting

### Requirement: Simulated
A simulated HubSpot SHALL answer with HubSpot's URLs, shapes, errors and rate limits, log every call with tokens masked, and let a tester mark a deal Closed won.

#### Scenario: Mark Closed won in the console
- **WHEN** a tester marks a deal Closed won and syncs
- **THEN** the deal is in Review
