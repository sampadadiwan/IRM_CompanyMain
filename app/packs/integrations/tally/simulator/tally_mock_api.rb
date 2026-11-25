# TallyPrime's XML server, mocked in process for simulated Tally connections (accounting-connectors ④). It answers
# TallyClient's "Export Data" requests for "All Masters" and "Day Book" with the XML (Data Interchange) layout Tally's
# own Export writes — ENVELOPE › BODY › IMPORTDATA › REQUESTDATA › TALLYMESSAGE › GROUP / LEDGER / VOUCHER — built from
# the simulator's records. Each month's amount becomes one Journal voucher against "Suspense A/c"; a bank ledger's
# amount is its month-end balance (its opening balance and monthly movements are derived from it). Errors are Tally's
# LINEERROR answers.
class TallyMockApi
  HOST = URI.parse(TallyClient::SIMULATED_URL).host
  HOSTS = [HOST].freeze
  CONTRA = "Suspense A/c".freeze
  BALANCE_GROUPS = ["Bank Accounts", "Cash-in-Hand"].freeze

  def hosts = HOSTS

  def call(env)
    request = Rack::Request.new(env)
    @connection = env["integrations.connection"]
    fault = IntegrationSimulatorFault.consume!(@connection)
    if fault
      env["integrations.fault"] = fault["kind"]
      return fault_response(fault)
    end
    return [404, { "Content-Type" => "text/plain" }, ["Unknown Request, cannot be processed"]] unless request.request_method == "POST" && request.path == "/"

    export(request.body.read.to_s)
  end

  private

  def export(body)
    doc = Nokogiri::XML(body, nil, "UTF-8", Nokogiri::XML::ParseOptions::NONET)
    report = doc.at_xpath("//HEADER/ID")&.text.to_s
    vars = doc.xpath("//STATICVARIABLES/*").to_h { |n| [n.name, n.text] }
    return line_error("Could not find Company '#{vars['SVCURRENTCOMPANY']}'") unless vars["SVCURRENTCOMPANY"].to_s == company_name

    case report
    when "All Masters" then envelope("All Masters", masters)
    when "Day Book" then day_book(vars)
    else line_error("Could not find Report '#{report}'!")
    end
  end

  def day_book(vars)
    from = Date.strptime(vars["SVFROMDATE"].to_s, "%Y%m%d")
    to = Date.strptime(vars["SVTODATE"].to_s, "%Y%m%d")
    envelope("Vouchers", vouchers.select { |date, _| date.between?(from, to) }.map(&:last).join)
  rescue Date::Error
    line_error("Invalid date")
  end

  def masters
    groups = store.of_type("Group").order(:id).map do |g|
      message(%(<GROUP NAME="#{xml(g.fields['Name'])}" RESERVEDNAME=""><GUID>#{g.external_id}</GUID><PARENT>#{xml(g.fields['Parent'])}</PARENT>) +
              %(<ISSUBLEDGER>No</ISSUBLEDGER><LANGUAGENAME.LIST><NAME.LIST TYPE="String"><NAME>#{xml(g.fields['Name'])}</NAME></NAME.LIST></LANGUAGENAME.LIST></GROUP>))
    end
    ledgers = ledger_records.map do |l|
      message(%(<LEDGER NAME="#{xml(l.fields['Name'])}" RESERVEDNAME=""><GUID>#{l.external_id}</GUID><PARENT>#{xml(l.fields['Parent'])}</PARENT>) +
              %(<OPENINGBALANCE>#{money(opening(l))}</OPENINGBALANCE><ISBILLWISEON>No</ISBILLWISEON>) +
              %(<LANGUAGENAME.LIST><NAME.LIST TYPE="String"><NAME>#{xml(l.fields['Name'])}</NAME></NAME.LIST></LANGUAGENAME.LIST></LEDGER>))
    end
    (groups + ledgers).join
  end

  # [[date, xml]] — one Journal voucher per ledger and month (a bank's: its movement), dated the month's last day
  def vouchers
    number = 0
    ledger_records.flat_map do |ledger|
      next [] if ledger.fields["Name"] == CONTRA

      months = amounts_of(ledger)
      months.each_with_index.filter_map do |(month, amount), i|
        figure = if balance?(ledger)
                   amount - (i.zero? ? amount : months[i - 1].last)
                 else
                   amount
                 end
        next if figure.zero?

        number += 1
        date = month.end_of_month
        # Credit-natured (income) ledgers are credited; others debited (Tally: a debit is a negative AMOUNT)
        own = income?(ledger) ? figure : -figure
        [date, message(voucher_xml(date, number, ledger.fields["Name"], own))]
      end
    end.sort_by(&:first)
  end

  def voucher_xml(date, number, ledger, own)
    guid = Digest::UUID.uuid_v5(Digest::UUID::OID_NAMESPACE, "tally-#{@connection.id}-#{ledger}-#{date}")
    narration = xml("#{ledger} for #{date.strftime('%b %Y')}")
    [%(<VOUCHER REMOTEID="#{guid}" VCHTYPE="Journal" ACTION="Create" OBJVIEW="Accounting Voucher View">),
     "<DATE>#{date.strftime('%Y%m%d')}</DATE><GUID>#{guid}</GUID><NARRATION>#{narration}</NARRATION>",
     "<VOUCHERTYPENAME>Journal</VOUCHERTYPENAME><VOUCHERNUMBER>#{number}</VOUCHERNUMBER><ISCANCELLED>No</ISCANCELLED><ISOPTIONAL>No</ISOPTIONAL>",
     entry(ledger, own), entry(CONTRA, -own), "</VOUCHER>"].join
  end

  def entry(ledger, amount)
    "<ALLLEDGERENTRIES.LIST><LEDGERNAME>#{xml(ledger)}</LEDGERNAME><ISDEEMEDPOSITIVE>#{amount.negative? ? 'Yes' : 'No'}</ISDEEMEDPOSITIVE>" \
      "<AMOUNT>#{money(amount)}</AMOUNT></ALLLEDGERENTRIES.LIST>"
  end

  # A bank's opening balance is its first month's balance, so that month moves nothing (debit: negative)
  def opening(ledger)
    return BigDecimal(0) unless balance?(ledger)

    -(amounts_of(ledger).first&.last || BigDecimal(0))
  end

  def amounts_of(ledger)
    by_ledger.fetch(ledger.fields["Name"], []).sort_by(&:first)
  end

  def by_ledger
    @by_ledger ||= store.of_type("MonthlyAmount").to_a.each_with_object({}) do |row, out|
      (out[row.fields["Ledger"]] ||= []) << [Date.strptime(row.fields["Month"].to_s, "%Y-%m"), BigDecimal(row.fields["Amount"].to_s)]
    rescue Date::Error
      next
    end
  end

  def ledger_records = @ledger_records ||= store.of_type("Ledger").order(:id).to_a
  def groups_map = @groups_map ||= store.of_type("Group").to_a.to_h { |g| [g.fields["Name"], g.fields["Parent"]] }

  def primary(ledger)
    group = ledger.fields["Parent"]
    seen = Set.new
    group = groups_map[group] while groups_map.key?(group) && seen.add?(group)
    group
  end

  def balance?(ledger) = BALANCE_GROUPS.include?(primary(ledger))
  def income?(ledger) = ["Sales Accounts", "Direct Incomes", "Indirect Incomes"].include?(primary(ledger))

  def company_name = store.of_type("Company").first&.fields&.dig("Name").to_s

  def envelope(report, messages)
    xml_body = ["<ENVELOPE><HEADER><TALLYREQUEST>Import Data</TALLYREQUEST></HEADER><BODY><IMPORTDATA><REQUESTDESC>",
                "<REPORTNAME>#{report}</REPORTNAME><STATICVARIABLES><SVCURRENTCOMPANY>#{xml(company_name)}</SVCURRENTCOMPANY></STATICVARIABLES>",
                "</REQUESTDESC><REQUESTDATA>#{messages}</REQUESTDATA></IMPORTDATA></BODY></ENVELOPE>"].join
    [200, { "Content-Type" => "text/xml; charset=utf-8" }, [xml_body]]
  end

  def message(inner) = %(<TALLYMESSAGE xmlns:UDF="TallyUDF">#{inner}</TALLYMESSAGE>)

  def line_error(text)
    [200, { "Content-Type" => "text/xml; charset=utf-8" },
     ["<ENVELOPE><HEADER><VERSION>1</VERSION><STATUS>0</STATUS></HEADER><BODY><DATA><LINEERROR>#{xml(text)}</LINEERROR></DATA></BODY></ENVELOPE>"]]
  end

  def fault_response(fault)
    case fault["kind"]
    when "unavailable", "rate_limited", "refused" then [503, { "Content-Type" => "text/plain" }, ["TallyPrime is not running"]]
    else line_error("#{fault['field'].presence || 'Amount'}: Value is invalid")
    end
  end

  def store = @connection.integration_simulated_records.live
  def money(value) = format("%.2f", value)
  def xml(value) = CGI.escapeHTML(value.to_s)
end
