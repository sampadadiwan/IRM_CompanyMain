# ② Reads an uploaded payment list (xlsx: Due on, Interest, Principal, Fees). Every problem is reported with its row,
# and nothing is usable until all are fixed. It only reads: approval saves the payments, as for any terms.
# Worked examples H10, H13, X1, X2 — openspec/changes/debt-fund-management/business-rules.md#1-terms-schedule-and-draws--phase-1
class LoanScheduleImport
  HEADERS = ["Due on", "Interest", "Principal", "Fees"].freeze
  MAX_BYTES = 2.megabytes
  MAX_ROWS = 600
  # Unpacked size: a small file can unpack to something huge
  MAX_UNPACKED = 30.megabytes
  # Problems shown at once; a wrong file could otherwise list hundreds
  MAX_ERRORS = 20

  Result = Struct.new(:lines, :errors, keyword_init: true) do
    def ok? = errors.empty?
  end

  # @param file [ActionDispatch::Http::UploadedFile]
  # @param issue_on [Date] when the loan started
  # @param face_cents [Integer] the loan amount the principal must add up to
  # @param kept [Array<LoanDue>] H13: payments a new list leaves alone, so it only covers what is left after them
  # @param from [Date, nil] the date a new list applies from
  def self.call(file, issue_on:, face_cents:, currency:, kept: [], from: nil) = new(file, issue_on, face_cents, currency, kept, from).call

  def initialize(file, issue_on, face_cents, currency, kept, from)
    @file = file
    @issue_on = issue_on
    # PIK added so far has to be repaid too
    @face_cents = face_cents - kept.sum(&:principal_cents) + kept.sum(&:pik_cents)
    @currency = currency
    @from = from
    # The first new payment's period starts where the last kept one ended
    @start_on = [issue_on, *kept.map(&:due_on)].compact.max
    @errors = []
    @lines = []
  end

  def call
    return failed("Choose an .xlsx file") if @file.blank? || File.extname(@file.original_filename.to_s).downcase != ".xlsx"
    return failed("The file is larger than 2 MB") if @file.size > MAX_BYTES
    # An xlsx is a zip: other files renamed to .xlsx stop here
    return failed("This isn't an Excel file") unless File.binread(@file.path, 4) == "PK\x03\x04".b
    return failed("The file is too large to read") if Zip::File.open(@file.path) { |zip| zip.sum(&:size) } > MAX_UNPACKED
    return failed("Enter the issue date and loan amount first") if @issue_on.nil? || !@face_cents.positive?

    read(Roo::Excelx.new(@file.path).sheet(0))
    totals if @errors.empty?
    Result.new(lines: @errors.empty? ? @lines : [], errors: @errors.first(MAX_ERRORS))
  rescue Zip::Error, Roo::Error, ArgumentError, Nokogiri::XML::SyntaxError
    failed("The file can't be read. Save it again as .xlsx")
  end

  private

  def failed(message) = Result.new(lines: [], errors: [message])

  def read(sheet)
    last = sheet.last_row.to_i
    headers = last.zero? ? [] : sheet.row(1).map { |h| h.to_s.strip.downcase }
    missing = HEADERS.reject { |h| headers.include?(h.downcase) }
    return @errors << "Missing columns: #{missing.join(', ')}" if missing.any?
    return @errors << "The file has no payments" if last < 2
    return @errors << "The file has more than #{MAX_ROWS} rows" if last > MAX_ROWS + 1

    index = HEADERS.index_with { |h| headers.index(h.downcase) }
    previous = @start_on
    (2..last).each do |n|
      cells = sheet.row(n)
      next if cells.compact_blank.empty?

      previous = add(n, HEADERS.map { |h| cells[index[h]] }, previous)
    end
    @errors << "The file has no payments" if @lines.empty? && @errors.empty?
  end

  def add(row, cells, previous)
    due = to_date(cells[0])
    amounts = cells[1..].map { |c| c.blank? ? 0.to_d : LoanTerms.number(c) }
    if due.nil?
      # X2
      @errors << "Row #{row}: #{cells[0].presence || 'an empty date'} isn't a date"
    elsif due <= @issue_on
      @errors << "Row #{row}: #{I18n.l(due)} must be after the issue date, #{I18n.l(@issue_on)}"
    elsif @from && due < @from
      @errors << "Row #{row}: #{I18n.l(due)} is before the date the list applies from, #{I18n.l(@from)}"
    elsif due <= previous
      @errors << "Row #{row}: #{I18n.l(due)} isn't after the row above"
    end
    amounts.each_with_index do |a, i|
      @errors << "Row #{row}: #{HEADERS[i + 1]} must be zero or more" if a.nil? || a.negative?
    end
    return previous if due.nil?

    unless amounts.any?(&:nil?)
      @errors << "Row #{row}: nothing is due" if amounts.sum.zero?
      @lines << { "period_from" => previous.iso8601, "due_on" => due.iso8601, "interest" => amounts[0].to_s("F"),
                  "principal" => amounts[1].to_s("F"), "fees" => amounts[2].to_s("F") }
    end
    due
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

  # X1
  def totals
    principal = @lines.sum { |l| LoanTerms.cents(l["principal"]) }
    return if principal == @face_cents

    @errors << "Principal adds up to #{FundLedgerFormat.money(principal, @currency)}, but #{@from ? 'what is still to be repaid' : 'the loan'} is #{FundLedgerFormat.money(@face_cents, @currency)}"
  end
end
