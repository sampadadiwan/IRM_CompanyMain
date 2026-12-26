# ② Reads terms back in plain sentences, so whoever approves sees what was agreed without decoding fields.
class LoanTermsDescriber
  def self.call(terms, currency:) = new(terms, currency).call

  def initialize(terms, currency)
    @t = terms.to_h
    @i = @t["interest"].to_h
    @currency = currency
  end

  # @return [Array<String>] only sentences whose facts are filled in
  def call
    [lent, interest, steps, pik, pause, repaid, fees, premium, late, recorded].compact
  end

  private

  def lent
    return unless (amount = LoanTerms.number(@t.dig("principal", "face_value")))

    price = LoanTerms.number(@t.dig("principal", "issue_price_pct"))
    at = " at #{pct(price)} of its face value" if price && price != 100
    dates = " from #{day(@t['issue_on'])} to #{day(@t['maturity_on'])}" if @t["issue_on"] && @t["maturity_on"]
    "The fund lends up to #{money(amount)}#{at}#{dates}."
  end

  def interest
    often = LoanTerms::FREQUENCY_LABELS[@i["frequency"]]&.downcase
    on = " on the full loan amount" if @i["charged_on"] == "face"
    if @i["type"] == "floating" && @i["benchmark"] && @i["spread_pct"] && often
      limits = [@i["floor_pct"] && "#{@i['benchmark']} counted as at least #{pct(@i['floor_pct'])}", @i["cap_pct"] && "never more than #{pct(@i['cap_pct'])} in all"].compact
      "Interest is #{@i['benchmark']} plus #{pct(@i['spread_pct'])} a year#{on}, paid #{often}#{", #{limits.join(' and ')}" if limits.any?}."
    elsif @i["rate_pct"] && often
      "Interest is #{pct(@i['rate_pct'])} a year#{on}, paid #{often}."
    end
  end

  def steps
    rows = Array(@i["steps"])
    "The rate becomes #{rows.map { |r| "#{pct(r['rate_pct'])}#{" (and PIK #{pct(r['pik_rate_pct'])})" if r['pik_rate_pct'].present?} from #{day(r['from'])}" }.to_sentence}." if rows.any?
  end

  def pik = @i["pik_rate_pct"] && "Another #{pct(@i['pik_rate_pct'])} a year is added to the loan instead of being paid (PIK)."

  def pause
    return if (m = @t["moratorium"]).blank?

    "Nothing is due until #{day(m['until'])}; interest for that time is #{m['treatment'] == 'added' ? 'added to the loan' : 'waived'}."
  end

  def repaid
    case @t.dig("repayment", "type")
    when "bullet" then "The whole loan is repaid at maturity."
    when "equal" then "The loan is repaid in equal parts, with each interest payment."
    when "custom"
      rows = Array(@t.dig("repayment", "dates")).select { |r| LoanTerms.number(r["amount"]) && LoanTerms.date(r["on"]) }
      "The loan is repaid as #{rows.map { |r| "#{money(LoanTerms.number(r['amount']) || 0)} on #{day(r['on'])}" }.to_sentence}." if rows.any?
    end
  end

  def fees
    parts = [["upfront", "at the start"], ["exit", "at the end"]].filter_map { |k, w| (v = LoanTerms.number(@t.dig("fees", k))) && "#{money(v)} #{w}" }
    "Fees: #{parts.to_sentence}." if parts.any?
  end

  def premium
    return unless (p = @t["redemption_premium"]).present? && p["value"]

    case p["type"]
    when "amount" then "The borrower also pays #{money(LoanTerms.number(p['value']) || 0)} at the end."
    when "pct" then "The borrower also pays #{pct(p['value'])} of the loan at the end."
    when "irr" then "At the end the borrower also pays whatever brings the return to #{pct(p['value'])} a year."
    end
  end

  def late
    parts = [@t["penal_rate_pct"] && "Late amounts can be charged #{pct(@t['penal_rate_pct'])} a year",
             @t["grace_days"].to_i.positive? && "a late payment asks for attention after #{@t['grace_days']} days"].select(&:itself)
    "#{parts.join('; ').upcase_first}." if parts.any?
  end

  def recorded
    kinds = Array(@t["recorded_only"]).filter_map { |k| LoanTerms::RECORDED_ONLY[k]&.downcase_first }
    "Recorded but not calculated: #{kinds.to_sentence}." if kinds.any?
  end

  def money(amount) = FundLedgerFormat.money(amount * 100, @currency)

  def pct(value)
    n = LoanTerms.number(value)
    n ? "#{n.to_s('F').sub(/\.?0+\z/, '')}%" : "?"
  end

  def day(value) = (d = LoanTerms.date(value)) ? I18n.l(d) : "?"
end
