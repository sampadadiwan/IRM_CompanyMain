# Post-deploy steps — slack-firm-owned-app

Each firm now creates its own Slack app from Integrations › Slack › **Set up your Slack app**; CapHive keeps no shared
Slack keys. No Slack connections exist yet, so nothing has to move.
Design: `openspec/changes/slack-firm-owned-app/design.md#post-deploy-steps`.

## production

### remove-slack-region-creds — Remove the region's shared Slack keys
In each region: `EDITOR=vi bin/rails credentials:edit --environment <env>` and delete the `integrations.slack` block if
present (keep `integrations.slack.sandbox` only if someone still runs the contract checks). Commit and deploy. Done when
the key is absent and `bin/rails "integrations:live:readiness[slack]"` prints "no region keys: each firm sets up its own
Slack app".

## staging_in

### remove-slack-staging-creds — Remove staging's shared Slack keys
Same as production, for `staging.in` (and `staging.us`). Done when readiness prints "no region keys: each firm sets up
its own Slack app".

### slack-qa — Run the live Slack QA
Run `openspec/changes/slack-firm-owned-app/qa-checklist.md` on the staging build with a test Slack workspace (guide:
`docs/modules/integrations/live_testing/slack.md`) and record the sign-off. The prefilled create-app link and real
Slack signatures can only be checked live. Done when the checklist is signed off.
