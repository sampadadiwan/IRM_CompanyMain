# Integration Webhook Out (any system, no connector to build): Proposal

> **Audience:** Business team, product, QA, support. Non-technical first.
> **Companion documents:** [Design](design.md) · [Business rules](business-rules.md) · [Tasks](tasks.md)
> **Part 2a** of [`integration-configurability`](../integration-configurability/proposal.md). Builds on
> [`integration-connections`](../integration-connections/proposal.md) (events, retries, health, Activity). The
> inbound half of part 2 (webhook or file in) is a separate change.

> **Planning phase: no code changes.**

---

## Why

- Funds want CapHive's events in systems CapHive will never build a connector for: the fund administrator's
  portal, a bank's treasury tool, DealCloud or Affinity, NetSuite, a data warehouse, an internal Zapier or Make
  flow, a home-grown dashboard.
- Each of those can take a **webhook**: an HTTPS address that accepts a JSON message. Today CapHive can only
  talk to the three systems it has connectors for (Slack, Salesforce, Xero).
- A webhook gives every one of them CapHive's events at once, with the same reliability the named connectors
  have: retries, health, one alert when something breaks, and the Activity log.

## What Changes

- **Add a webhook endpoint** (Integrations › Webhook › Add endpoint): a name and an HTTPS address. CapHive
  generates a **signing secret** and shows it **once**; the fund's developer puts it in their receiver.
- **Choose events** on the connection's Events tab, as for Slack: capital call approved, investor payment
  received in full, distribution approved (and every event added to the catalogue later).
- **Every event is POSTed** to the address as JSON, **signed** with the secret, so the receiver can prove it came
  from CapHive and wasn't changed or replayed.
- **Reliability as for Slack:** a slow or failing receiver is retried with back-off; an address that says
  "stop" (410) or refuses (401/403) moves the connection to Needs reconnecting with one alert to admins.
- **Send test message** posts a `ping`, so the developer can check their receiver.
- **Rotate secret** issues a new secret (shown once); the old one keeps working for 24 hours so the receiver
  can be updated without missing events.
- **Simulated webhook receiver** for demos and QA: it receives, checks the signature and lists what arrived,
  and can be told to fail.

### Key concepts

All examples follow **Alpha Capital**, whose fund administrator, **Northwind Fund Services**, wants to know
the moment a capital call is approved so it can prepare the notices.

| Concept | What it is | Example |
|---|---|---|
| Endpoint | The HTTPS address CapHive posts to | `https://hooks.northwind.example/caphive` |
| Signing secret | A random secret only CapHive and the receiver know, shown once | `whsec_3f9a…c21` (Northwind stores it in their vault) |
| Signature | A code CapHive computes from the secret, the time and the message; the receiver recomputes it and compares | `X-CapHive-Signature: t=1795330200,v1=6b1e…9d` |
| Event | Something that happened in CapHive, from the catalogue | "Capital call approved: Call 3, Alpha Fund I, ₹10 crore, due Dec 15" |
| Delivery | One attempt to post one event; its id is the same on every retry | `dlv_48213` (Northwind ignores a second copy with the same id) |
| Ping | The test message | `{"type": "ping"}` |

## How It Works

### 1. Adding an endpoint (once, by a company admin)

1. Integrations › **Webhook** › **Add endpoint**: name "Northwind notices", address
   `https://hooks.northwind.example/caphive`.
2. CapHive checks the address: it must be HTTPS, have no password in it, and point to the public internet
   (not a private or internal address, so CapHive can never be used to reach its own network).
3. CapHive shows the signing secret **once**: `whsec_3f9a…c21`, with a Copy button. Northwind's developer
   stores it. CapHive keeps it encrypted and never shows it again.
4. On the Events tab, Meera ticks "Capital call approved".
5. **Send test message**: Northwind's receiver gets a `ping` and answers 200; Activity shows "Delivered".

### 2. An event, end to end

```mermaid
sequenceDiagram
    participant C as CapHive (call approved)
    participant J as Delivery job
    participant N as Northwind receiver
    C->>J: event "capital_call.approved" (after the approval commits)
    J->>J: JSON message + signature (secret, time, message)
    J->>N: POST https://hooks.northwind.example/caphive
    N->>N: recompute signature; check time ≤ 5 min; skip if delivery id already seen
    N-->>J: 200
    J->>J: Activity: Delivered
```

