# integrations/crm-matching Specification

## Purpose

Pairs a firm's investors with accounts in its CRM, by suggestion and a person's confirmation, so figures and won deals reach the right records.

## Requirements

### Requirement: Investors are matched to accounts by a person
The system SHALL suggest matches between the firm's investors and the CRM's accounts by exact name, SHALL save a match only when an admin confirms it, SHALL let an admin pick an account by searching, and SHALL refuse an account already matched to another investor.

#### Scenario: Suggestions confirmed
- **WHEN** an admin clicks Suggest matches and 18 of 20 investor names equal an account name
- **THEN** 18 suggestions are shown, none saved until the admin confirms, then "18 investors matched"

#### Scenario: Ambiguous name not suggested
- **WHEN** two accounts have the same name as one investor
- **THEN** no suggestion is made for that investor

#### Scenario: Account already matched
- **WHEN** an admin picks an account matched to another investor
- **THEN** it is refused with "That Salesforce Account is already matched to <investor>."

#### Scenario: Unmatch
- **WHEN** an admin unmatches an investor
- **THEN** no further figures are sent for that investor

### Requirement: Pulled records wait in a review list
The system SHALL put each new pulled record in the connection's review list once, SHALL create nothing in CapHive until an admin accepts it, and SHALL flag an accepted record whose source changed afterwards.

#### Scenario: Item appears once
- **WHEN** the same won opportunity is fetched twice
- **THEN** the review list holds it once

#### Scenario: Accept creates investor and commitment
- **WHEN** an admin accepts an item as a new investor in a fund with an amount and folio id
- **THEN** the investor and the commitment are created with the screens' own rules, the commitment is onboarding not completed, and the item is Accepted and linked

#### Scenario: Accept onto an existing investor
- **WHEN** an admin accepts an item onto an existing investor they can access
- **THEN** only the commitment is created and the investor is matched to the account

#### Scenario: Accept refused by the commitment's rules
- **WHEN** the folio id is already used in that fund
- **THEN** nothing is created and the commitment rule's message is shown

#### Scenario: Dismiss
- **WHEN** an admin dismisses an item
- **THEN** it moves to Dismissed and later fetches of the same record don't bring it back unless its amount or stage changes

#### Scenario: Changed after accept
- **WHEN** an accepted opportunity's amount changes in the CRM
- **THEN** its item shows "Changed in Salesforce since you accepted it" and the commitment is not changed

### Requirement: Only admins of the firm manage matches and reviews
The system SHALL allow matching, accepting and dismissing only to company admins of the connection's firm, including on direct requests.

#### Scenario: Another firm's item
- **WHEN** an admin of another firm posts Accept for this firm's item
- **THEN** it is refused and nothing is created
