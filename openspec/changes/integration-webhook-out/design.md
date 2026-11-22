# Integration Webhook Out: Design

> **Companions:** [Proposal](proposal.md) · [Business rules](business-rules.md) · [Tasks](tasks.md)

> **Planning phase: no code changes.**

## 1. The idea

A new connector, `webhook`, on the existing foundation: an `IntegrationConnection` (owner: the firm), its
subscribed events, `IntegrationSyncRun` deliveries, `IntegrationDeliveryJob` retries and health. What's new is
how it is connected (a form, not OAuth), how it posts (a client that resolves and pins a public address, signs,
and never follows redirects) and a simulated receiver.

```mermaid
flowchart LR
    F["① Add endpoint form<br/><i>name, address, checks</i>"] --> C["Connection (webhook)<br/><i>credentials: secret(s)<br/>settings: url</i>"]
    C --> E["Events tab (existing)"]
    EV["Business event (existing)"] --> J["IntegrationDeliveryJob (existing)"]
    J --> P["② WebhookProvider#deliver_event<br/><i>envelope, signature</i>"]
    P --> H["③ WebhookClient<br/><i>resolve, refuse private,<br/>pin IP, no redirects</i>"]
    H --> R["Receiver (real)"]
    H -.->|"simulated"| S["④ Simulated receiver<br/><i>checks signature,<br/>lists deliveries, faults</i>"]
    C --> RS["⑤ Rotate secret<br/><i>24 h overlap</i>"]
```

## 2. Design decisions

| # | Decision | Why |
|---|---|---|
| D1 | Connector `webhook`: owner Entity, capabilities `push_events` + test message; several connections per firm, one per address | Same model as Slack; one address per connection keeps health per receiver |
| D2 | Connected by a form (`IntegrationWebhooksController#new/create`), company admin, not while support is signed in as the admin (it creates a credential) | No OAuth on a plain endpoint |
| D3 | Secret `whsec_` + 32 random bytes (base64url), in the connection's encrypted credentials; shown once on the page after create/rotate (a one-time flash token in Redis, 10 minutes), never logged | Receiver verifies; nobody can read it back |
| D4 | Signature header `X-CapHive-Signature: t=<unix>,v1=<hex HMAC-SHA256(secret, "<t>.<raw body>")>`; during rotation a second `v1=` with the previous secret | Common, well-understood scheme; replay window by `t` |
| D5 | Envelope `{id, type, created, version: "2026-11", data: IntegrationEventPayload}`; `id` = `dlv_<run id>`, stable across retries; headers `X-CapHive-Event`, `X-CapHive-Delivery`, `X-CapHive-Attempt` | Idempotent receivers; versioned |
| D6 | Answers: 2xx ok; 410, 401, 403 → Refused (Needs reconnecting); 429, 5xx, timeout, connection errors → Transient (the delivery job's waits, 1–15 min, or Retry-After if longer); 3xx and other 4xx → Rejected | Same taxonomy and retry schedule as Slack |
| D7 | SSRF: the client resolves the host itself, refuses if **any** address is private, loopback, link-local (incl. 169.254.169.254), CGNAT, multicast, unspecified, or IPv6 ULA/link-local/loopback/mapped-private; connects to the checked IP (`Net::HTTP#ipaddr=`) with the hostname kept for SNI and certificate checks; no redirects; open 5 s, read 10 s; body ≤ 256 KB | Blocks DNS rebinding and internal reach |
| D8 | Address rules on save: `https`, no userinfo, ≤ 500 chars, host not an IP literal in a refused range, and resolution check (D7) | Fail early, in plain words |
| D9 | Rotate: new secret in `credentials.secret`, old in `credentials.previous_secret` with `previous_until` = now + 24 h; both sign until then | No missed events during the swap |
| D10 | Simulated receiver: host `hooks.simulated.caphive.test`, path per connection; the mock checks the signature with the stored secret, records each request (event, delivery id, signature valid, body) as a simulated record `Delivery`, honours faults (refused → 410, unavailable → 503, rate_limited → 429 + Retry-After, field_rejected → 400) | Demos and QA without a real receiver |
| D11 | Showcase scenario `call_approved_to_webhook` | Show it end to end |
| D12 | No investor fields (existing payload rule E30) | Privacy |

## 3. Reference

### Security

| Item | How | Test |
|---|---|---|
| SSRF | D7 at save and at every delivery; no redirects | X2, E1, X8 |
| Secrets | encrypted; shown once; never in logs, Activity or the simulator log (masked) | H1, H4 |
| Authorization | company admin; support can't create or rotate | X4, X5 |
| Isolation | connection scope | X9 |
| Payload privacy | no investor data | X10 |

### Files

| Box | File |
|---|---|
| ① | `connections/controllers/integration_webhooks_controller.rb`, views `integration_webhooks/{new,secret}` |
| ② | `webhook/services/webhook_provider.rb`, `webhook_signature.rb` |
| ③ | `webhook/services/webhook_client.rb`, `webhook_address.rb` (checks, resolution) |
| ④ | `webhook/simulator/{schema.yml,seed.yml,webhook_mock_api.rb}` |
| ⑤ | `IntegrationWebhooksController#rotate` |
| showcase | `showcase_call_approved_to_webhook.rb` |
