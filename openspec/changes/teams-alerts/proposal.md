# Microsoft Teams Alerts: Proposal

> **Audience:** Business team, product, QA, support. **Companions:** [Design](design.md) · [Business rules](business-rules.md) · [Tasks](tasks.md)

## Why

Many GPs and LPs use Microsoft Teams, not Slack. Today they can only get CapHive's event alerts through a webhook
and their own glue code.

## What Changes

- A **Microsoft Teams** connector on the Integrations page: *Add channel* with a name and the address Teams
  **Workflows** gives ("Post to a channel when a webhook request is received").
- The same events and sentences as Slack (call approved, payment received, distribution approved), posted as an
  **Adaptive Card** with names in bold and an **Open in CapHive** button; investor names only when switched on per channel.
- Retries, Needs reconnecting (a deleted or turned-off workflow), alerts and Activity as for every connector.
- A **simulated Teams channel** and contract checks.

## Capabilities

### New Capabilities
- `integrations/teams`: Teams channels for business events.
