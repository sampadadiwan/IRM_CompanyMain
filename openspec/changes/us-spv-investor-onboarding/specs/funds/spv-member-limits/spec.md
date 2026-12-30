# Spec Delta

## Purpose

Shows each US SPV's beneficial owner count and ERISA share and warns before a limit is reached.

## ADDED Requirements

### Requirement: Members list
The system SHALL list a US SPV's members with status, reason and counts of Eligible, Needs review and Blocked.

#### Scenario: Counts
- **WHEN** an approver opens the members tab
- **THEN** the three counts add up to the number of commitments

### Requirement: Beneficial owner count
For a 3(c)(1) SPV the system SHALL sum the look-through count of distinct investors and warn from 90% of the limit; above the limit it SHALL say over limit. It SHALL NOT block.

#### Scenario: Near the limit
- **WHEN** the count reaches 90 of 100
- **THEN** a near-limit warning is shown and one alert sent

#### Scenario: At and over
- **WHEN** the count is 100 and then 101
- **THEN** 100 shows near limit and 101 shows over limit

#### Scenario: One investor twice
- **WHEN** an investor has two commitments
- **THEN** they count once

#### Scenario: Look-through
- **WHEN** a company has a look-through count of 5
- **THEN** it counts as 5

### Requirement: ERISA share
The system SHALL show retirement-plan committed money as a share of commitments excluding the manager's affiliates, warn from 20% and say over limit at 25% or more. It SHALL NOT block.

#### Scenario: Near ERISA limit
- **WHEN** the share is 20%
- **THEN** a near-limit warning is shown

#### Scenario: At 25 percent
- **WHEN** the share is exactly 25%
- **THEN** it says over limit

#### Scenario: Affiliates excluded
- **WHEN** an affiliate commitment exists
- **THEN** it is left out of the total

#### Scenario: No money yet
- **WHEN** all commitments are zero
- **THEN** the share shows 0% without error
