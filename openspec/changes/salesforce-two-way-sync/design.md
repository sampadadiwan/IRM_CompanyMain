# Salesforce Two-Way Sync: Design

> **Companions:** [Proposal](proposal.md) · [Business rules](business-rules.md) · [Tasks](tasks.md)

| # | Decision | Why |
|---|---|---|
| D1 | `SalesforceReadBack` runs at the end of `SalesforceProvider#sync_pass`; connectors opt in with `read_back?` | One place; HubSpot/Dynamics reuse it |
| D2 | ① Accounts: `SELECT Id FROM Account WHERE Id IN (…)` for matched Ids; missing → `IntegrationMatcher.unmatch!`, `notify_accounts_gone!(n)` | A deleted or merged-away Account is not returned by Id |
| D3 | ② Figures: rows for linked commitments (`SalesforceCommitmentRows`), `SELECT <external id>, <mapped fields> FROM <object> WHERE <external id> IN (…)`; a row differs when any mapped field differs (numbers as numbers) or the record is missing | The mapping decides the fields |
| D4 | Correction = `send_rows` (the same upsert and fingerprint as sends); off with `settings["correct_edits"] = false` | Same path as events |
| D5 | Activity: the pass's written count includes corrections; `error_message` carries the detail ("… put right (Paid__c)") | Visible without a new screen |
| D6 | Resend all: `IntegrationSendAll.call(…, force: true)` → payload `force` → `deliver_event` sends every row | Reuses the delivery job's retries |
| D7 | Switch: header Attributes, `.ios-toggle`, `PATCH correct_edits` (company admin) | House toggle |

Files: `salesforce/services/salesforce_read_back.rb`, `salesforce_provider.rb` (hook, `send_rows`, `read_back?`, force),
`integration_send_all.rb`, `integration_connection.rb#notify_accounts_gone!`, notifier + mailer `accounts_gone`,
header toggle, `_resend_modal`.

Later: `crm-two-way-read-back` generalised `SalesforceReadBack` into `IntegrationCrmReadBack` with connector hooks
(Salesforce's SOQL now lives in `SalesforceProvider#existing_account_ids` / `#read_back_records`); behaviour unchanged.
