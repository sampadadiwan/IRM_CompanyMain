# Microsoft Teams Alerts: Design

- **D1 Connected by a form.** Office 365 connectors (incoming webhooks) are retired; the supported way is a Teams
  Workflows trigger, which gives an HTTPS address. No app registration, so it works in every region. The form is the
  webhook form (`IntegrationWebhooksController`, `provider=teams`). The address must be on `*.logic.azure.com`,
  `*.api.powerplatform.com` or `*.webhook.office.com` and pass the webhook address rules (HTTPS, public, no user info).
- **D2 The address is the credential.** It carries a `sig` query parameter, so it is stored in the encrypted credentials;
  settings keep only a display form (host and the last path segments). `sig` is masked in the simulator's API log.
- **D3 Adaptive Card 1.4.** One `RichTextBlock` of `TextRun`s built from Slack's sentence parts (`SlackMessageBuilder`),
  bold names as `weight: Bolder` — never markdown, so names can't add links (as Slack E31). `fallbackText` is the sentence.
- **D4 Network.** `TeamsClient < WebhookClient`: pinned IP, no redirects, timeouts. 2xx (Teams answers 202) is success;
  401/403/404/410 → Needs reconnecting (404 = the workflow was deleted or turned off); 429/5xx retried with Retry-After.
- **D5 Simulator.** `TeamsMockApi` on `teams.simulated.caphive.test`: 202 for an Adaptive Card message, 400 otherwise,
  404 for any other address; each card becomes a Message (text with **bold**). Faults: refused → 404, unavailable → 502,
  rate_limited → 429.
- Provider flags added for form connectors: `signs_messages?` (webhook only — the secret page and Rotate), `form_text`,
  `check_url!`, `check_address!` (Reconnect), `display_address`.
