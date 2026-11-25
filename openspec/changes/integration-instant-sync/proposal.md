# Instant Sync (inbound pushes from CRMs): Proposal

> **Audience:** Business team, product, QA, support. **Companions:** [Business rules](business-rules.md) · [Tasks](tasks.md) · Guide: `docs/modules/integrations/instant_sync.md`

## Why

A deal won in the CRM reaches CapHive's review list up to an hour later. Firms closing a round want it at once.

## What Changes

- An **Instant sync** tab on Salesforce, HubSpot and Dynamics 365 connections: Turn on → a push address and a token
  shown once, and the CRM's setup steps; New token; Turn off.
- `POST /integrations/push/:id` (no session): the token in `X-CapHive-Token` or `Authorization: Bearer`. 202 and a fetch
  (Activity "Sync (instant)"); 409 when the connection can't fetch; 401 otherwise (wrong token, off, unknown — all alike).
- **Design D1:** the push is a nudge only — its body is never read; CapHive runs its normal authenticated fetch.
  **D2:** only the token's SHA-256 is kept; shown once through the encrypted one-time reveal. **D3:** one fetch now and at
  most one more a minute later per burst (by the last push time, a running fetch, or a fetch in the last minute).
- Not for Xero: Xero's webhooks are per app, not per customer.

## Capabilities

### New Capabilities
- `integrations/instant-sync`.
