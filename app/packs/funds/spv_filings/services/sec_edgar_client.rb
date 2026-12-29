# ⑥ Reads the SEC's public record of one issuer. Two fixed addresses, no key, nothing sent but the CIK and accession
# number and the contact the SEC asks automated readers to name.
# Worked examples X10, X11 — openspec/changes/us-spv-filings/business-rules.md
class SecEdgarClient
  class Error < StandardError
  end

  # The SEC has no such issuer
  class UnknownCik < Error
  end

  # Too many requests: stop asking for now
  class Throttled < Error
  end

  class Unavailable < Error
  end

  # No contact configured on this environment
  class NotConfigured < Error
  end

  SUBMISSIONS_HOST = "https://data.sec.gov".freeze
  ARCHIVES_HOST = "https://www.sec.gov".freeze
  MAX_BYTES = 5.megabytes

  def self.user_agent
    Rails.application.credentials.dig(:sec_edgar, :user_agent).presence
  end

  # @return [Array<Hash>] the issuer's recent filings, newest first: { accession:, form:, filed_on: }
  def submissions(cik)
    body = get("#{SUBMISSIONS_HOST}/submissions/CIK#{digits(cik).rjust(10, '0')}.json", missing: UnknownCik)
    # Parallel arrays: row n is the nth entry of each
    recent = JSON.parse(body).dig("filings", "recent")
    recent["accessionNumber"].zip(recent["form"], recent["filingDate"]).map do |accession, form, filed|
      { accession:, form:, filed_on: Date.iso8601(filed) }
    end
  rescue JSON::ParserError, NoMethodError, TypeError, Date::Error => e
    raise Unavailable, "unreadable submissions (#{e.class})"
  end

  # @return [String] the Form D as filed, in XML
  def primary_doc(cik, accession)
    # Checked again here: it becomes part of an address
    raise ArgumentError, "bad accession number" unless accession.to_s.match?(SpvFiling::ACCESSION)

    get("#{ARCHIVES_HOST}/Archives/edgar/data/#{digits(cik).to_i}/#{accession.delete('-')}/primary_doc.xml", missing: Unavailable)
  end

  private

  def digits(cik)
    raise ArgumentError, "bad CIK" unless cik.to_s.match?(/\A\d{1,10}\z/)

    cik.to_s
  end

  def get(url, missing:)
    agent = self.class.user_agent
    raise NotConfigured, "sec_edgar.user_agent is not set" if agent.nil?

    body = +""
    # Faraday follows no redirects by itself
    response = Faraday.new(request: { open_timeout: 5, timeout: 15, on_data: capped(body) }).get(url, nil, "User-Agent" => agent)
    check(response.status, missing)
    body
  rescue Faraday::Error => e
    raise Unavailable, e.class.name
  end

  # Reads the answer in pieces, so an oversized one is dropped rather than held in memory
  def capped(body)
    proc do |chunk, _size|
      raise Unavailable, "answer too large" if body.bytesize + chunk.bytesize > MAX_BYTES

      body << chunk
    end
  end

  def check(status, missing)
    return if status == 200
    raise missing, "HTTP 404" if status == 404
    raise Throttled, "HTTP #{status}" if status.in?([403, 429])

    raise Unavailable, "HTTP #{status}"
  end
end
