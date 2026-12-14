# integrations/portfolio-scale Specification

## Purpose

Helps firms with many portfolio companies: copy a mapping between companies and send connect links to founders in bulk.

## Requirements

### Requirement: Copy a mapping from another connection
A company admin SHALL be able to fill a connection's Not mapped accounts from another connection of the same system in the same firm; rows already mapped or ignored SHALL NOT change, and targets SHALL be this connection's own KPIs or ledger accounts, paired by name.

#### Scenario: Copy from a sibling
- **WHEN** an admin copies Rhea Tech's Xero mapping onto Orbit Labs' Xero
- **THEN** Orbit's accounts are mapped to Orbit's KPIs of the same names, and accounts whose KPI Orbit lacks are listed as not copied

#### Scenario: Another firm's connection
- **WHEN** a copy names a connection of another firm
- **THEN** it is refused and nothing changes
