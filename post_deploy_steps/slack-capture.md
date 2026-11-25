# Post-deploy steps — slack-capture

Saving from Slack is off on every connection until a company admin switches it on, and nothing reaches the inbound
endpoint until the Slack app is updated, so the deploy itself is safe. Design: `openspec/changes/slack-capture/design.md`.

## production

### inbound-key-backfill — Fill the workspace key on existing connections
```
bin/rails integrations:backfill_inbound_account_key
EXECUTE=1 bin/rails integrations:backfill_inbound_account_key
```
The first line is a dry run listing each connection and its Slack team id; the second writes them. Done when the
dry run reports 0 connections to update.

### slack-app-capture — Update the region's Slack app for saving into CapHive (when Slack is live here)
Follow `docs/modules/integrations/slack_app_manifest.md`: add the scopes `commands`, `users:read`,
`users:read.email`, the `/caphive` command, the "Save to CapHive" message shortcut and the request URL
`https://<region host>/integrations/inbound/slack`; put the app's signing secret in
`integrations.slack.signing_secret`. Then ask firms using Slack to Reconnect (Capture tab shows the banner). Skip with
a reason until Slack is offered in this region.

## staging_in

### qa-checklist — Run the QA checklist
Run `openspec/changes/slack-capture/qa-checklist.md` on the staging build (with a staging Slack app) and record the
sign-off.
