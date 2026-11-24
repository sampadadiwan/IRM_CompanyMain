# Post-deploy steps — integration-webhook-out

Webhook endpoints need no app registration, credentials or migration: the connector is connectable in every
region as soon as the release is live (Settings › Integrations › Webhook › Add endpoint).
Design: `openspec/changes/integration-webhook-out/design.md`.

## production

### outbound-https — Check the app and Sidekiq hosts can reach the public internet on 443
Deliveries are made by Sidekiq (`IntegrationDeliveryJob`, queue `low`) straight to the fund's address. If the region's
egress is restricted to an allow-list (Slack, Salesforce, Xero hosts), webhook deliveries fail as "CapHive couldn't
reach the endpoint". Done when, on a Sidekiq host, `curl -sS -o /dev/null -w '%{http_code}' -X POST https://httpbin.org/status/200`
prints `200`, or skipped with the reason (open egress). Do **not** open egress to private ranges for this; CapHive
refuses them anyway.

### showcase-prepare-again — Demo firms prepared before the webhook
Demo firms prepared before this release show "Prepare again to add the newer systems" on
Integrations › Simulators › Scenarios. Click **Prepare again** in each to add the simulated webhook receiver.
Done when the "Call approved → webhook" scenario is runnable in each demo firm, or skipped if there are none.

## staging_in

### qa-checklist — Run the QA checklist
Run `openspec/changes/integration-webhook-out/qa-checklist.md` on the staging build (a simulated receiver, and one
real receiver such as a request bin you control) and record the sign-off.
