# Spec Delta

## ADDED Requirements

### Requirement: M2 CRM scenarios
The showcase SHALL offer the scenarios "LP pays → CRM updated" and "Opportunity won → draft LP", runnable step by step or all at once on a prepared firm, against a simulated Salesforce connection that Prepare creates with an Account for each showcase LP.

#### Scenario: LP pays → CRM updated
- **WHEN** the scenario runs
- **THEN** the showcase LPs are matched, a payment is recorded, and the simulated Salesforce shows that commitment's record as paid

#### Scenario: Opportunity won → draft LP
- **WHEN** the scenario runs
- **THEN** a Closed Won opportunity for a new account is fetched into the review list, accepted into Showcase Fund I, and the new investor and commitment exist in CapHive, linked
