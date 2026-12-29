# H4 (OWASP review 2026-11) — the host headless Chrome loads a PDF page's assets from.
#
# Chrome is given the page's HTML under an address (ferrum_pdf's display_url), and every relative src="/…" in it loads
# from that address's host. Taken from the request, as the gem does, that host honours X-Forwarded-Host, which nginx passes
# through unchanged, so a signed-in user who asked for their own commitment PDF with
#   X-Forwarded-Host: evil.example
# made Chrome on the app server load and run evil.example's JavaScript. That script could read internal
# addresses (Elasticsearch on the data box, the AWS metadata service) and the result came back inside the PDF.
#
# This keeps the request's host when it is one of ours, so every real case renders exactly as before:
#   - the configured HOST (app.caphive.com)
#   - BASE_DOMAIN or any subdomain of it (a firm's microsite, tenant1.caphive.com)
#   - a firm's own mapped domain (Entity#domain, as WithAuthentication#set_current_entity resolves it)
#   - any host in development and test (Cucumber runs on a random local port)
# Anything else renders against the configured HOST instead.
module WithTrustedPdfHost
  extend ActiveSupport::Concern

  included do
    # Chrome missing, crashed or too slow. A download link is a full page load, so this was a bare 500 page.
    rescue_from Ferrum::Error, with: :pdf_not_made
  end

  private

  # Back to the page the download was on, with a message. The developers still get the error email they got with the 500.
  def pdf_not_made(error)
    Rails.logger.error("[pdf] #{error.class}: #{error.message}")
    ErrorReport.notify(error, source: "#{self.class.name}##{action_name}", entity_id: current_user&.entity_id)
    redirect_back_or_to(root_path, allow_other_host: false, alert: "The PDF could not be made. Please try again in a few minutes.")
  end

  # The page as a PDF, its assets loaded from a host of ours only. Use this, never the gem's `render ferrum_pdf:`, which
  # takes the address from the request unchecked.
  # Scripts are off: this browser is not signed in, so a full app page (fund dashboard) that runs its own would load its
  # frames, be sent to the login page, and print that.
  # Private: a public method on ApplicationController would count as an action of every controller.
  def render_pdf(pdf_options: {}, **rendering)
    content = render_to_string(**rendering.with_defaults(formats: [:html]))

    FerrumPdf.render_pdf(html: content, display_url: trusted_pdf_url, javascript_enabled: false, pdf_options: pdf_options)
  end

  # @return [String] the address Chrome gives the page: the root of a host of ours
  def trusted_pdf_url = "#{request.protocol}#{trusted_pdf_host}/"

  # @return [String] host[:port] for asset URLs: the request's when trusted, else the configured HOST
  def trusted_pdf_host
    return request.host_with_port if Rails.env.local? || pdf_host_trusted?(request.host)

    Rails.logger.warn("[pdf] untrusted host #{request.host.to_s.truncate(100).inspect}; rendering against HOST")
    ENV.fetch("HOST", nil).presence || request.host_with_port
  end

  # @param host [String] the request's host, without port
  def pdf_host_trusted?(host)
    host = host.to_s.downcase
    # ENV values may carry a port ("localhost:3001"); compare host names only
    configured = ENV.fetch("HOST", nil).to_s.split(":").first.to_s.downcase
    base = ENV.fetch("BASE_DOMAIN", nil).to_s.split(":").first.to_s.downcase

    # Our main host, our base domain, or one of its subdomains
    return true if host.present? && host == configured
    return true if base.present? && (host == base || host.end_with?(".#{base}"))

    # A firm's own mapped domain (index_entities_on_domain), the same lookup set_current_entity makes
    Entity.exists?(domain: request.domain)
  end
end
