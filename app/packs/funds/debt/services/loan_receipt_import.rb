# ③ Reads a file of receipts for a fund's loans, one receipt per row. Every problem is reported with its row, and
# nothing is saved until all are fixed. `call` reads and shows what saving would do; `save` posts the checked rows, all
# or nothing, each as if typed.
# Worked examples H29, X21 — openspec/changes/debt-fund-management/business-rules.md#2-dues-receipts-and-overdue--phase-2
class LoanReceiptImport
  HEADERS = ["Borrower", "Loan", "Received on", "Cash", "Tax withheld", "Bank reference", "Excess"].freeze
  # A file from before a column was added still works without these
  OPTIONAL = ["Loan", "Tax withheld", "Bank reference", "Excess"].freeze
  MAX_BYTES = 2.megabytes
  # Each row can sell part of a holding, so a file is kept to what one request can save
  MAX_ROWS = 200
  MAX_UNPACKED = 30.megabytes
  MAX_ERRORS = 20

  # One line of the file: what to post, and (after checking) what it did
  Row = Struct.new(:number, :loan, :attrs, :plan, keyword_init: true)
  Result = Struct.new(:rows, :errors, keyword_init: true) do
    def ok? = errors.empty?
  end

  # @param loans [ActiveRecord::Relation] the fund's loans this user can see
  def self.call(file, loans:, user:) = new(loans, user).read(file)

  # @param rows [Array<Hash>] as `pack` made them, unchanged since the check
  def self.save(rows, loans:, user:) = new(loans, user).save(rows)

  # Rows a person ticked in the Loan Receipts agent's report, checked exactly as rows of a file are (H-GB)
  # @param rows [Array<Hash>] the report's own: row, loan_id, on, cents, reference
  def self.check(rows, loans:, user:) = new(loans, user).check(rows)

  # Plain values for the signed field that carries the checked rows from the preview to Save
  def self.pack(rows)
    rows.map { |r| { "number" => r.number, "loan_id" => r.loan.id, **r.attrs.stringify_keys, "received_on" => r.attrs[:received_on].iso8601, "cash_cents" => r.attrs[:cash_cents].to_s, "tax_cents" => r.attrs[:tax_cents].to_s } }
  end

  def initialize(loans, user)
    @loans = loans
    @user = user
    @errors = []
    @rows = []
  end

  def read(file)
    problem = file_problem(file)
    return failed(problem) if problem

    parse(Roo::Excelx.new(file.path).sheet(0))
    # Splits every row in order inside a transaction that is rolled back, so the preview is what saving will do
    post(dry: true) if @errors.empty?
    result
  rescue Zip::Error, Roo::Error, ArgumentError, Nokogiri::XML::SyntaxError
    failed("The file can't be read. Save it again as .xlsx")
  end

  def check(rows)
    return failed("Choose at least one row") if rows.empty?
    return failed("Choose up to #{MAX_ROWS} rows at a time") if rows.size > MAX_ROWS

    # One object for each loan, so later rows see what earlier ones did
    loans = @loans.where(id: rows.pluck("loan_id")).includes(:fund).index_by(&:id)
    @references = {}
    rows.sort_by { |r| [r["on"], r["row"]] }.each do |r|
      loan = loans[r["loan_id"]]
      next add_error(r["row"], "the loan is no longer available") if loan.nil?

      repeated(r["row"], loan, r["reference"]) if r["reference"]
      @rows << Row.new(number: r["row"], loan:, attrs: { received_on: Date.iso8601(r["on"]), cash_cents: r["cents"], tax_cents: 0, reference: r["reference"], excess_use: "on_account", client_token: SecureRandom.uuid })
    end
    post(dry: true) if @errors.empty?
    result
  end

  def save(packed)
    loans = @loans.where(id: packed.pluck("loan_id")).includes(:fund).index_by(&:id)
    packed.each do |r|
      loan = loans[r["loan_id"]]
      next @errors << "Row #{r['number']}: the loan is no longer available" if loan.nil?

      attrs = { received_on: Date.iso8601(r["received_on"]), cash_cents: r["cash_cents"].to_d, tax_cents: r["tax_cents"].to_d, reference: r["reference"],
                excess_use: r["excess_use"], client_token: r["client_token"] }
      @rows << Row.new(number: r["number"], loan:, attrs:)
    end
    post(dry: false) if @errors.empty?
    result
  end

  private

  def failed(message) = Result.new(rows: [], errors: [message])

  def result = Result.new(rows: @errors.empty? ? @rows : [], errors: @errors.first(MAX_ERRORS))

  # The same checks as a payment list
  def file_problem(file)
    return "Choose an .xlsx file" if file.blank? || !file.respond_to?(:original_filename) || File.extname(file.original_filename.to_s).downcase != ".xlsx"
    return "The file is larger than 2 MB" if file.size > MAX_BYTES
    # An xlsx is a zip: other files renamed to .xlsx stop here
    return "This isn't an Excel file" unless File.binread(file.path, 4) == "PK\x03\x04".b

    "The file is too large to read" if Zip::File.open(file.path) { |zip| zip.sum(&:size) } > MAX_UNPACKED
  end

  def post(dry:)
    results = LoanReceiptPoster.post_all(@rows.map { |r| [r.loan, r.attrs] }, user: @user, dry:)
    @rows.zip(results).each do |row, done|
      row.plan = done.plan
      done.errors.each { |e| @errors << "Row #{row.number}: #{e}" }
    end
  end

  def parse(sheet)
    last = sheet.last_row.to_i
    headers = last.zero? ? [] : sheet.row(1).map { |h| h.to_s.strip.downcase }
    missing = (HEADERS - OPTIONAL).reject { |h| headers.include?(h.downcase) }
    return @errors << "Missing columns: #{missing.join(', ')}" if missing.any?
    return @errors << "The file has no receipts" if last < 2
    return @errors << "The file has more than #{MAX_ROWS} rows" if last > MAX_ROWS + 1

    index = HEADERS.index_with { |h| headers.index(h.downcase) }
    load_loans
    (2..last).each do |n|
      cells = sheet.row(n)
      add(n, HEADERS.index_with { |h| index[h] && cells[index[h]] }) if cells.compact_blank.any?
    end
    @errors << "The file has no receipts" if @rows.empty? && @errors.empty?
  end

  # One query, whatever the number of rows; and one object per loan, so later rows see what earlier ones did
  def load_loans
    @by_borrower = @loans.includes(:fund).to_a.group_by { |l| key(l.borrower_name) }
    @references = {}
  end

  def key(text) = text.to_s.strip.downcase

  def add(number, cells)
    before = @errors.size
    loan = find_loan(number, cells)
    on = to_date(cells["Received on"])
    @errors << "Row #{number}: #{cells['Received on'].presence || 'an empty date'} isn't a date" if on.nil?
    cash, tax = ["Cash", "Tax withheld"].map { |h| amount(number, h, cells[h]) }
    excess = excess_use(number, cells["Excess"])
    reference = reference_text(cells["Bank reference"])
    repeated(number, loan, reference) if loan && reference
    return if @errors.size > before

    # The token makes a second Save of the same file find the first one's receipts
    @rows << Row.new(number:, loan:, attrs: { received_on: on, cash_cents: cash, tax_cents: tax, reference:, excess_use: excess, client_token: SecureRandom.uuid })
  end

  def find_loan(number, cells)
    borrower = cells["Borrower"].to_s.strip
    name = cells["Loan"].to_s.strip
    return add_error(number, "enter the borrower") if borrower.empty?

    # A closed loan is found too, so the row says it is closed
    found = @by_borrower.fetch(key(borrower), [])
    return add_error(number, "#{borrower} has no loan in this fund") if found.empty?

    current = found.reject { |l| l.status == "closed" }
    found = name.empty? ? (current.presence || found) : found.select { |l| key(l.name) == key(name) }
    return add_error(number, "#{borrower} has no loan called #{name}") if found.empty?
    return add_error(number, "#{borrower} has more than one loan. Fill in the Loan column") if found.many?

    found.first
  end

  def add_error(number, message)
    @errors << "Row #{number}: #{message}"
    nil
  end

  def amount(number, header, value)
    n = value.blank? ? 0.to_d : LoanTerms.number(value)
    return add_error(number, "#{header} must be zero or more") if n.nil? || n.negative?

    (n * 100).round
  end

  # Blank keeps the extra on account, which changes nothing else on the loan
  def excess_use(number, value)
    return "on_account" if value.blank?

    LoanReceipt::EXCESS_USES.key(value.to_s.strip.capitalize) || add_error(number, "Excess must be #{LoanReceipt::EXCESS_USES.values.join(' or ')}")
  end

  # Excel turns a reference of digits into a number; 1182.0 is not what the bank wrote
  def reference_text(value)
    value = value.to_i if value.is_a?(Float) && value == value.to_i
    value.to_s.strip.presence
  end

  # The same reference twice in one file; one already recorded is caught when the row is checked (X21)
  def repeated(number, loan, reference)
    first = @references[[loan.id, reference]] ||= number
    @errors << "Row #{number}: #{reference} is also in row #{first}" if first != number
  end

  # A real date cell, or text in the app's own format for this user, or ISO
  def to_date(value)
    return value.to_date if value.respond_to?(:to_date) && !value.is_a?(String)

    [I18n.t("date.formats.default"), "%Y-%m-%d"].each do |format|
      return Date.strptime(value.to_s.strip, format)
    rescue Date::Error
      next
    end
    nil
  end
end
