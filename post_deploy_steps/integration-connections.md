# Post-deploy steps — integration-connections

Integrations ship dark: the entity permission `enable_integrations` is off for every firm, and Slack shows
"Not set up in this region" until the region has Slack app credentials. Design:
`openspec/changes/integration-connections/design.md#post-deploy-steps`.

## production

### integrations-off-check — Confirm Integrations is off everywhere
```
bin/rails runner 'puts Entity.where_permissions("enable_integrations").count'
```
Read only. Done when it prints 0, or only the firms product has agreed to.

### sweep-cron — Confirm the integrations sweep is scheduled
In Sidekiq › Cron, `IntegrationSweepJob` runs every 5 minutes (`*/5 * * * *`). It requeues lost event deliveries and
moves connections failing for 24 hours to Sync failing. Done when it shows with a recent "Last enqueued".

### slack-app-credentials — Add the region's Slack app credentials (when Slack goes live here)
Add `integrations.slack.client_id`, `integrations.slack.client_secret` and `integrations.slack.signing_secret` to this
region's credentials, from the region's own Slack app (`docs/modules/integrations/slack_app_manifest.md`). Never copy
values between regions. Done when Settings › Integrations shows Slack with a Connect button for a firm with
Integrations on. Skip with a reason until Slack is offered in this region.

## staging_in

### qa-checklist — Run the QA checklist
Run `openspec/changes/integration-connections/qa-checklist.md` on the staging build and record the sign-off.
