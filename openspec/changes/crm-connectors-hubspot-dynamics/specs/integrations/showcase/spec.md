# Spec Delta

## ADDED Requirements

### Requirement: CRM scenarios for HubSpot and Dynamics 365
Prepare SHALL add a simulated HubSpot and a simulated Dynamics 365 connection to the showcase (firms prepared earlier are offered Prepare again), and the Scenarios tab SHALL offer "LP pays → HubSpot updated", "Deal won → draft LP (HubSpot)", "LP pays → Dynamics 365 updated" and "Opportunity won → draft LP (Dynamics 365)", each running CapHive's real event, delivery, fetch and accept paths.

#### Scenario: LP pays → HubSpot updated
- **WHEN** an admin runs the scenario
- **THEN** every step passes and the simulated HubSpot record shows the LP's paid figure
