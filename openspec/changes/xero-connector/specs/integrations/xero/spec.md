# Spec Delta

## Purpose

Connects a portfolio company's Xero organisation to the fund's CapHive so the company's closed months arrive as unapproved monthly KPIs, with corrections to approved months sent to review, and a simulated Xero for demos and tests.

## ADDED Requirements

### Requirement: Founders connect through a link
The system SHALL let a company admin send a portfolio company's contact a connect link that is valid for 7 days and works once, SHALL let the contact connect the company's Xero through it without a CapHive account, and SHALL reveal no fund or company data beyond their names.

#### Scenario: Link sent
- **WHEN** an admin sends a connect link for Rhea Tech to kiran@rheatech.in
- **THEN** Kiran receives an email with the link and the admin sees "Connect link sent to kiran@rheatech.in (valid until <date>)"

#### Scenario: Founder connects
- **WHEN** Kiran opens the link, signs in to Xero and allows access
- **THEN** the connection is saved for Rhea Tech, the link stops working, and Kiran sees "Rhea Tech's Xero is connected. You can close this page."

#### Scenario: Expired or used link
- **WHEN** the link is older than 7 days or has been used
- **THEN** the page says "This link has expired. Ask <fund> for a new one." and nothing is connected

### Requirement: Choose the organisation
The system SHALL ask which organisation belongs to the company when Xero grants access to several, SHALL connect the only one directly, and SHALL refuse an organisation already connected to another company of the firm.

#### Scenario: Several organisations
- **WHEN** Xero grants access to 2 organisations
- **THEN** the person picks one and only that one is connected

#### Scenario: Organisation already connected
- **WHEN** the chosen organisation is connected to another company of the firm
- **THEN** it is refused with "That Xero organisation is already connected to <company>."

### Requirement: Daily fetch into monthly KPI reports
The system SHALL read the last three closed months every day for each healthy Xero connection and SHALL create or update, per month, the company's Actual monthly KPI report with each mapped KPI as an unapproved KPI from Xero.

#### Scenario: Months fetched
- **WHEN** the daily fetch runs on Nov 20, 2026 for a mapped company
- **THEN** Aug, Sep and Oct 2026 have monthly KPI reports whose mapped KPIs are unapproved and marked from Xero

#### Scenario: Sum of accounts
- **WHEN** Sales is 11,90,000 and Other revenue is 50,000, both mapped to Revenue
- **THEN** Revenue for the month is 12,40,000

#### Scenario: Current month not read
- **WHEN** the fetch runs mid-November
- **THEN** no November report is created

### Requirement: Approved figures are never changed silently
The system SHALL update an unapproved KPI from Xero when Xero changes, SHALL never change an approved KPI or an uploaded KPI, and SHALL put each differing approved or uploaded figure in the review list.

#### Scenario: Unapproved updated
- **WHEN** Oct revenue changes in Xero before approval
- **THEN** the unapproved KPI shows the new value

#### Scenario: Approved changed in Xero
- **WHEN** Oct revenue was approved at 12,40,000 and Xero now shows 12,90,000
- **THEN** the approved KPI stays 12,40,000 and the review list shows "Revenue · Oct 2026 · 12,40,000 → 12,90,000"

### Requirement: Health and renewal
The system SHALL renew Xero's access without people, store the renewal Xero returns each time, and move the connection to Needs reconnecting with one alert when Xero refuses.

#### Scenario: Renewal
- **WHEN** the access token has expired
- **THEN** the fetch renews it once, stores the new renewal token and continues

#### Scenario: Access removed
- **WHEN** the company removes CapHive in Xero
- **THEN** the connection is Needs reconnecting and admins get one alert

### Requirement: Simulated Xero
The system SHALL provide a simulated Xero with an organisation, a chart of accounts and monthly amounts editable in its console, answering in Xero's report formats and errors, and SHALL never contact Xero for a simulated connection.

#### Scenario: Edit an amount and fetch
- **WHEN** an admin edits Oct Sales in the console and clicks Sync now
- **THEN** Oct revenue reflects the new amount (or a review item when approved)
