# Microsoft Teams Alerts: Business Rules

- Features: `features/integrations/teams.feature`, security `features/security/integrations_teams.feature`.
- Setup: Alpha Capital, Meera (company admin), Alpha Growth Fund I with call Q3 2026 Drawdown (INR 25,00,00,000 due Dec 15, 2026).

| # | Scenario | Given | When | Then |
|---|---|---|---|---|
| H1 | Add a channel | — | Add channel "#fund-ops" with a logic.azure.com address | "#fund-ops added…"; Connected; page shows `host/…/paths/invoke`, never the `sig` |
| X1 | Not Teams | — | Add with https://hooks.northwind.example/caphive | "That isn't a Teams Workflows address."; none added |
| X2 | Private | The Teams host resolves to 10.0.0.5 | Add | "That address is on a private network"; none added |
| H2 | Call approved | Channel subscribed | Raj approves the call | Card text "Capital call Q3 2026 Drawdown approved for Alpha Growth Fund I: INR 25,00,00,000 due on Dec 15, 2026."; names bold; Open in CapHive → the call |
| H3 | Test message | — | Send test message | "CapHive is connected to this channel." |
| H4 | Investor details on | Details switched on | Rhea's remittance Paid | "Rhea Family Trust paid INR 1,25,00,000 in full on Q3 2026 Drawdown (Alpha Growth Fund I): 14 of 20 investors paid." |
| E1 | Literal names | Fund renamed "[Alpha](https://evil.example) <b>*Co*</b>" | Call approved | One bold TextRun with exactly that text |
| E2 | Throttled | Teams answers 429 Retry-After 30, then 202 | Call approved | Delivered after 2 attempts |
| X3 | Workflow gone | Teams answers 404 | Call approved | Failed; Needs reconnecting; 1 alert; Reconnect → Connected |
| H5 | Simulated | A simulated channel | Test message | The console lists it; nothing leaves CapHive |
| E3 | Simulated fault | unavailable once | Call approved | Delivered after 2 attempts; the card is listed |
| X4 | Employee | Not a company admin | POST the form | Nothing added |
| X5 | Support | Support signed in as Meera | Add | Refused with the support message |
| X6 | Signature masked | Simulated channel | Test message | The API log shows `sig=[masked]` |
| X7 | No investor data | Details off | Rhea's remittance Paid | The fund-level sentence, no investor name |
