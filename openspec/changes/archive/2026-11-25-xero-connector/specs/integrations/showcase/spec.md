# Spec Delta

## ADDED Requirements

### Requirement: M3 books scenario
The showcase SHALL offer "Portco books → KPIs" on a prepared firm, against a simulated Xero connection for a showcase portfolio company that Prepare creates with three closed months of figures.

#### Scenario: Portco books → KPIs
- **WHEN** the scenario runs
- **THEN** the accounts are mapped, the fetch's KPI import fills three monthly KPI reports with unapproved KPIs, they are approved, a later correction in Xero waits as an unapproved KPI, and approving it replaces the approved value
