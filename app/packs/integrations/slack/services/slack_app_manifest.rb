# The Slack app description (manifest) a firm creates its own Slack app from (openspec/changes/
# slack-firm-owned-app, design card ①). Slack's requests go to the firm's own capture address; the
# sign-in returns to this region's host. The host is BASE_URL, never the request's Host header (security
# item 15). Built from a Hash and dumped as YAML, so no value can change the document's shape (E3).
# Worked examples H1, E3.
module SlackAppManifest
  CREATE_URL = "https://api.slack.com/apps".freeze

  module_function

  # @return [Hash] Slack's manifest schema, string keys
  def hash_for(slack_app, host: base_url)
    inbound = "#{host}/integrations/inbound/slack/#{slack_app.inbound_token}"
    {
      "display_information" => { "name" => "CapHive", "description" => "Fund events in your channels, and save messages to CapHive" },
      "features" => {
        "bot_user" => { "display_name" => "CapHive", "always_online" => false },
        "shortcuts" => [{ "name" => "Save to CapHive", "type" => "message", "callback_id" => "save_to_caphive",
                          "description" => "Save this message to an investor in CapHive" }],
        "slash_commands" => [{ "command" => "/caphive", "url" => inbound, "description" => "Save a note, task or event to CapHive",
                               "usage_hint" => "note <investor>: <text>", "should_escape" => false }]
      },
      "oauth_config" => { "redirect_urls" => ["#{host}/integrations/oauth/slack/callback"], "scopes" => { "bot" => SlackProvider::SCOPES.dup } },
      "settings" => { "interactivity" => { "is_enabled" => true, "request_url" => inbound, "message_menu_options_url" => inbound },
                      "org_deploy_enabled" => false, "socket_mode_enabled" => false, "token_rotation_enabled" => false }
    }
  end

  # @return [String] the YAML the page shows, copies and downloads, without Ruby's leading "---" line
  def for(slack_app, host: base_url)
    hash_for(slack_app, host:).to_yaml.delete_prefix("---\n")
  end

  # The "Create app in Slack" link: Slack's create-app page with this description prefilled
  def create_link(slack_app, host: base_url)
    "#{CREATE_URL}?#{URI.encode_www_form(new_app: 1, manifest_yaml: self.for(slack_app, host:))}"
  end

  def base_url
    ENV.fetch("BASE_URL", "http://localhost:3000").chomp("/")
  end
end
