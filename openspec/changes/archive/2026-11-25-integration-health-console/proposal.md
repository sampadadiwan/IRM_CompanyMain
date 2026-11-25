# Integrations Health Console (CapHive staff): Proposal

> **Audience:** CapHive support, product, QA. **Companions:** [Business rules](business-rules.md) · [Tasks](tasks.md)

## Why

Support learns that a firm's Salesforce stopped syncing when the firm complains. Each firm's own Integrations page
shows its problems, but nothing shows CapHive staff every firm's problems at once.

## What Changes

- **Integrations health** (profile menu, next to Simulators): every firm's connections that need attention — Needs
  reconnecting, Failing, No success for 2 days (fetching connectors), API limit low (Salesforce allowance under 20%,
  Xero's daily limit under 10%), Not enabled for the firm, Paused over 30 days.
- Counts per issue (each filters the table); toggles to show healthy connections and simulated ones (left out by default).
- **Who:** CapHive staff acting as themselves — super users every firm, support users only the firms they have an enabled
  support mapping for (the Simulators rule). Never while signed in as a client. Read-only; credentials never read.

## Capabilities

### New Capabilities
- `integrations/health`: the cross-firm health page.
