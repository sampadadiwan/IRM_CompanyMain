# Slack app manifest (one app per region)

Each region has its own Slack app, so its credentials and the URLs Slack calls stay in that region. Create it at
<https://api.slack.com/apps> › **Create New App** › **From an app manifest**, paste the manifest below with
`<host>` set to the region's host (e.g. `app.caphive.com`), then install it to the CapHive development workspace for
testing.

```yaml
display_information:
  name: CapHive
  description: Fund events in your channels, and save messages to CapHive
features:
  bot_user:
    display_name: CapHive
  shortcuts:
    - name: Save to CapHive
      type: message
      callback_id: save_to_caphive
      description: Save this message to an investor in CapHive
  slash_commands:
    - command: /caphive
      url: https://<host>/integrations/inbound/slack
      description: Save a note, task or event to CapHive
      usage_hint: note <investor>: <text>
oauth_config:
  redirect_urls:
    - https://<host>/integrations/oauth/slack/callback
  scopes:
    bot:
      - incoming-webhook
      - commands
      - users:read
      - users:read.email
settings:
  interactivity:
    is_enabled: true
    request_url: https://<host>/integrations/inbound/slack
    message_menu_options_url: https://<host>/integrations/inbound/slack   # the Investor search in Save to CapHive
  org_deploy_enabled: false
  socket_mode_enabled: false
```

## Credentials

From **Basic Information** › **App Credentials**, into the region's Rails credentials:

| Slack field | Credential key |
|---|---|
| Client ID | `integrations.slack.client_id` |
| Client Secret | `integrations.slack.client_secret` |
| Signing Secret | `integrations.slack.signing_secret` |

## What each permission is for

| Scope | Used for |
|---|---|
| `incoming-webhook` | Posting event messages to the channel picked at sign-in |
| `commands` | The `/caphive` command |
| `users:read`, `users:read.email` | Matching the Slack user to a CapHive user by email, and showing names in saved text |

Connections made before the capture scopes existed show "Reconnect Slack to allow saving messages into CapHive" on
their Capture tab; reconnecting grants them. The simulated Slack (Simulators) needs none of this: it is signed with
the simulated app's secret and only ever reaches simulated connections.
