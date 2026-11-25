# Spec Delta

## ADDED Requirements

### Requirement: Accounting showcase
Prepare SHALL add a portfolio company with the standard KPIs and simulated books for each of QuickBooks Online, Zoho Books and Tally, and the Scenarios tab SHALL offer a "Portco books → KPIs" scenario for each that runs the real connector end to end on the simulated books.

#### Scenario: Portco books → KPIs
- **WHEN** an admin runs the scenario for a system
- **THEN** every step passes: the months arrive unapproved, the latest is approved, and a correction waits for approval
