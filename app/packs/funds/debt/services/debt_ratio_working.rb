# ⑤ Reads the working saved with one loan ratio, for How it's worked out on its page and for the assistant. It shows what
# was used on the day the ratio ran, and works nothing out again.
# Worked examples H61, E53 — openspec/changes/debt-fund-management/business-rules.md#5-credit-covenants-and-ratios--phase-4
class DebtRatioWorking
  # FundRatioWorking.working["kind"] of a loan ratio
  KIND = "definition".freeze
  # What to do about a figure that is missing, shown after its name
  VALUE_FIX = "Add one from its loan page, then compute ratios again.".freeze
  RATE_FIX = "Record it, then compute ratios again.".freeze
  OTHER_FIX = "Check the loan, then compute ratios again.".freeze

  Side = Struct.new(:label, :column, :cents, keyword_init: true)
  # top, bottom — cents, or nil when not known. counted — in the part of the ratio that leaves loans out
  Row = Struct.new(:loan_id, :borrower, :top, :top_counted, :bottom, :bottom_counted, :note, keyword_init: true) do
    def counted? = top_counted && bottom_counted
  end

  # @return [DebtRatioWorking, nil] nil for any other ratio, and for a loan ratio that was uploaded
  def self.for(fund_ratio)
    return unless DebtRatioDefinitions.loan_ratio?(fund_ratio)

    saved = FundRatioWorking.find_by(fund_ratio_id: fund_ratio.id)&.working
    saved = JSON.parse(saved) if saved.is_a?(String)
    new(saved) if saved.is_a?(Hash) && saved["kind"] == KIND
  end

  def initialize(saved)
    @saved = saved
  end

  def key = @saved["key"]
  def version = @saved["definition_version"]
  def currency = @saved["currency"]
  def as_of = Date.iso8601(@saved["as_of"])
  # nil when the ratio has since left the file; the working still stands
  def definition = DebtRatioDefinitions.find(key)

  def top = side("top")
  def bottom = side("bottom")

  # Both parts add up the same figure, so one column of amounts says it all
  def one_figure? = top.column == bottom.column

  # Distribution yield is about the whole fund, and lists no loans
  def by_loan? = top.column.present?

  def rows
    @rows ||= @saved["loans"].map do |loan|
      Row.new(loan_id: loan["loan_id"], borrower: loan["borrower"], top: loan["top"]&.to_d, top_counted: loan["top_counted"],
              bottom: loan["bottom"]&.to_d, bottom_counted: loan["bottom_counted"], note: note(loan["reason"]))
    end
  end

  # Loans with a figure missing: [loan id, "Kaveri Logistics has no value on or before 31/03/2027.", what to do]
  def missing
    @saved["missing"].map do |m|
      what = m["what"]
      fix = if what == "value" then VALUE_FIX
            else what.end_with?("rate") ? RATE_FIX : OTHER_FIX
            end
      [m["loan_id"], "#{m['borrower']} has no #{what} on or before #{I18n.l(as_of)}.", fix]
    end
  end

  private

  def side(name)
    saved = @saved[name]
    Side.new(label: saved["label"], column: DebtRatioDefinitions::FIGURES[saved["figure"]], cents: saved["amount"].to_d)
  end

  # Why the loan counts or doesn't, in words
  def note(reason)
    return if reason.nil?

    days = "#{reason['days']} #{'day'.pluralize(reason['days'])}" if reason["days"]
    case reason["code"]
    when "non_accrual" then "In non-accrual since #{I18n.l(Date.iso8601(reason['on']))}"
    when "late_but_earning" then "#{days} overdue, still earning"
    when "earning" then "Still earning interest"
    when "overdue" then "#{days} overdue"
    when "not_overdue" then "Not overdue"
    when "fixed_rate" then "Fixed rate"
    when "not_settled" then "Not settled yet"
    when "other_borrower" then "Not the largest borrower"
    end
  end
end
