# funds/fund-ledger-chart-of-accounts Specification

## Purpose
Helps a fund build its chart of accounts (its statement accounts) quickly, from a starter
template for Indian AIFs or US VC/PE funds or by copying a sister fund, without overwriting
accounts it already has.

## Requirements

### Requirement: Starter templates
The system SHALL offer two starter templates, Indian AIF and VC/PE (US GAAP), each a list of
statement accounts with their type, settles-against account and system account. Applying a template SHALL
create only accounts whose names the fund does not already have, assign each system account not set to
its template account, and never change or delete existing accounts, rules or layouts.

#### Scenario: Template on an empty fund
- **WHEN** Meera applies the Indian AIF template to Gamma AIF II, which has no statement accounts
- **THEN** its accounts are created, every system account is assigned, and each new account is placed on the Balance Sheet or P&L under its type's heading

#### Scenario: Template on a fund with accounts
- **WHEN** Alpha AIF I already has "Professional fees" and applies the Indian AIF template
- **THEN** "Professional fees" is unchanged, the missing accounts are created, and the result says how many were created and skipped

### Requirement: Copy from another fund
The system SHALL let a user copy statement accounts, system accounts, settles-against accounts and tax types
from another fund of the same entity that the user can update. It SHALL NOT copy mapping rules,
journals, opening balances, go-live or the ledger switch, and SHALL skip names that already exist.

#### Scenario: Copy from a sister fund
- **WHEN** Meera copies from Alpha AIF I into Alpha AIF II
- **THEN** Alpha AIF II has Alpha AIF I's accounts, system accounts and settles-against rules, and no mapping rules or journals

#### Scenario: Fund of another entity
- **WHEN** a request copies from a fund of another entity
- **THEN** the request is refused

### Requirement: Create missing system accounts
At switch-on, for each required system account without an account the system SHALL offer to create an
account with a standard name (editable before saving) of the system account's type and assign it.

#### Scenario: Create Drawdown receivable
- **WHEN** the gap check lists Drawdown receivable and Meera clicks Create account
- **THEN** an asset account "Drawdown receivable" is created, placed under Assets, and assigned to the system account
