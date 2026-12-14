# CRM Two-Way Read-Back (HubSpot and Dynamics 365): Proposal

> **Audience:** Business team, product, QA, support. **Companions:** [Design](design.md) · [Business rules](business-rules.md) · [Tasks](tasks.md)
> Builds on [`salesforce-two-way-sync`](../salesforce-two-way-sync/proposal.md) (the rules) and
> [`crm-connectors-hubspot-dynamics`](../crm-connectors-hubspot-dynamics/proposal.md) (the connectors).

## Why

- Salesforce connections already keep the CRM honest: each sync reads back the figures CapHive sent and puts right
  anything someone edited or deleted there, unmatches Accounts that are gone, and offers Resend all figures.
- HubSpot and Dynamics 365 connections send the same figures but never look at them again. A paid figure typed over in
  HubSpot, or a CapHive commitment row deleted in Dynamics 365, stays wrong until that commitment's figures next change.
- A company deleted (or merged) in HubSpot, or an account deleted in Dynamics 365, makes every later send for that
  investor fail with no explanation.
- Resend all figures was offered on HubSpot and Dynamics connections but skipped unchanged records, so it did nothing
  more than Send all figures.

## What Changes

- **The same read-back for every CRM.** One shared read-back runs at the end of each HubSpot, Dynamics 365 and
  Salesforce sync. Each CRM answers three questions its own way: which matched accounts still exist, what the sent
  records hold now, and how to send rows again.
- **Edits and deletes put right** on HubSpot and Dynamics 365, with the same Activity words as Salesforce: "1 edited,
  1 deleted in HubSpot, put right (paid)". A HubSpot record recreated after a delete is associated with the LP's
  company again; a Dynamics row gets its account lookup again.
- **Put right edits made in HubSpot / Dynamics 365** switch on the connection (on by default); off, edits are only
  counted.
- **Companies / accounts gone:** a matched HubSpot company (deleted or merged) or Dynamics 365 account (deleted, or
  merged into another) is unmatched, and the admins get one alert in the CRM's word: "1 HubSpot Company to match
  again".
- **Resend all figures** now really resends everything on HubSpot and Dynamics 365 too.
- The accounts-gone email links to the Matches tab (it opened the Review tab).

## What This Feature Does NOT Cover

- Reading a HubSpot record's association back (a record re-associated to another company by hand is not detected; a
  recreated record is associated again).
- Following a merge to the surviving company or account automatically.
- Investor details from the CRM into CapHive.
- More than 5,000 records checked per sync (oldest synced first), as for Salesforce.

## Behavior Rules

- Read-back runs after won deals / opportunities, in the CRM's own batch sizes: HubSpot 100 ids per batch read,
  Dynamics 365 50 ids per `$filter`, Salesforce 200 per query.
- Numbers compare as numbers: HubSpot answers every value as text ("1000"), Dynamics 365 money as a decimal (1000.0);
  blanks as blank; the rest as text.
- An id that can't be a HubSpot company id (digits) or a Dynamics account id (GUID) is never unmatched on that ground.
- A correction the CRM refuses doesn't fail the sync: Activity says "… not put right: <reason>" and counts the failures.
- Salesforce behaves as before.

## Capabilities

### Modified Capabilities
- `integrations/crm-two-way`: read-back, accounts gone and Resend all apply to HubSpot and Dynamics 365.

## Impact

- No migration, no new setting, alert kind or permission (HubSpot's existing read scopes; Dynamics' existing Read
  privileges). Post-deploy: none.
