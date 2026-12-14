# Thin client for TallyPrime's XML server (accounting-connectors ④): an "Export Data" request for a report of the
# open company, answered with the same XML (Data Interchange) a Tally user's Export writes. TallyPrime serves it only on
# the user's own machine (port 9000), never on the internet, so CapHive talks to it only through the simulator — to
# produce the sample export — and refuses any other address. A future on-premises bridge would reuse this client.
class TallyClient
  SIMULATED_URL = "http://tally.simulated.caphive.test:9000/".freeze

  def initialize(http:, url: SIMULATED_URL)
    raise ArgumentError, "CapHive only talks to the simulated Tally" unless url == SIMULATED_URL

    @http = http
    @url = url
  end

  # Groups and ledgers (each ledger's group and opening balance)
  def export_masters(company:) = export("All Masters", company:)

  # Every voucher dated from..to
  def export_day_book(company:, from:, to:) = export("Day Book", company:, from:, to:)

  private

  def export(report, company:, from: nil, to: nil)
    vars = { "SVEXPORTFORMAT" => "$$SysName:XML", "SVCURRENTCOMPANY" => company.to_s }
    vars["SVFROMDATE"] = from.strftime("%Y%m%d") if from
    vars["SVTODATE"] = to.strftime("%Y%m%d") if to
    body = "<ENVELOPE><HEADER><VERSION>1</VERSION><TALLYREQUEST>Export</TALLYREQUEST><TYPE>Data</TYPE><ID>#{xml(report)}</ID></HEADER>" \
           "<BODY><DESC><STATICVARIABLES>#{vars.map { |k, v| "<#{k}>#{xml(v)}</#{k}>" }.join}</STATICVARIABLES></DESC></BODY></ENVELOPE>"
    response = @http.post(@url, body, "Content-Type" => "text/xml; charset=utf-8") do |req|
      req.options.open_timeout = 5
      req.options.timeout = 60
    end
    raise IntegrationProvider::Transient, "HTTP #{response.status}" unless response.status == 200

    text = response.body.to_s
    error = text[%r{<LINEERROR>(.*?)</LINEERROR>}m, 1]
    raise IntegrationProvider::Rejected.new("Tally: #{error.truncate(200)}", plain: "Tally refused it: #{CGI.unescapeHTML(error).truncate(200)}") if error

    text
  rescue Faraday::Error => e
    raise IntegrationProvider::Transient, e.class.name
  end

  def xml(value) = CGI.escapeHTML(value.to_s)
end
