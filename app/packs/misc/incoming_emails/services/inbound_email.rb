# frozen_string_literal: true

# One email as SendGrid Inbound Parse posts it: who it is for, who sent it, and whether that is proven.
# Reads only; saves nothing. Design: openspec/changes/smart-email-filing/design.md#-read-the-address
class InboundEmail
  ADDRESS = /[^\s<>,;:"'()\[\]]+@[^\s<>,;:"'()\[\]]+/
  # What Gmail, Apple Mail and Outlook put above the email being forwarded
  FORWARD_MARKER = /-+\s*Forwarded message\s*-+|Begin forwarded message:|-+\s*Original Message\s*-+/i
  FORWARD_SUBJECT = /\A\s*(?:fwd?|fw)\s*:/i

  def initialize(params)
    @params = params
  end

  # Every address it was delivered or written to. A BCC'd address appears only in the envelope (E1)
  def recipients
    @recipients ||= (addresses(Array(envelope["to"]).join(",")) + addresses(field(:to)) + addresses(field(:cc))).uniq
  end

  # The To and CC addresses people typed: what the matching looks at
  def written_to
    @written_to ||= (addresses(field(:to)) + addresses(field(:cc))).uniq
  end

  # The sender's bare address. The LAST <...> is the real one: a display name may itself hold an address
  # ("<ravi@acme.com>" <x@evil.com>). Several addresses and no brackets: not a sender we can name.
  def from_address
    return @from_address if defined?(@from_address)

    raw = field(:from)
    bracketed = raw.scan(/<([^<>]+)>/).flatten.last
    found = addresses(bracketed || raw)
    @from_address = found.one? ? found.first : nil
  end

  # Whether SendGrid's own checks prove the From domain. A pass for some other domain proves nothing:
  # anyone can pass DKIM for their own domain and still write a colleague's address in From (D2).
  # Only SendGrid's fields are read; the raw headers can hold lines the sender wrote.
  # X1 — Error case: From Ravi, DKIM pass for evil.com
  #   openspec/changes/smart-email-filing/business-rules.md#1-receiving-and-matching--phase-1
  def verified_sender?
    from_domain = domain_of(from_address)
    return false if from_domain.blank?

    passed_domains.any? { |passed| aligned?(passed, from_domain) }
  end

  # The original sender of an email a person forwarded, read from the first "From:" line under the marker
  def forwarded_from
    return @forwarded_from if defined?(@forwarded_from)

    @forwarded_from = find_forwarded_from
  end

  # Out-of-office replies and bounces. Narrow on purpose: other automatic mail (a bank's notice, a signing
  # service) can carry the document someone is waiting for, so it is kept.
  # X5 — Error case: an out-of-office reply is ignored
  def automatic?
    headers.match?(/^Auto-Submitted:\s*auto-replied/i) ||
      headers.match?(/^X-Auto(?:reply|respond):\s*\S/i) ||
      headers.match?(/^Precedence:\s*auto_reply/i) ||
      from_address.to_s.start_with?("mailer-daemon@", "postmaster@")
  end

  # The key that makes a repeat delivery harmless (E7). An email without a Message-ID gets a digest of what
  # makes it itself, so SendGrid's retries of it are still recognised.
  def message_id
    # 255: the column it is looked up in
    @message_id ||= headers[/^Message-ID:\s*<([^>]+)>/i, 1].presence&.truncate(255) ||
                    "no-id-#{Digest::SHA256.hexdigest([from_address, subject, headers[/^Date:.*$/i], text].join("\n"))}"
  end

  def subject
    field(:subject)
  end

  # HTML when there is any, as the show page renders it (sanitised there)
  def body
    field(:html).presence || field(:text)
  end

  def file_names
    files.map(&:original_filename)
  end

  def files
    @files ||= @params.keys.select { |key| key.to_s.start_with?("attachment") }
                      .map { |key| @params[key] }.grep(ActionDispatch::Http::UploadedFile)
  end

  attr_reader :params

  def field(name)
    # scrub: a badly encoded email must not raise in the matching below
    @params[name].to_s.dup.force_encoding(Encoding::UTF_8).scrub("")
  end

  private

  def headers
    @headers ||= field(:headers)
  end

  def text
    @text ||= field(:text).presence || html_as_lines
  end

  # Block ends become line breaks, so "From:" starts a line as it does in the text version
  def html_as_lines
    lines = field(:html).gsub(%r{<br\s*/?>|</(?:p|div|tr|li)>}i, "\n")
    CGI.unescapeHTML(ActionController::Base.helpers.strip_tags(lines))
  end

  def find_forwarded_from
    marker = text.match(FORWARD_MARKER)
    # Outlook's own forwards have no marker, only the "Fw:" subject and a From: line
    return nil unless marker || subject.match?(FORWARD_SUBJECT)

    below = marker ? marker.post_match : text
    # "From:" may be quoted ("> From:") or bold ("*From:*")
    line = below[/^[>\s*]*From:[^\n]*/i]
    line && addresses(line.sub(/\A[>\s*]*From:/i, "")).last
  end

  # SendGrid's envelope field: {"to":["acme@…"],"from":"ravi@acme.com"}
  def envelope
    @envelope ||= begin
      parsed = JSON.parse(field(:envelope))
      parsed.is_a?(Hash) ? parsed : {}
    rescue JSON::ParserError
      {}
    end
  end

  # Domains SendGrid says passed: DKIM ("{@acme.com : pass}"), and SPF for the envelope sender
  def passed_domains
    dkim = field(:dkim).downcase.scan(/@([a-z0-9.-]+)"?\s*:\s*"?pass\b/).flatten
    spf = field(:SPF).strip.casecmp?("pass") ? [domain_of(envelope["from"].to_s.downcase)] : []
    (dkim + spf).compact_blank
  end

  # The same domain, or one is a subdomain of the other (mail.acme.com signs for acme.com)
  def aligned?(passed, from_domain)
    passed == from_domain || passed.end_with?(".#{from_domain}") || from_domain.end_with?(".#{passed}")
  end

  def domain_of(address)
    address.to_s.split("@").last.presence if address.to_s.include?("@")
  end

  def addresses(value)
    value.to_s.downcase.scan(ADDRESS).map { |address| address.delete_suffix(".") }.uniq
  end
end
