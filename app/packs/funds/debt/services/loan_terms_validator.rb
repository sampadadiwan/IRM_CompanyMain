# ② Checks a loan's terms and names every problem in plain words. An empty list means the schedule can be built.
# Worked examples X3, H2–H5, H12 — openspec/changes/debt-fund-management/business-rules.md#1-terms-schedule-and-draws--phase-1
class LoanTermsValidator
  # Longest loan accepted: bounds the schedule (a monthly loan makes 600 payments)
  MAX_YEARS = 50

  # @return [Array<String>] problems, empty when valid
  def self.call(terms) = new(terms).call

  def initialize(terms)
    @t = terms.to_h
    @errors = []
  end

  def call
    dates
    amounts
    interest
    repayment
    others
    @errors
  end

  private

  def dates
    @issue = LoanTerms.date(@t["issue_on"])
    @maturity = LoanTerms.date(@t["maturity_on"])
    @errors << "First lent on is missing or isn't a date" unless @issue
    @errors << "Matures on is missing or isn't a date" unless @maturity
    return unless @issue && @maturity

    # X3
    @errors << "Maturity must be after the issue date" if @maturity <= @issue
    @errors << "A loan can run for at most #{MAX_YEARS} years" if @maturity > @issue >> (12 * MAX_YEARS)
  end

  def amounts
    @face = LoanTerms.number(@t.dig("principal", "face_value"))
    @errors << "Loan amount must be a number more than zero" unless @face&.positive?
    range("Issue price", @t.dig("principal", "issue_price_pct"), 1, 200, "between 1 and 200% of the loan amount")
  end

  def interest
    i = @t["interest"].to_h
    listed("Rate type", i["type"], LoanTerms::RATE_TYPES)
    listed("How often interest is paid", i["frequency"], LoanTerms::FREQUENCIES)
    listed("Interest method", i["method"], LoanTerms::METHODS)
    # An equal instalment is a year's interest ÷ payments a year, which a single period doesn't have
    @errors << "Interest paid at maturity needs a method that counts days, not equal instalments" if i["frequency"] == "at_maturity" && i["method"] == "equal"
    if i["type"] == "floating"
      listed("Benchmark", i["benchmark"], BenchmarkRate::BENCHMARKS)
      required_rate("Spread", i["spread_pct"])
      rate("Floor", i["floor_pct"])
      rate("Cap", i["cap_pct"])
    else
      required_rate("Rate", i["rate_pct"])
      steps(i["steps"])
    end
    rate("PIK rate", i["pik_rate_pct"])
    @errors << "Interest can be charged on what is owed or on the full loan amount" if i["charged_on"].present? && %w[outstanding face].exclude?(i["charged_on"])
  end

  # Step-up rates: each applies from its date
  def steps(rows)
    from = Array(rows).map do |row|
      required_rate("Changed rate", row["rate_pct"])
      rate("Changed PIK rate", row["pik_rate_pct"])
      LoanTerms.date(row["from"])
    end
    return if from.empty?
    return @errors << "Each changed rate needs a date" if from.any?(&:nil?)

    @errors << "Changed rates must be in date order" if from != from.sort.uniq
    outside = @issue && @maturity && from.any? { |d| d <= @issue || d >= @maturity }
    @errors << "Changed rates must start between the issue date and maturity" if outside
    # H45: a period adds PIK at one rate
    pik_from = Array(rows).filter_map { |row| LoanTerms.date(row["from"]) if row["pik_rate_pct"].present? }
    @errors << "The PIK rate can only change on a payment date" if @issue && !pik_from.all? { |d| payment_date?(d) }
  end

  # Counted from the issue date, as LoanScheduleBuilder does
  def payment_date?(day)
    return true if Array(@t.dig("repayment", "dates")).any? { |r| LoanTerms.date(r["on"]) == day } && @t.dig("repayment", "type") == "custom"

    every = LoanTerms::FREQUENCIES[@t.dig("interest", "frequency")] or return false
    months = ((day.year - @issue.year) * 12) + day.month - @issue.month
    (months % every).zero? && @issue >> months == day
  end

  def repayment
    r = @t["repayment"].to_h
    listed("How principal is repaid", r["type"], LoanTerms::REPAYMENTS)
    return unless r["type"] == "custom"

    rows = Array(r["dates"])
    return @errors << "Add at least one repayment date" if rows.empty?

    dates = rows.map { |row| LoanTerms.date(row["on"]) }
    sums = rows.map { |row| LoanTerms.number(row["amount"]) }
    @errors << "Each repayment needs a date" if dates.any?(&:nil?)
    @errors << "Each repayment must be more than zero" unless sums.all? { |a| a&.positive? }
    return if dates.any?(&:nil?) || sums.any?(&:nil?)

    @errors << "Repayment dates must be in order, with no repeats" if dates != dates.sort.uniq
    @errors << "Repayments must fall after the issue date and by maturity" if @issue && @maturity && dates.any? { |d| d <= @issue || d > @maturity }
    return if @face.nil? || sums.sum == @face

    @errors << "Repayments add up to #{plain(sums.sum)}, but the loan is #{plain(@face)}"
  end

  def others
    if (m = @t["moratorium"]).present?
      till = LoanTerms.date(m["until"])
      @errors << "The payment pause needs an end date between the issue date and maturity" unless till && @issue && @maturity && till > @issue && till < @maturity
      @errors << "Choose what happens to interest during the payment pause" unless m["treatment"].in?(%w[waived added])
    end
    rate("Penal rate", @t["penal_rate_pct"])
    range("Days of grace", @t["grace_days"], 0, 90, "between 0 and 90")
    @errors << "Choose what happens when a payment falls on a weekend" if @t["weekend_rule"].present? && %w[keep next_working_day].exclude?(@t["weekend_rule"])
    %w[upfront exit].each { |k| range("#{k.capitalize} fee", @t.dig("fees", k), 0, @face || Float::INFINITY, "between zero and the loan amount") }
    premium
    unknown = Array(@t["recorded_only"]) - LoanTerms::RECORDED_ONLY.keys
    @errors << "Unknown terms: #{unknown.join(', ').truncate(60)}" if unknown.any?
  end

  def premium
    p = @t["redemption_premium"]
    return if p.blank?

    listed("Redemption premium", p["type"], LoanTerms::PREMIUM_TYPES)
    @errors << "Redemption premium must be zero or more" unless LoanTerms.number(p["value"])&.>=(0)
    @errors << "A premium that reaches a yearly return needs a fixed rate" if p["type"] == "irr" && @t.dig("interest", "type") == "floating"
  end

  def listed(label, value, allowed)
    keys = allowed.is_a?(Hash) ? allowed.keys : allowed
    @errors << "#{label} is missing or not one of the choices" unless keys.include?(value)
  end

  def required_rate(label, value)
    value.blank? ? @errors << "#{label} is missing" : rate(label, value)
  end

  def rate(label, value) = range(label, value, 0, 100, "between 0 and 100%")

  # Blank is fine; anything else must be a number in the range
  def range(label, value, min, max, words)
    return if value.blank?

    n = LoanTerms.number(value)
    @errors << "#{label} must be #{words}" unless n&.between?(min, max)
  end

  def plain(number) = ActiveSupport::NumberHelper.number_to_delimited(number.to_i == number ? number.to_i : number.to_s("F"))
end
