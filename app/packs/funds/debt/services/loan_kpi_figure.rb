# ⑤ The borrower's approved KPI for a covenant's test date, offered in the Record result popup. A hint only: it counts
# when a person saves it. Never a figure of another date, which could pass a test it says nothing about.
# Worked example H51 — openspec/changes/debt-fund-management/business-rules.md#5-credit-covenants-and-ratios--phase-4
class LoanKpiFigure
  # value and report when there is one; otherwise message says why the box is empty
  Figure = Struct.new(:value, :report, :message, keyword_init: true)

  # nil when the covenant names no KPI, or this user can't see KPIs (they aren't told one exists)
  def self.for(covenant, test_on:, user:)
    return if covenant.kpi_name.blank? || test_on.nil? || !user.enable_kpis

    new(covenant, test_on, user).call
  end

  def initialize(covenant, test_on, user)
    @covenant = covenant
    @loan = covenant.loan
    @on = test_on
    @user = user
  end

  def call
    found = kpis(reports.where(as_of: @on)).includes(:kpi_report, :investor_kpi_mapping).to_a
    # A month's figure and a quarter's can share a date, and are different figures
    found = found.select { |kpi| kpi.kpi_report.period.to_s.casecmp?(@covenant.kpi_period) } if @covenant.kpi_period.present?
    return none(missing) if found.empty?
    return none("There are #{found.size} approved figures called #{name} for #{I18n.l(@on)} (#{found.map { |k| k.kpi_report.period.presence || 'no period' }.to_sentence}). Choose the KPI period in Edit covenant") if found.many?

    kpi = found.first
    value = reported(kpi)
    return none("The approved KPI #{name} is measured differently from this covenant. Type the figure yourself") if value.nil?

    Figure.new(value: value.round(LoanCovenantLimit::DECIMALS), report: kpi.kpi_report)
  end

  private

  def name = "“#{@covenant.kpi_name}”"

  def none(message) = Figure.new(message:)

  # The firm's own reports of this borrower that the user may see, never a budget
  def reports
    KpiReportPolicy::Scope.new(@user, KpiReport).resolve
                          .where(entity_id: @loan.entity_id, portfolio_company_id: @loan.portfolio_company_id, tag_list: "Actual")
  end

  def kpis(reports) = Kpi.approved.where(kpi_report_id: reports.select(:id), name: @covenant.kpi_name, owner_id: nil)

  # Names an older figure without filling it in
  def missing
    period = " (#{@covenant.kpi_period})" if @covenant.kpi_period.present?
    older = kpis(reports.where(as_of: ...@on)).joins(:kpi_report).maximum("kpi_reports.as_of")
    "No approved KPI called #{name}#{period} for #{I18n.l(@on)}.#{" The latest is for #{I18n.l(older.to_date)}, so it isn’t filled in." if older}"
  end

  # In the covenant's unit, or nil when the KPI is measured in another
  def reported(kpi)
    type = kpi.investor_kpi_mapping&.data_type
    case @covenant.unit
    when "%" then KpiUnit.reported(kpi.value, kpi.investor_kpi_mapping) if type == "percentage"
    # Money is stored in full, in the firm's currency; the covenant is in the loan's
    when "amount" then kpi.value if type == "money" && @loan.currency == @loan.entity.currency
    else KpiUnit.reported(kpi.value, kpi.investor_kpi_mapping) unless type.in?(%w[percentage money])
    end
  end
end
