# CRM Connectors: HubSpot and Dynamics 365 — QA Checklist

> Run on staging with the simulated CRMs (Showcase prepared), and with real sandbox accounts once the region's apps
> exist. IDs from [business-rules.md](business-rules.md).

| ☐ | ID | Check | Steps | Expected | P/F |
|---|---|---|---|---|---|
| ☐ | H1 | Cards | Settings › Integrations | HubSpot and Dynamics 365: "Not set up in this region" + Try a simulated connection (or Connect once credentials exist) | |
| ☐ | H13 | Simulated HubSpot | Try a simulated connection › Allow | Connected; console lists a company per investor | |
| ☐ | H7 | Matches | HubSpot connection › Matches › Suggest › Confirm | Showcase LPs matched to companies | |
| ☐ | H5 | Send all | Send all figures | Activity: Delivered, N sent; console `p_caphive_commitment` records, associated with companies | |
| ☐ | H14 | Won deal | Console › deals › Mark Closed won › Sync now | Review lists the deal; Accept creates a draft investor and commitment | |
| ☐ | H15 | Dynamics won | Same on the Dynamics connection (Close as won) | Review lists the opportunity | |
| ☐ | H9 | Dynamics figures | Send all figures on Dynamics | Console `cap_commitment` rows with `cap_accountid` set | |
| ☐ | E5 | Rate limit | Console › Faults › Too many requests (next call) › Send all | Delivered after 2 attempts | |
| ☐ | X7 | Org URL | Real Connect with `https://example.com` | Refused, no Microsoft redirect | |
| ☐ | H16–H19 | Showcase | Simulators › Scenarios › run each CRM scenario | All steps ✓ | |
| ☐ | C1 | Real HubSpot sandbox | Connect a developer test portal with the object from the setup guide; Send all; win a deal; Sync now | As the simulated run | |
| ☐ | C2 | Real Dynamics trial | Connect a trial org with the table from the setup guide; same | As the simulated run | |
| ☐ | C3 | Narrow width | Fields / Matches tabs on a phone | Usable | |

| Tester | Build | Environment | Date | Result | Open defects |
|---|---|---|---|---|---|
| | | | | | |
