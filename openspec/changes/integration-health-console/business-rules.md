# Integrations Health Console: Business Rules

- Feature: `features/integrations/integration_health.feature`.
- Setup: Alpha Capital (Integrations on): Slack #fund-ops Needs reconnecting, Slack #deals healthy. Beta Partners (Integrations
  off): Salesforce · beta Failing ("Salesforce was unavailable").

| # | Scenario | Given | When | Then |
|---|---|---|---|---|
| H1 | Across firms | Super user Sam | Open health | #fund-ops (Needs reconnecting); Salesforce · beta (Failing, Not enabled for the firm); #deals not listed; Needs reconnecting count 1 |
| H2 | Filters | — | Filter Failing; then show healthy | Only Salesforce · beta; then #deals listed with no issue |
| E1 | Quiet and API low | Salesforce · alpha last success 3 days ago, 85 of 100 API calls used | Open | "No success for 2 days", "API limit low" |
| E2 | Simulated left out | A simulated Slack needing reconnecting | Open; then include simulated | Not listed; then listed |
| X1 | Mapped support | Support user Priya mapped to Alpha | Open | Alpha's rows only |
| X2 | Company admin | Meera | Open | Denied |
| X3 | Support as a client | Support signed in as Meera | Open | Refused |
