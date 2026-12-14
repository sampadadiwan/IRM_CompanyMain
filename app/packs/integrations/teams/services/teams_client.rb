# Posts one message to a Teams Workflows address (openspec/changes/teams-alerts D4): the webhook
# client's network rules (public addresses only, pinned IP, no redirects, timeouts), with Teams's
# answers — 202 Accepted is success; 404 means the workflow was deleted or turned off (Needs reconnecting).
class TeamsClient < WebhookClient
  USER_AGENT = "CapHive-Teams/1.0".freeze
  REFUSED_STATUSES = [401, 403, 404, 410].freeze
end
