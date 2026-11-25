# Integration Entitlements: Business Rules

- Feature: `features/integrations/integration_entitlements.feature`.
- Setup: Alpha Capital with Integrations on (every integration switched on unless the scenario switches one off), Meera (company admin).

| # | Scenario | Given | When | Then |
|---|---|---|---|---|
| H1 | Off but listed | Teams off | Open Integrations | Teams card: "Not enabled for your firm", Ask to enable, no Add channel; Slack card connects |
| H2 | Ask to enable | Teams off | Ask to enable | "Request sent…"; one email to CapHive support "Alpha Capital asks to enable Microsoft Teams", reply-to Meera; card "Requested by Meera Shah on …" |
| E3 | Asked twice | Asked 2 days ago | POST again | No email |
| H3 | Switched on | Teams off, then on | Open Integrations | Teams card connects |
| E1 | Existing connection off | Slack connection subscribed; Slack off | Call approved | No Activity entry; banner "Slack isn't enabled for your firm…"; health "Not enabled" |
| E2 | Fetch skipped | A real Xero connection; Xero off | Fetch | Skipped "Xero not enabled for your firm" |
| E4 | Simulated allowed | Teams off | Try a simulated connection | Simulated channel connected; test message sent |
| X1 | Add directly | Teams off | POST the form | Nothing added |
| X2 | Sign-in directly | Slack off | POST connect | Back on Integrations with "Slack isn't enabled for your firm."; nothing left CapHive |
| X3 | Founder link | Xero link sent; Xero off | Founder starts | Expired page |
| X4 | Support can't ask | Teams off | Support signed in as Meera POSTs | No email |
| H4 | About page | A Slack connection | Click Slack on its card | "Enabled for your firm", what it does, Sends to Slack, the three events, the connection, Connect |
| H5 | About page while off | Xero · fund books off | Open its page | "Not enabled for your firm", Fetches from…, Each fund; Ask to enable works from the page |
| X5 | About access | — | Unknown key; an employee | 404; denied |
| X6 | Tally while off | Tally off | POST a Tally connection by company name | "…isn't enabled for your firm."; no connection |
