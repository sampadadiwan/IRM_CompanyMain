# ⑧ The rows a compliance measure adds up for the `loans` and `fund_borrowings` sources of ComplianceDataCatalog. CapHive only
# supplies the figures: the limit, and what it applies to, are in the firm's own pack.
# Amounts are in the fund's currency at the run date's accepted rate. With no rate the check says so, and is never a pass.
# Worked examples H74, H75, E62 — openspec/changes/debt-fund-management/business-rules.md#7-fund-borrowing-and-compliance--phase-6
class LoanComplianceRows
  # Loans with principal still owed, as every loan screen counts it
  def self.loans(fund, as_of) = new(fund, as_of).loans

  # Every draw that wasn't reversed, repaid ones included. A pack that is only about money owed today filters status = open
  def self.borrowings(fund, as_of) = new(fund, as_of).borrowings

  # { draw id => "Draw of ₹2,00,00,000.00 on 01/03/2027 from HDFC Bank" }, so a result names the draw (H75)
  def self.draw_labels(ids)
    FundBorrowing.where(id: ids).includes(:fund_facility).to_h do |draw|
      [draw.id, "Draw of #{FundLedgerFormat.money(draw.amount_cents, draw.currency)} on #{I18n.l(draw.drawn_on)} from #{draw.lender_name}"]
    end
  end

  def self.facility_labels(ids) = FundFacility.where(id: ids).pluck(:id, :lender_name).to_h

  # Does the check's figure read one of these sources, directly or through other measures?
  def self.read_by?(check, version)
    measures = version.measures.index_by { |m| m["key"] }
    waiting = [check["figure"]].flatten.grep(String)
    seen = []
    while (key = waiting.pop)
      next if seen.include?(key) || measures[key].nil?

      seen << key
      return true if ComplianceDataCatalog.figures_only?(measures[key]["source"])

      waiting.concat([measures[key]["expr"]].flatten.grep(String))
    end
    false
  end

  def initialize(fund, as_of)
    @fund = fund
    @as_of = (as_of || Time.zone.today).to_date
  end

  def loans
    owed = Loan.where(entity_id: @fund.entity_id, fund_id: @fund.id).where("loans.outstanding_cents > 0")
    rate = rate_sql("loans.currency", owed.unscope(:order).distinct.pluck(:currency))
    rows = owed.select("loans.*", "loans.outstanding_cents * #{rate} AS outstanding_fund_cents", "loans.overdue_cents * #{rate} AS overdue_fund_cents",
                       "#{active_terms('rating')} AS rating", "#{active_terms('seniority')} AS seniority")
    # Read as a table named loans, so the catalogue's fixed SQL works on it
    Loan.from(rows, :loans)
  end

  def borrowings
    drawn = FundBorrowing.live.where(entity_id: @fund.entity_id, fund_id: @fund.id, drawn_on: ..@as_of).joins(:fund_facility)
    rate = rate_sql("fund_facilities.currency", drawn.distinct.pluck("fund_facilities.currency"))
    rows = drawn.select("fund_borrowings.*", "fund_borrowings.amount_cents * #{rate} AS drawn_fund_cents",
                        "(fund_borrowings.amount_cents - fund_borrowings.repaid_cents) * #{rate} AS outstanding_fund_cents",
                        "fund_borrowings.interest_cents * #{rate} AS interest_fund_cents",
                        "CASE WHEN #{repaid} THEN 'repaid' ELSE 'open' END AS status",
                        # 01/03 to 31/03 is 30 days, as FundBorrowing#days_used (E62)
                        "#{days_between('fund_borrowings.drawn_on', "CASE WHEN #{repaid} THEN fund_borrowings.repaid_on ELSE #{day} END")} AS days_used",
                        "#{days_between('fund_borrowings.drawn_on', day)} AS days_since_drawn")
    FundBorrowing.from(rows, :fund_borrowings)
  end

  private

  def connection = ActiveRecord::Base.connection

  def day = connection.quote(@as_of.iso8601)

  def repaid = "fund_borrowings.repaid_on IS NOT NULL AND fund_borrowings.repaid_on <= #{day}"

  # MySQL in the app, SQLite in the tests (as DealsHelper)
  def days_between(from, to)
    connection.adapter_name.match?(/sqlite/i) ? "(julianday(#{to}) - julianday(#{from}))" : "DATEDIFF(#{to}, #{from})"
  end

  # Rating and seniority belong to the terms in force. A loan without one is counted under its own name: left out, it
  # could turn a breach into a pass. `column` is one of the two words above, never from a request
  def active_terms(column)
    <<~SQL.squish
      COALESCE((SELECT MAX(terms.#{column}) FROM loan_terms_versions terms WHERE terms.entity_id = loans.entity_id
      AND terms.investment_instrument_id = loans.investment_instrument_id AND terms.status = 'active'), 'Not stated')
    SQL
  end

  # "CASE currency WHEN 'USD' THEN 84.0 ELSE 1 END", or 1 when everything is in the fund's currency
  def rate_sql(column, currencies)
    foreign = currencies - [@fund.currency]
    return "1" if foreign.empty?

    "CASE #{column} #{foreign.map { |code| "WHEN #{connection.quote(code)} THEN #{rate(code).to_s('F')}" }.join(' ')} ELSE 1 END"
  end

  def rate(code)
    found = FxRateResolver.lookup(entity_id: @fund.entity_id, from: code, to: @fund.currency, as_of: @as_of, policy: SourcePolicy.for(@fund), store: false)
    # "Could not check — missing: …", as for a limit in another currency
    raise ComplianceMeasureQuery::MissingInput, "#{@fund.currency}/#{code} rate for #{I18n.l(@as_of)}" if found.nil?

    found.rate.to_d
  end
end
