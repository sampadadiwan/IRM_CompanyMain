# Salesforce Two-Way Sync: Business Rules

- Shared setup: Alpha Capital, the showcase prepared (20 LPs), all matched, all figures sent; simulated Salesforce.
- Feature: `features/integrations/salesforce_two_way.feature`; security in `features/security/integrations_salesforce.feature`.

| # | Scenario | Given | When | Then |
|---|---|---|---|---|
| H1 | Edited figure put right | Paid__c of Showcase LP 01 edited to 1 in Salesforce | A sync runs | Paid__c is CapHive's again; pass detail "1 edited in Salesforce, put right (Paid__c)" |
| H2 | Deleted record put back | LP 02's record deleted in Salesforce | A sync runs | The record exists again with CapHive's figures |
| H3 | Nothing drifted | — | A sync runs | No upsert; no detail |
| E1 | Account gone | LP 03's Account deleted in Salesforce | A sync runs | LP 03 unmatched; one "accounts_gone" alert; detail "1 matched Account gone from Salesforce" |
| E2 | Numbers compare as numbers | A figure stored as 1000.0 for 1000 | A sync runs | Not counted as edited |
| E3 | Switch off | Put right edits off; LP 01 edited | A sync runs | Not corrected; detail "… not corrected (off)" |
| H4 | Resend all | — | Resend all figures, confirmed | Every matched record sent, none skipped |
| X1 | Employee | Raj (employee) | PATCH correct_edits | Refused; setting unchanged |
