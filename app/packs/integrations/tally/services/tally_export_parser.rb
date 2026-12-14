# Reads Tally's XML export of a company's books (accounting-connectors ④) into the accounts and per-month totals the
# Mapping tab and the KPI sheet use — the same shape every accounting connector produces.
#
# Input: one or more files written by TallyPrime's Export (Alt+E) in "XML (Data Interchange)" format — Masters (groups
# and ledgers, with each ledger's group and opening balance) and Transactions › Day Book (vouchers). One combined file
# works too. Tally writes UTF-16 with a byte-order mark; UTF-8 is accepted as well.
#
# Rules:
# - A ledger's type is its primary group (Sales Accounts, Indirect Expenses, Bank Accounts …), found by following
#   GROUP masters up to one of Tally's reserved groups.
# - Voucher amounts: Tally writes a debit as a negative AMOUNT and a credit as a positive one. Income ledgers' credits
#   and expense ledgers' debits both come out positive (debit-natured groups are negated), as Xero reports them.
# - Profit and loss ledgers: the month's total of their entries. Balance sheet ledgers (Bank Accounts, Cash-in-Hand …):
#   the month-end balance = opening balance + every entry up to the month end (so the Day Book must start where the
#   books' opening balances are — see docs/modules/integrations/tally_setup.md).
# - Cancelled and optional (memo) vouchers are left out. Accounting allocations inside inventory entries (invoice-mode
#   sales and purchases) count; "ALL…" lists are used when a voucher has them, so an entry is never counted twice.
# - Only closed months count (never the current one); at most the latest 12.
# Streams the files element by element (Nokogiri::XML::Reader), so a large Day Book is never one DOM. A file with a DTD
# or entity declarations is refused (Tally never writes one; it is how XML bombs and external entities arrive).
class TallyExportParser
  class Invalid < IntegrationProvider::Rejected; end

  MAX_MONTHS = 12
  # Tally's reserved primary groups
  PRIMARY_GROUPS = ["Branch / Divisions", "Capital Account", "Current Assets", "Current Liabilities", "Direct Expenses", "Direct Incomes",
                    "Fixed Assets", "Indirect Expenses", "Indirect Incomes", "Investments", "Loans (Liability)", "Misc. Expenses (ASSET)",
                    "Purchase Accounts", "Sales Accounts", "Suspense A/c", "Bank Accounts", "Bank OD A/c", "Cash-in-Hand", "Deposits (Asset)",
                    "Duties & Taxes", "Loans & Advances (Asset)", "Provisions", "Reserves & Surplus", "Secured Loans", "Stock-in-Hand",
                    "Sundry Creditors", "Sundry Debtors", "Unsecured Loans"].freeze
  PROFIT_AND_LOSS_GROUPS = ["Sales Accounts", "Purchase Accounts", "Direct Incomes", "Direct Expenses", "Indirect Incomes", "Indirect Expenses"].freeze
  # Debit-natured groups: their (negative) debits read as positive figures
  DEBIT_GROUPS = ["Purchase Accounts", "Direct Expenses", "Indirect Expenses", "Bank Accounts", "Cash-in-Hand", "Current Assets", "Fixed Assets",
                  "Investments", "Sundry Debtors", "Stock-in-Hand", "Deposits (Asset)", "Loans & Advances (Asset)", "Misc. Expenses (ASSET)"].freeze
  MAX_BYTES = 20.megabytes
  ELEMENTS = %w[GROUP LEDGER VOUCHER].freeze

  Result = Data.define(:company, :accounts, :totals, :months, :ledgers, :vouchers) do
    # What the upload's Activity entry keeps (JSON: dates and amounts as strings). Zero figures are left out (a missing
    # figure reads as 0), so a large chart of accounts with few active ledgers stays small.
    def to_export
      kept = totals.transform_values { |by_month| by_month.reject { |_, amount| amount.zero? }.to_h { |month, amount| [month.iso8601, amount.to_s("F")] } }
      { "company" => company, "accounts" => accounts, "months" => months.map(&:iso8601), "ledgers" => ledgers, "vouchers" => vouchers,
        "totals" => kept.reject { |_, by_month| by_month.empty? } }
    end
  end

  # The stored form back into dates and BigDecimals: [accounts, totals, months]
  def self.from_export(export)
    totals = export.fetch("totals", {}).transform_values { |by_month| by_month.to_h { |month, amount| [Date.iso8601(month), BigDecimal(amount)] } }
    [Array(export["accounts"]), totals, Array(export["months"]).map { |m| Date.iso8601(m) }]
  end

  # @param files [Array<String>] the files' raw bytes
  def initialize(files, today: Time.zone.today)
    @files = files
    @today = today
    @groups = {}
    @ledgers = {}
    @vouchers = []
    @voucher_count = 0
    @company = nil
  end

  # @return [Result]
  def call
    raise Invalid.new("no files", plain: "Choose Tally's export files to upload") if @files.empty?

    @files.each { |bytes| read(utf8(bytes)) }
    raise Invalid.new("no ledgers", plain: "The export has no ledgers. Export Masters from Tally too (see the steps).") if @ledgers.empty?
    raise Invalid.new("no vouchers", plain: "The export has no vouchers. Export the Day Book from Tally too (see the steps).") if @vouchers.empty?

    build
  end

  private

  # Tally writes UTF-16LE with a byte-order mark
  def utf8(bytes)
    raise Invalid.new("too large", plain: "Each file must be under 20 MB") if bytes.bytesize > MAX_BYTES

    raw = bytes.dup.force_encoding(Encoding::BINARY)
    text = if raw.start_with?("\xFF\xFE".b) then raw.byteslice(2..).force_encoding(Encoding::UTF_16LE).encode(Encoding::UTF_8, invalid: :replace, undef: :replace)
           elsif raw.start_with?("\xFE\xFF".b) then raw.byteslice(2..).force_encoding(Encoding::UTF_16BE).encode(Encoding::UTF_8, invalid: :replace, undef: :replace)
           else raw.delete_prefix("\xEF\xBB\xBF".b).force_encoding(Encoding::UTF_8).scrub
           end
    raise Invalid.new("doctype", plain: "That file isn't a Tally XML export") if text.match?(/<!(DOCTYPE|ENTITY)/i)

    # The declaration's encoding no longer applies; Tally's control-character references (&#4;) aren't XML
    text.sub(/\A\s*<\?xml[^>]*\?>/, "").gsub(/&#(x\h+|\d+);/i) do |ref|
      code = %w[x X].include?(ref[2]) ? ref[3..-2].to_i(16) : ref[2..-2].to_i
      code < 32 && [9, 10, 13].exclude?(code) ? "" : ref
    end
  end

  def read(text)
    raise Invalid.new("not tally", plain: "That file isn't a Tally XML export") unless text.lstrip.start_with?("<ENVELOPE")

    reader = Nokogiri::XML::Reader(text, nil, "UTF-8", Nokogiri::XML::ParseOptions::NONET)
    reader.each do |node|
      next unless node.node_type == Nokogiri::XML::Reader::TYPE_ELEMENT

      if node.name == "SVCURRENTCOMPANY" && @company.nil?
        @company = node.inner_xml.then { |v| CGI.unescapeHTML(v.to_s).strip.presence }
      elsif ELEMENTS.include?(node.name) && node.depth.positive?
        element(Nokogiri::XML(node.outer_xml, nil, "UTF-8", Nokogiri::XML::ParseOptions::NONET).root)
      end
    end
  rescue Nokogiri::XML::SyntaxError => e
    raise Invalid.new("xml: #{e.message.truncate(120)}", plain: "That file isn't a Tally XML export (it can't be read as XML)")
  end

  def element(el)
    case el.name
    when "GROUP" then @groups[name_of(el)] = text(el, "PARENT")
    when "LEDGER"
      name = name_of(el)
      @ledgers[name] = { "parent" => text(el, "PARENT"), "opening" => amount(text(el, "OPENINGBALANCE")), "guid" => text(el, "GUID") } if name
    when "VOUCHER" then voucher(el)
    end
  end

  def voucher(el)
    return if yes?(text(el, "ISCANCELLED")) || yes?(text(el, "ISOPTIONAL")) || yes?(text(el, "ISDELETED"))

    date = Date.strptime(text(el, "DATE").to_s, "%Y%m%d")
    entries = el.xpath("./ALLLEDGERENTRIES.LIST").presence || el.xpath("./LEDGERENTRIES.LIST")
    inventory = el.xpath("./ALLINVENTORYENTRIES.LIST").presence || el.xpath("./INVENTORYENTRIES.LIST")
    entries = entries.to_a + inventory.flat_map { |i| i.xpath("./ACCOUNTINGALLOCATIONS.LIST").to_a }
    @voucher_count += 1
    entries.each do |entry|
      ledger = text(entry, "LEDGERNAME")
      @vouchers << [date, ledger, amount(text(entry, "AMOUNT"))] if ledger
    end
  rescue Date::Error
    nil # a voucher without a readable date can't be placed in a month
  end

  def build
    months = closed_months
    accounts = {}
    ids = {}
    (@ledgers.keys | @vouchers.map { |_, ledger, _| ledger }).each do |name|
      info = @ledgers[name] || {}
      type = primary_group(info["parent"])
      id = info["guid"].presence&.first(64) || "ledger:#{Digest::SHA256.hexdigest(name.downcase.squish).first(40)}"
      ids[name] = id
      accounts[id] = { "AccountID" => id, "Code" => nil, "Name" => name.first(150), "Type" => type&.first(30),
                       "Class" => PROFIT_AND_LOSS_GROUPS.include?(type) ? "P&L" : "Balance sheet" }
    end
    totals = {}
    by_ledger = @vouchers.group_by { |_, ledger, _| ledger }
    accounts.each_value do |account|
      name = account["Name"]
      sign = DEBIT_GROUPS.include?(account["Type"]) ? -1 : 1
      entries = by_ledger.fetch(name, [])
      totals[account["AccountID"]] = months.to_h do |month|
        figure = if PROFIT_AND_LOSS_GROUPS.include?(account["Type"])
                   entries.sum(BigDecimal(0)) { |date, _, amt| date.beginning_of_month == month ? amt : 0 }
                 else
                   (@ledgers.dig(name, "opening") || BigDecimal(0)) + entries.sum(BigDecimal(0)) { |date, _, amt| date <= month.end_of_month ? amt : 0 }
                 end
        [month, figure * sign]
      end
    end
    Result.new(company: @company, accounts: accounts.values, totals:, months:, ledgers: @ledgers.size, vouchers: @voucher_count)
  end

  # Months that have vouchers, closed (before the current month), latest first, at most 12
  def closed_months
    current = @today.beginning_of_month
    @vouchers.map { |date, _, _| date.beginning_of_month }.uniq.select { |m| m < current }.sort.reverse.first(MAX_MONTHS)
  end

  # Up the GROUP masters to a reserved group (guarding against loops); an unknown group is kept as it is
  def primary_group(parent)
    seen = Set.new
    group = parent
    group = @groups[group] while group.present? && PRIMARY_GROUPS.exclude?(group) && @groups.key?(group) && seen.add?(group)
    group.presence
  end

  def name_of(el) = (el["NAME"].presence || text(el, "NAME.LIST/NAME") || text(el, "NAME"))&.strip
  def text(el, path) = el.at_xpath("./#{path}")&.text&.strip.presence
  def yes?(value) = value.to_s.casecmp("Yes").zero?

  # "-1180000.00", "1,180.00", "-100.00 USD @ ₹ 83.00/USD = -8300.00" (the base-currency amount after "=")
  def amount(value)
    text = value.to_s.split("=").last.to_s.delete(",").gsub(/[^\d.-]/, "")
    text.match?(/\A-?\d+(\.\d+)?\z/) ? BigDecimal(text) : BigDecimal(0)
  end
end
