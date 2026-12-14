# Integrations at Portfolio Scale (copy a mapping, connect links in bulk, CRM read-back): Proposal

> **Audience:** Business team, product, QA, support. **Companions:** [Business rules](business-rules.md) · [Tasks](tasks.md)

## Why

- A fund with twenty portfolio companies on the same chart of accounts maps the same accounts **twenty times**;
  a firm with two ledger funds on one Xero setup maps it twice.
- Connect links go out **one company at a time**, and nothing shows which founders have not connected yet.
- Salesforce puts right CRM edits to CapHive's figures (salesforce-two-way-sync); **HubSpot and Dynamics 365 don't**.

## What Changes

1. **Copy mapping from…** on the Mapping tab (KPI mapping and fund-book mapping): fills this connection's *Not mapped*
   accounts from another connection of the same system in the same firm. Accounts pair by code (by name when either
   has no code); a KPI pairs by its name on this company; a ledger account by its name in this fund; Ignore copies as
   Ignore; a fund's clearing accounts are carried over when this connection has none. Rows already mapped or ignored
   here are never changed. Accounts whose target has no counterpart are listed, not guessed.
2. **Connect links in bulk**: a *Portfolio companies* page per company-owned connector (Xero; QuickBooks, Zoho Books and
   Tally when they ship) — every portfolio company with Connected / Link opened / Link sent / Link expired / Not sent,
   counts that filter, and links sent to the chosen companies at once (≤ 100), each with the founder's email (prefilled
   from the last link or the company's primary email). A new link replaces the earlier one. Reached from the connector's
   card. Founders opening a link is now recorded (`opened_at`).
3. **HubSpot and Dynamics read-back** — moved to its own change, `crm-two-way-read-back`.

## Capabilities

### Modified Capabilities
- `integrations/portfolio-scale`: copy mapping; bulk connect links; CRM read-back for every CRM.

## Impact

- `IntegrationAccountMapping.copy_from!` / `copy_sources`; `IntegrationAccountMappingsController#copy`; route `POST …/account_mappings/copy`;
  partial `integration_connections/_mapping_copy` rendered by both mapping tabs.
- Migration `20261127110000_add_opened_at_to_integration_connect_links`.
- `IntegrationPortfolioLinks`, `IntegrationPortfolioLinksController` (`GET/POST /integrations/portfolio`), policy `send_bulk_links?`.