Meera approves **Call 3** of Alpha Fund I (₹10 crore, due Dec 15):

```
POST https://hooks.northwind.example/caphive
Content-Type: application/json
X-CapHive-Event: capital_call.approved
X-CapHive-Delivery: dlv_48213
X-CapHive-Signature: t=1795330200,v1=6b1e…9d

{"id":"dlv_48213","type":"capital_call.approved","created":"2026-11-22T10:30:00Z","version":"2026-11",
 "data":{"fund":{"id":12,"name":"Alpha Fund I","currency":"INR"},"subject":"Call 3",
         "url":"https://alpha.caphive.com/capital_calls/881",
         "figures":{"call_amount_cents":"10000000000","due_date":"2026-12-15"}}}
```

| What the receiver answers | What CapHive does | What Meera sees |
|---|---|---|
| 2xx | Done | Activity: Delivered |
| 429, 5xx, no answer within 10 s | Tries again after 1, 2, 5, 10 and 15 minutes (as for Slack), waiting longer if Retry-After asks | Activity: Retrying, then Delivered or Failed |
| 410 (gone), 401, 403 | Stops; connection → Needs reconnecting; one alert | "Northwind notices needs reconnecting" |
| Any other 4xx, or a redirect | This delivery fails; the connection stays healthy | Activity: Failed "The endpoint rejected it (400)" |

No investor data is ever in a message: an event names the call, the fund and the totals, never an LP.

### 3. Rotating the secret

Meera clicks **Rotate secret**: a new secret is shown once. For 24 hours every message carries two signatures
(`v1=<new>,v1=<old>`), so Northwind's receiver keeps accepting messages while they swap secrets. After 24 hours
only the new one is used.

## What This Feature Does NOT Cover

- Receiving data from other systems (part 2b: webhook or file in).
- Choosing which fields go in the message (the payload is CapHive's catalogue payload; mapping is part 1).
- Per-fund filters on what is sent (part 5 of the umbrella).
- New events (part 4 adds commitment and payment events; every new event is available here automatically).

## Validation Rules

- Address: HTTPS only; no user name or password in it; at most 500 characters; must resolve only to public
  internet addresses (checked when saved and again before every delivery).
- Name: required, at most 100 characters.
- The secret is never shown again after creation or rotation, never logged, never in Activity.

## Behavior Rules

- A message is sent only after the business action commits, as for Slack.
- Each delivery's id is stable across retries, so the receiver can drop duplicates.
- Redirects are never followed.
- A connection paused or needing reconnecting sends nothing; events wait as for Slack.

## Resolved Design Decisions

| Question | Decision |
|---|---|
| How is it connected? | A form (name + address), no sign-in |
| How does the receiver trust it? | HMAC-SHA256 signature over the time and the message, with a 5-minute window |
| Secret rotation | New secret at once; the old one also signs for 24 hours |
| Many endpoints? | Yes: one connection per endpoint, each with its own events |

## Capabilities

### New Capabilities
- `integrations/webhook`: posting CapHive's events to an address the firm gives, signed, with retries, health,
  rotation and a simulated receiver.

### Modified Capabilities
- `integrations/showcase`: a "Call approved → webhook" scenario.

## Impact

- A new connector (`webhook`) on the existing connection, event, delivery and Activity tables; no new tables.
- An HTTP client that resolves the address itself and refuses private addresses (no redirects).
- A simulated receiver in the simulator framework.

## FAQ

| Question | Answer |
|---|---|
| What does a developer need to build? | An HTTPS endpoint that checks the signature and answers 200. The setup guide has a 15-line example. |
| What if their server is down for a day? | Retries stop after about half an hour; those deliveries show Failed in Activity and aren't resent. The connection moves to Sync failing after 24 hours of failures, with one alert. Resending failed deliveries is a follow-up (part 4: reconcile and force resend). |
| Can it reach an internal server? | No. Only public internet addresses, checked before every delivery. |
