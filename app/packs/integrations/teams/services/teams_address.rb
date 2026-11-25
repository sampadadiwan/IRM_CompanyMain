# What a Teams address must be (openspec/changes/teams-alerts D1, X1–X3): a Workflows trigger address on
# Microsoft's hosts — and, like every address CapHive posts to, HTTPS and public (WebhookAddress).
module TeamsAddress
  HOST_SUFFIXES = %w[.logic.azure.com .api.powerplatform.com .webhook.office.com].freeze
  NOT_TEAMS = "That isn't a Teams Workflows address. In Teams use Workflows › “Post to a channel when a webhook request is received”.".freeze

  module_function

  def check!(url, resolve: true)
    uri = WebhookAddress.parse!(url)
    raise WebhookAddress::Invalid, NOT_TEAMS unless HOST_SUFFIXES.any? { |suffix| uri.host.to_s.downcase.end_with?(suffix) }

    WebhookAddress.resolve!(uri.host, private_message: WebhookAddress::PRIVATE) if resolve
    uri
  end

  # The host and a hint of the path; never the query (it holds the signature)
  def display(url)
    uri = URI.parse(url.to_s)
    "#{uri.host}/…#{uri.path.to_s.split('/').compact_blank.last(2).join('/').then { |p| p.present? ? "/#{p}" : '' }}"
  rescue URI::InvalidURIError
    "—"
  end
end
