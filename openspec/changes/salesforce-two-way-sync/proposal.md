# Salesforce Two-Way Sync (keep both sides honest): Proposal

> **Audience:** Business team, product, QA, support. **Companions:** [Design](design.md) · [Business rules](business-rules.md) · [Tasks](tasks.md)
> Builds on [`salesforce-connector`](../salesforce-connector/proposal.md) and [`integration-field-mapping`](../integration-field-mapping/proposal.md).
> Part of [`integration-configurability`](../integration-configurability/proposal.md) part 4 (reconcile and force resend).

## Why

- CapHive already sends LP figures to Salesforce and brings won opportunities back. But once a figure is in
  Salesforce, **someone can edit or delete it** there and CapHive never notices: the CRM drifts from the fund's books.
- A matched **Account deleted or merged** in Salesforce makes every later send for that investor fail, with no
  explanation to the fund team.
- After someone fixes data by hand, the only way to send everything again is to wait for each figure to change.

## What Changes

- **Who owns what** is explicit: CapHive owns the **figures** it sends (committed, called, paid, unfunded,
  distributed, link); Salesforce owns its **Accounts** and opportunities.
- **Read back every sync:** each hourly sync reads back the records CapHive wrote. A figure someone **edited** in
  Salesforce, or a record someone **deleted**, is **put right** by sending CapHive's figure again. Activity says
  "2 edited, 1 deleted in Salesforce, put right (Paid__c)".
- A switch **Put right edits made in Salesforce** (on by default) on the connection; off, edits are only counted.
- **Accounts gone:** a matched Account that no longer exists (deleted or merged) is **unmatched**, the admins get
  **one alert**, and figures for that investor stop failing until it is matched again.
- **Resend all figures** (Actions, with a confirmation): every record again, even unchanged ones.

## What This Feature Does NOT Cover

- Investor details from Salesforce Accounts into CapHive (addresses, contacts): a later change, with a review step.
- Following a merge to the surviving Account automatically (needs Salesforce's deleted-records API).
- HubSpot and Dynamics: they adopt the same read-back when their connectors land (`read_back?`) — done in
  [`crm-two-way-read-back`](../crm-two-way-read-back/proposal.md), which also moved the read-back to
  `IntegrationCrmReadBack`.

## Behavior Rules

- Read-back runs after won opportunities, in batches of 200 Ids per query, up to 5,000 records a sync (oldest
  synced first).
- Numbers compare as numbers (1000 = 1000.0); blanks as blank.
- An unmatched investor's records are left in Salesforce as they were; nothing is deleted there.

## Capabilities

### Modified Capabilities
- `integrations/salesforce`: read-back and correction, Accounts gone, Resend all.

## Impact

- No migration. One alert kind (`accounts_gone`) and its email; one setting (`correct_edits`).
