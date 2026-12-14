# Accounting Connectors: QuickBooks Online, Zoho Books and Tally — QA Checklist

> Run on staging with the simulated systems (Showcase prepared), and with real sandbox accounts once the region's apps
> exist. IDs from [business-rules.md](business-rules.md).

| ☐ | ID | Check | Steps | Expected | P/F |
|---|---|---|---|---|---|
| ☐ | — | Menu | A portfolio company › Misc | Connect Xero, Connect QuickBooks Online, Connect Zoho Books, Connect Tally | |
| ☐ | QB1 | QuickBooks link | Connect QuickBooks Online › send a link (simulated) › open it › Allow | "…QuickBooks Online is connected"; connection on the company | |
| ☐ | QB3 | QuickBooks figures | Sync now › Mapping › Add standard KPIs › Suggest › Confirm › Sync now | KPI import "QuickBooks Online · <company> · <3 months>", unapproved KPIs | |
| ☐ | ZB1 | Zoho choose | Connect Zoho Books › Try a simulated connection › two organisations › pick one | Connected to the chosen organisation | |
| ☐ | ZB3 | Zoho figures | As QB3 | Import "Zoho Books · …" | |
| ☐ | TA1 | Tally connect | Connect Tally › type the company name › Connect Tally | Connection page with the upload card | |
| ☐ | TA3 | Tally upload | Simulated Tally: download Sample Master.xml and DayBook.xml, upload both; map; Sync now | Activity Completed; import "Tally · …" | |
| ☐ | TA2 | Tally founder link | Send a Tally link; open it in a private window; upload the two files | "…Tally is connected"; the link can't be used again | |
| ☐ | TA5 | Wrong company | Upload another company's export | Refused with both names | |
| ☐ | QB7 | Access removed | Console › Faults › Refused (every call) › Sync now | Needs reconnecting, one alert | |
| ☐ | SH2 | Showcase | Simulators › Scenarios › the three "Portco books → KPIs" scenarios | All steps ✓ | |
| ☐ | C1 | Real QuickBooks sandbox | Connect an Intuit sandbox company; map; Sync now | As the simulated run | |
| ☐ | C2 | Real Zoho Books | Connect a Zoho Books trial organisation (India DC); map; Sync now; run the live contract checks | As the simulated run; report shapes confirmed (proposal A6) | |
| ☐ | C3 | Real Tally | Export Masters + Day Book from a TallyPrime demo company (tally_setup.md); upload | Ledgers and months as in Tally's Profit & Loss | |
| ☐ | C4 | Narrow width | Connect modal, upload card, founder upload page on a phone | Usable | |

| Tester | Build | Environment | Date | Result | Open defects |
|---|---|---|---|---|---|
| | | | | | |
