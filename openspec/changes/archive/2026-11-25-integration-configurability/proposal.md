# Integration Configurability (many systems, set up not coded): Proposal

> **Audience:** Business team, product, engineering leads. Non-technical first, then a short technical section.
> **Status:** Umbrella proposal. Each part below becomes its own change with its own design, business rules
> and tasks before any code is written.
> **Source:** the design review of 2026-11-21 (`tmp/integrations_design_review_handoff.md`) of
> [`integration-connections`](../integration-connections/proposal.md), [`integration-simulated-systems`](../integration-simulated-systems/proposal.md),
> [`salesforce-connector`](../salesforce-connector/proposal.md), [`slack-capture`](../slack-capture/proposal.md) and
> [`xero-connector`](../xero-connector/proposal.md).

> **Planning phase: no code changes.**

---

## Why

A fund already runs many systems: a fund administrator, banks, a CRM (Salesforce, DealCloud, Affinity), an
accounting system (NetSuite, Xero), a data warehouse. The question asked of the integrations work was:
*can a fund take data in from, and push data out to, the systems it already has, in a way that is
configurable and error-proof?*

- **Error-proof: largely yes.** Every connection has a health state (Connected, Sync failing, Needs
  reconnecting) with one alert per change. Failed sends are retried with back-off, nothing is sent twice,
  nothing pulled is created without a person accepting it, and every send and fetch is in the Activity log.
- **Configurable: not yet.** What exists is three hand-built connectors (Slack, Salesforce, Xero), each
  with fixed data. A new system, a different field, or another event to send each needs a developer.
  - Salesforce needs a CapHive-specific object installed in the client's org. A fund that keeps
    commitments in its own fields can't use it.
  - A Salesforce Account is matched to an investor by exact name only.
  - Only three events are sent (capital call approved, remittance fully paid, distribution approved).
    A new commitment or a partial payment sends nothing.
  - A change someone makes on the other side (an edit in Salesforce) is never put right.
  - A connection sends every event for every fund; it can't be limited to one fund.

## What Changes

Five follow-up changes, in this order. Each one stands on its own and leaves the existing connectors working.

1. **Field mapping per connection** ([`integration-field-mapping`](../integration-field-mapping/proposal.md), proposed 2026-11-22: outbound figures to any object, match keys, inbound fields).
   - An admin chooses which CapHive field goes to which field in the other system, with simple transforms
     (major units or cents, date format, a fixed value).
   - The mapping is checked against the other system's list of fields when it's saved, so a typo is
     caught then and not on the first send.
   - Match keys are configurable: email, a tax id, or an external-id field, as well as name.
   - Salesforce then works with the fund's own objects and fields; the CapHive object becomes one option
     rather than a requirement.
   - Xero's account-to-KPI mapping (xero-connector phase 2) is the first instance of this pattern.
2. **Generic webhook out, then file or webhook in** (out: [`integration-webhook-out`](../integration-webhook-out/proposal.md), proposed 2026-11-22; in: a later change).
   - **Out:** a signed webhook that sends CapHive's events to any URL the fund gives, using the same
     events, retries, health and Activity log as the named connectors.
   - **In:** a signed inbound endpoint and a CSV/SFTP drop for systems that can only export files.
   - Together these cover fund administrators, banks, DealCloud/Affinity, NetSuite and data warehouses
     without a connector each.
3. **Incoming data through the import pipeline** (`integration-inbound-imports`).
   - Today each connector builds CapHive records itself (Salesforce builds commitments in its own code).
   - Instead, pulled rows become rows of the existing import templates (KPIs, investors, commitments,
     remittances, NAV) and go through the same import as an uploaded spreadsheet.
   - Result: one set of checks and one set of error messages for every way data comes in, plus the review
     step that already exists.
4. **Fuller sending, and reconciliation** (`integration-push-coverage`).
   - More events: commitment created and edited, each payment (not only a fully paid remittance),
     distribution payments.
   - A scheduled check that reads back what's in the other system and puts right anything changed there.
   - A **Force resend** on a connection, for when someone has edited the other side by hand.
5. **Filters per connection** (`integration-subscription-filters`).
   - Limit a connection's events to chosen funds (or investors), and allow a connection that belongs to one
     fund rather than the whole firm.

Alongside, as part of the simulator change rather than separately:
- **Simulator realism:** add slow and timed-out answers, malformed answers, page boundaries and partly
  failed batches to the fault kinds; and check each simulator against recorded answers from the real
  system's sandbox, so a simulator can't drift from the system it imitates.

## What Doesn't Change (keep)

The review found these sound; the follow-ups build on them, not around them:
- The four error kinds (access refused, try again later, rejected, skip) and the shared job handling.
- The connection health states, the single-flight fetch claim and the 5-minute sweep that recovers lost work.
- Capturing business events after the database commits, never raising into the business action.
- Sending without duplicates (an external id per record plus a fingerprint of what was sent).
- A person accepts pulled records before anything is created.
- Simulators that sit under the real connector code, so demos and QA run the real paths.

## Already Fixed (from the same review)

Committed in `0ce31b9311` on `feature/integration-connections`, not part of this proposal:

| Defect | Fix |
|---|---|
| Xero would fail every day once connected (its daily fetch isn't built until xero-connector phase 2) | Xero has no daily fetch until phase 2 restores it |
| A connector bug that failed every run never reached Sync failing, so admins weren't alerted | Unexpected failures start the 24-hour failure clock like an outage |
| Accepting a review item already linked to another commitment showed an error page | "This Salesforce Opportunity is already linked to another commitment." |
| A partly failed Salesforce send lost its written/skipped/failed counts | The counts are saved on the failed Activity entry |
| One Xero organisation could be connected to two companies if both finished at the same moment | The duplicate check runs under a lock on the firm |
| The simulation tool couldn't make a Xero connection | It uses a portfolio company |

## Decided

- **Xero figures go through the existing KPI import** (decided 2026-11-21). xero-connector phase 2 builds a
  KPI sheet and an `ImportUpload` instead of a Xero-only writer; corrections use the existing KPI approval.
  This is part 3's first instance, ahead of the rest of part 3.
- **Who sets up a mapping:** a fund admin in the app (a Mapping tab on each connection), decided 2026-11-21.
- **Order:** finish xero-connector (phases 2–3) first; then these parts, starting with part 1, which
  generalises Xero's account mapping rather than replacing it (decided 2026-11-21).

## Open Decisions

None at umbrella level; each part's own change lists its own.

## Impact

- New tables per part (mappings, webhook endpoints, inbound drops, filters); no change to existing tables'
  meaning.
- Existing connections keep working with today's fixed mapping as their default.
- Each part ships behind the existing Integrations switch, with its own simulator support and features.
