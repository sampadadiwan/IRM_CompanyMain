# Integration Entitlements: Design

- **D1 Storage.** `entities.enabled_integrations` (bigint, default 0) with `flag :enabled_integrations` (active_flag) in
  `EntityEnabled`, separate from `permissions` as asked. Keys are connector keys; new connectors are appended only.
  Edited by the ActiveFlagField on the admin entity form. `IntegrationProviders.enabled?(entity, provider)`; connectors with
  no flag (test stand-ins) count as enabled.
- **D2 Where it is enforced.** `IntegrationConnection#provider_enabled?` (simulated → always true) is checked by the
  delivery job and pass job (Skipped "<System> not enabled for your firm"), the event publisher (no entry at all), the
  Slack capture finder, the OAuth start and callback, the webhook/Teams form (new, create, reconnect), connect-link
  sending and the founder's link (start and callback → the expired page). The catalogue card, the company page's Xero
  modal and the fund Ledger card show the off state; the health badge says "Not enabled".
- **D3 Ask to enable.** `POST /integration_connections/request_enable?provider=` — company admins of a firm with
  Integrations on, not support signed in as them. Stored on `entity_settings.integration_enable_requests`
  ({ key => { at, by, by_name } }); emailed to `SUPPORT_EMAIL_TO` with reply-to the requester; again only after 7 days.
- **D4 About page.** `IntegrationSystemsController#show`, policy `connections?`; text from `IntegrationAbout` in the
  support-agent `LONG_DESCRIPTION` format, rendered by the same partial (`support_agents/agent_description_content`).
  Linked from each catalogue card's title and info icon, and from the System field on a connection's page.
- **Migration.** `20261127100000_add_enabled_integrations_to_entities`: adds both columns; firms whose `permissions` has
  `enable_integrations` (bit 41) get all 14 bits.
