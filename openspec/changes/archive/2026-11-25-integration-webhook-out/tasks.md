# Tasks

> **Depends on:** `integration-connections` (events, delivery job, health), committed.
>
> **Phase gate:** UI review in a real browser where screens change; Prosopite; the real path on Demo Fund; the
> phase's features green; tell the user to restart web + Sidekiq when a pack folder is added. IDs from
> [business-rules.md](business-rules.md).

## 1. Connector, client, simulated receiver

- [x] 1.1 `webhook` pack: `WebhookProvider` (push events, test message, owner Entity), `WebhookSignature`, `WebhookAddress` (address checks, resolution, refused ranges), `WebhookClient` (pinned IP, no redirects, timeouts, answer → error kinds). (D1, D4–D8)
- [x] 1.2 Simulated receiver: schema (Delivery), `WebhookMockApi` (signature check, records, faults); register provider and mock. (D10)
- [x] 1.3 Write `webhook_deliver.feature` (H2, H3, E1–E3, E5, E6, X6–X8), `simulated_webhook.feature` (H5, E7); security X10.

## 2. Adding endpoints and the secret

- [x] 2.1 `IntegrationWebhooksController` (new, create, rotate) with the one-time secret page; catalogue card "Add endpoint"; policy; security event. (H1, H4, X1–X5, X9)
- [x] 2.2 UI review (real browser); Prosopite; real path on Demo Fund; restart reminder.
- [x] 2.3 Write `webhook_connect.feature`; security X4, X5, X9.

## 3. Showcase, docs, checks

- [x] 3.1 Showcase: Prepare adds a simulated endpoint; scenario `call_approved_to_webhook`. (H6)
- [x] 3.2 `docs/modules/integrations/webhook_receiver.md` (what arrives, verifying the signature, example receiver).
- [x] 3.3 Coverage; Brakeman; `post_deploy_steps/integration-webhook-out.md`; full integrations suite.
- [ ] 3.4 (QA) Staging run of qa-checklist.md.
