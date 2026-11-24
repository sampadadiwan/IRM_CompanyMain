# Integration Usability (retry, filter, clearer pages): Proposal

> **Audience:** Business team, product, QA, support. **Companions:** [Business rules](business-rules.md) · [Tasks](tasks.md)
> Follows a review of the whole integrations feature after webhook-out, xero-fund-ledger-sync and salesforce-two-way-sync.

## Why

- A delivery that failed (a receiver down for an hour, a Slack outage) is **never sent again**: retries stop after
  about half an hour and the only remedy was to wait for the next event. The webhook FAQ promised a resend.
- Activity mixes hundreds of entries; finding the **failed** ones means paging.
- The connection page shows **"Events subscribed: 0"** for connectors that only fetch (Xero), and repeats the
  organisation name under "Connected to" and "Account".
- On the Integrations page a connection that **needs attention** sits among the healthy ones, and you must open it
  to see why.

## What Changes

- **Retry** on a failed event delivery in Activity, and **Retry all failed (n)** for the last 7 days (≤ 100).
  A retry is a new Activity entry marked "Retry"; for a webhook it keeps the original **delivery id**, so the
  receiver still drops duplicates. Not offered while the connection is paused or needs reconnecting, nor when a
  later entry for the same event already went through.
- **Result filter** on Activity: All, Failed, Delivered/completed, Skipped.
- **Next sync** card instead of "Events subscribed" for connectors that only fetch; "Account" hidden when it says
  the same as "Connected to".
- **Integrations page:** connections needing attention first, with their last error under the health badge.

## Capabilities

### Modified Capabilities
- `integrations/connections`: retry, filter, header cards, ordering.

## Impact

- No migration. Two member routes (`retry_run`, `retry_failed`).
