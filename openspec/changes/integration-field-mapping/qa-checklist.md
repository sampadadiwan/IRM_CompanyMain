# Integration Field Mapping: QA Checklist

> Run on staging with the simulated Salesforce (Showcase prepared). IDs from [business-rules.md](business-rules.md).

| ☐ | ID | Check | Steps | Expected | P/F |
|---|---|---|---|---|---|
| ☐ | H1 | Defaults | Fields tab without saving; Send all figures | "Using CapHive's default fields"; records on CapHive commitments | |
| ☐ | H2 | Own object | Fields › object Fund_Commitment__c › Load fields › map › Save › Send all | Records on Fund_Commitment__c (console) | |
| ☐ | X2 | Wrong type | Map Paid to Paid_Text__c › Save | Plain message naming the field | |
| ☐ | H4 | PAN key | Match keys PAN then name › Matches › Suggest | Suggestions say "by PAN" / "by name" | |
| ☐ | H6 | Inbound amount | Inbound amount ← Commitment_Amount__c › console › won opportunity › Sync now | Review shows that amount | |
| ☐ | C1 | Reset | Reset to defaults | Back to default fields | |
| ☐ | C2 | Narrow width | Fields tab on a phone | Usable | |

| Tester | Build | Environment | Date | Result | Open defects |
|---|---|---|---|---|---|
| | | | | | |
