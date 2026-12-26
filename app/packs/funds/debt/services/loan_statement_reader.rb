# ⑨ Reads a bank statement, xlsx or csv, into the rows where money came in. Plain values in and out; nothing in a cell is
# run. A cell that can't be read for certain stops the file, naming its row, because a guess would be somebody's money.
# Worked examples H-GA, X-GE — openspec/changes/debt-fund-management/phase9-agents.md#42-loan-receipts-loanreceiptsagent-one-fund-per-run
class LoanStatementReader
  class Unreadable < StandardError; end

  Row = Struct.new(:number, :on, :cents, :narration, :reference, keyword_init: true)

  EXTENSIONS = %w[.xlsx .csv].freeze
  MAX_BYTES = 2.megabytes
  MAX_ROWS = 1_000
  # An xlsx is a zip: a small one can unpack into a huge sheet
  MAX_UNPACKED = 30.megabytes
  # Banks print the account's details above the table
  HEADER_WITHIN = 40
  # What banks call each column, without punctuation. The first name found wins
  COLUMNS = {
    date: ["transaction date", "txn date", "tran date", "date", "posting date", "post date", "value date", "value dt"],
    narration: ["narration", "description", "transaction description", "transaction details", "particulars", "transaction particulars", "details", "transaction remarks", "remarks"],
    credit: ["credit", "credits", "credit amount", "credit amt", "cr amount", "cr amt", "deposit", "deposits", "deposit amount", "deposit amt", "money in", "paid in", "amount received", "receipts"],
    amount: ["amount", "transaction amount", "txn amount"],
    kind: ["type", "cr dr", "dr cr", "credit debit", "debit credit", "transaction type"],
    reference: ["bank reference", "reference", "reference no", "reference number", "ref", "ref no", "ref number", "utr", "utr no", "utr number", "transaction reference", "chq ref no", "chq ref number",
                "cheque ref no", "cheque no", "transaction id", "tran id"]
  }.freeze

  # Type and size, before the file is kept anywhere. @return [String, nil] what is wrong with it
  def self.problem(file)
    return "Choose an .xlsx or .csv file" if file.blank? || !file.respond_to?(:original_filename) || !File.extname(file.original_filename.to_s).downcase.in?(EXTENSIONS)
    return "The file is larger than 2 MB" if file.size > MAX_BYTES

    "The file is empty" unless file.size.positive?
  end

  # @param day_first [Boolean] whether 03/04/2027 is 3 April, as the app writes dates for this person
  # @return [Array<Row>]
  def self.call(path, extension:, day_first: true) = new(day_first).call(path, extension)

  def initialize(day_first)
    @day_first = day_first
  end

  def call(path, extension)
    sheet = extension.to_s.downcase == ".csv" ? csv(path) : xlsx(path)
    header = sheet.first(HEADER_WITHIN).index { |cells| @index = columns(cells) } or raise Unreadable, "No columns for the date, the details and money coming in were found"
    lines = sheet.drop(header + 1)
    raise Unreadable, "The file has more than #{MAX_ROWS.to_fs(:delimited)} rows. Split it and read each part" if lines.count { |cells| cells.any?(&:present?) } > MAX_ROWS

    # Numbered as the file shows them, from 1
    rows = lines.filter_map.with_index(header + 2) { |cells, number| row(cells, number) }
    raise Unreadable, "No money coming in was found in this file" if rows.empty?

    rows
  rescue Zip::Error, Roo::Error, CSV::MalformedCSVError, Nokogiri::XML::SyntaxError, ArgumentError, EncodingError
    raise Unreadable, "The file can't be read. Save it again as .xlsx or .csv"
  end

  private

  def xlsx(path)
    raise Unreadable, "This isn't an Excel file" unless File.binread(path, 4) == "PK\x03\x04".b
    raise Unreadable, "The file is too large to read" if Zip::File.open(path) { |zip| zip.sum(&:size) } > MAX_UNPACKED

    sheet = Roo::Excelx.new(path, file_warning: :ignore).sheet(0)
    last = [sheet.last_row.to_i, MAX_ROWS + (HEADER_WITHIN * 2)].min
    (1..last).map { |n| sheet.row(n) }
  end

  def csv(path)
    text = File.binread(path).delete_prefix("\xEF\xBB\xBF".b).force_encoding(Encoding::UTF_8)
    # Older bank exports aren't UTF-8
    text = text.force_encoding(Encoding::Windows_1252).encode(Encoding::UTF_8, undef: :replace, invalid: :replace) unless text.valid_encoding?
    raise Unreadable, "This isn't a .csv file" if text.include?("\0")

    first = text.lines.first(HEADER_WITHIN).join
    separator = [",", ";", "\t"].max_by { |s| first.count(s) }
    CSV.parse(text, col_sep: separator, liberal_parsing: true)
  end

  # { date: 0, narration: 2, … } when this is the header row
  def columns(cells)
    names = cells.map { |c| c.to_s.downcase.gsub(/\(.*?\)/, " ").gsub(/[^a-z]+/, " ").strip }
    index = COLUMNS.transform_values { |known| (found = known.find { |name| names.include?(name) }) && names.index(found) }
    index if index[:date] && index[:narration] && (index[:credit] || index[:amount])
  end

  def row(cells, number)
    cents = money_in(cells, number)
    # Money going out, or a line with no amount
    return if cents.nil? || !cents.positive?

    raw = cells[@index[:date]]
    # A total under the table has an amount and no date
    return if raw.blank?

    on = date(raw) or raise Unreadable, "Row #{number}: #{raw.to_s.truncate(20)} isn't a date we can read. Write dates as #{I18n.l(Date.new(2027, 3, 31))}"
    Row.new(number:, on:, cents:, narration: cells[@index[:narration]].to_s.squish.first(300), reference: reference(cells))
  end

  def money_in(cells, number)
    return number(cells[@index[:credit]], number) if @index[:credit]

    value = cells[@index[:amount]]
    side = [@index[:kind] && cells[@index[:kind]], value.to_s[/[a-z]+\.?\s*\z/i]].compact.join(" ").downcase
    # One amount column: the file must say which way the money went, by Cr and Dr
    raise Unreadable, "Row #{number}: the file doesn't say if this money came in or went out. Use a file with a Credit column" if value.present? && !side.match?(/\b(cr|credit|c|dr|debit|d)\b/)

    number(value.is_a?(String) ? value.sub(/[a-z]+\.?\s*\z/i, "") : value, number) if side.match?(/\b(cr|credit|c)\b/)
  end

  # Cents, or nil for an empty cell. "24,00,000.00" and "2,400,000.00" are read; "24.000,00" could be two amounts, so isn't
  def number(value, row)
    return (BigDecimal(value.to_s) * 100).round if value.is_a?(Numeric)

    text = value.to_s.gsub(/[₹$€£\s]|\A\s*(?:INR|USD|Rs\.?)/i, "")
    return if text.empty? || text.match?(/\A-+\z/)
    raise Unreadable, "Row #{row}: #{value.to_s.truncate(20)} isn't an amount we can read" unless text.match?(/\A-?(\d+|\d{1,3}(,\d{2,3})*,\d{3})(\.\d+)?\z/)

    (BigDecimal(text.delete(",")) * 100).round
  end

  def date(value)
    return value.to_date if value.respond_to?(:to_date) && !value.is_a?(String)

    # The time of day, if any, is dropped
    parts = value.to_s.strip.match(%r{\A(\d{1,4}|[a-z]{3,9})[/\-. ,]+(\d{1,2}|[a-z]{3,9})[/\-. ,]+(\d{2,4})(?:[ T,].*)?\z}i)&.captures or return
    year, month, day = in_order(parts)
    year = year.to_i
    year += 2000 if year < 100
    month = month.match?(/\D/) ? MONTHS.index(month.first(3).downcase)&.succ : month.to_i
    Date.new(year, month, day.to_i) if month && year.between?(2000, 2100) && Date.valid_date?(year, month, day.to_i)
  end

  def in_order(parts)
    first, second, third = parts
    return parts if first.match?(/\A\d{4}\z/)
    return [third, second, first] if second.match?(/\D/)
    return [third, first, second] if first.match?(/\D/)

    @day_first ? [third, second, first] : [third, first, second]
  end

  # Excel turns a reference of digits into a number; 1182.0 is not what the bank wrote
  def reference(cells)
    value = @index[:reference] && cells[@index[:reference]]
    value = value.to_i if value.is_a?(Float) && value == value.to_i
    # Banks fill an empty reference with zeros or dashes
    value.to_s.strip.first(100).presence unless value.to_s.match?(/\A[0\-\s]*\z/)
  end
end
