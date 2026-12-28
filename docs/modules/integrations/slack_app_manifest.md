# Slack app description (manifest), generated per firm

CapHive generates each firm's Slack app description on **Your Slack app** (Integrations › Slack › **Set up your
Slack app**): the **Create app in Slack** link, **Copy description** and **Download (.yaml)** all give the same text.
Nobody pastes this file by hand: it shows the shape, with `<host>` the region's `BASE_URL` and `<token>` the firm's
own address token. Code: `app/packs/integrations/slack/services/slack_app_manifest.rb`.

```yaml
display_information:
  name: CapHive
  description: Fund events in your channels, and save messages to CapHive
features:
  bot_user:
    display_name: CapHive
    always_online: false
  shortcuts:
  - name: Save to CapHive
    type: message
    callback_id: save_to_caphive
    description: Save this message to an investor in CapHive
  slash_commands:
  - command: "/caphive"
    url: https://<host>/integrations/inbound/slack/<token>
    description: Save a note, task or event to CapHive
    usage_hint: 'note <investor>: <text>'
    should_escape: false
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
    request_url: https://<host>/integrations/inbound/slack/<token>
    message_menu_options_url: https://<host>/integrations/inbound/slack/<token>   # the Investor search in Save to CapHive
  org_deploy_enabled: false
  socket_mode_enabled: false
  token_rotation_enabled: false
```

The token stays the same for the life of the firm's app, so the description doesn't change when keys are replaced.
After **Remove app** a new app gets a new token, and the old address answers 404.

## Keys

From the app's **Basic Information** › **App Credentials**, pasted on **Your Slack app**. Stored per firm, encrypted;
never shown again.

| Slack field | Format |
|---|---|
| Client ID | Numbers with a dot, for example `4829301746.7712093384` |
| Client Secret | 32 letters and numbers |
| Signing Secret | 32 letters and numbers |

## What each permission is for

| Scope | Used for |
|---|---|
| `incoming-webhook` | Posting event messages to the channel picked at sign-in |
| `commands` | The `/caphive` command |
| `users:read`, `users:read.email` | Matching the Slack user to a CapHive user by email, and showing names in saved text |

The simulated Slack (Simulators) needs none of this: it is signed with the simulated app's secret, posts to the
address without a token, and only ever reaches simulated connections.
