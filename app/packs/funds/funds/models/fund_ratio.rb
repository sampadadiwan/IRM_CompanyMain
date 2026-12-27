# See docs/modules/funds/fund_ratios/fund_ratio_run.md for the computation_context design and
# how fund_id relates to cross-fund / cross-portfolio runs.
class FundRatio < ApplicationRecord
  include WithValidationRules

  include Trackable.new
  include ForInvestor

  has_many :documents, as: :owner, dependent: :destroy
  # FP-G1 / D-FP1: the working this ratio was computed from (FundRatiosJob writes it; none on older rows). No `dependent:`
  # (review finding 6): the model is acts_as_paranoid, so a soft delete must keep the working, and `dependent: :delete`
  # would load the JSON per ratio. A hard delete is cleared by the MySQL foreign key (on_delete: :cascade); the job deletes
  # the workings of the rows it removes itself (SQLite does not enforce the key).
  has_one :fund_ratio_working

  belongs_to :entity
  # fund_id is nil for cross-fund and cross-portfolio rows — those are linked via
  # computation_context instead. Single-fund rows (FundRatiosJob) always have fund_id set.
  belongs_to :fund, optional: true
  # Polymorphic parent: either a FundRatioRun (cross-fund / cross-portfolio) or a
  # PortfolioScenario (scenario-analysis ratios). Nil for single-fund rows.
  belongs_to :computation_context, polymorphic: true, optional: true
  # Concrete alias for the polymorphic association when the context is a FundRatioRun.
  # Shares computation_context_id so no extra column is needed; enables Ransack traversal
  # (e.g. fund_ratio_run_name_cont) without relying on the polymorphic path.
  belongs_to :fund_ratio_run, foreign_key: :computation_context_id, optional: true
  belongs_to :capital_commitment, optional: true

  # Returns the polymorphic owner when present; falls back to the FundRatioRun
  # for rows that have no owner (e.g. tag/sector-aggregated cross-portfolio runs
  # where owner_type/owner_id are nil).  Callers should use this instead of
  # accessing `owner` directly so nil-owner rows are still labelled meaningfully.
  def display_owner
    owner.presence || fund_ratio_run
  end
  belongs_to :valuation, optional: true
  belongs_to :owner, polymorphic: true, optional: true

  STANDARD_COLUMNS = {
    "For; text-col" => "owner_name; text-col",
    "Type; text-col" => "owner_type; text-col",
    "Name; text-col" => "name; text-col",
    "Display Value; num-col" => "display_value; num-col",
    "On; date-col" => "end_date; date-col",
    "Scenario; text-col" => "scenario; text-col"
  }.freeze

  # Filterable fields offered as optional grid columns (not shown by default)
  ADDITIONAL_COLUMNS = {
    "Value; num-col" => "value; num-col",
    "Latest; text-col" => "latest; text-col"
  }.freeze

  ADDITIONAL_COLUMNS_FROM = ["fund"].freeze

  # Column header help (RansackTableHeader)
  COLUMN_HELP = {
    "name" => "The ratio. Hover the icon next to each name for what it measures",
    "display_value" => "The ratio's value as of the On date",
    "end_date" => "The date the ratio was computed as of",
    "scenario" => "The set of assumptions it was computed under. Default is the fund's reported figure"
  }.freeze

  # Plain-language meaning of the standard ratios, for tooltips (Ratios grid, commitment card).
  # Keyed by base name; "TVPI (USD)" etc. reuse the base text (see .help_for).
  RATIO_HELP = {
    "TVPI" => "Total value to paid-in: (distributions + current value) / capital paid in. Above 1x means value has grown",
    "DPI" => "Distributions to paid-in: cash returned so far per unit of capital paid in",
    "RVPI" => "Residual value to paid-in: what is still invested, at current value, per unit of capital paid in",
    "MOIC" => "Multiple on invested capital: total value of the investments / what was invested in them",
    "XIRR" => "Annualised return on the fund's cash flows, taking the timing of each call and distribution into account",
    "IRR" => "Annualised return on a portfolio company's or holding's cash flows",
    "Gross Portfolio IRR" => "Annualised return on the portfolio investments themselves, before fund fees and expenses",
    "Post Carry IRR" => "Annualised return after the manager's carried interest",
    "Portfolio Value to Cost" => "Current value of the fund's investments / what it paid for them",
    "Paid In to Committed Capital" => "How much of the committed capital has been paid in so far",
    "Fund Utilization" => "How much of the fund's capital has been put to work"
  }.freeze

  # The ratios shown as cards above the fund team's Ratios tab, in this order
  HEADLINE_RATIOS = ["XIRR", "TVPI", "DPI", "RVPI", "MOIC", "Gross Portfolio IRR"].freeze

  # For each headline ratio the fund has in `scope` (the Ratios grid's rows): its reported figure, the Default
  # scenario's fund-level row with the latest On date. A published what-if is dated in the future, so it must not
  # win by date; another scenario's row is used only when the scope has no Default row of that name. Base names only ("TVPI", not
  # "TVPI (USD)"): the fund's own currency. One query for all of them: each name's rows are numbered in
  # that order (ROW_NUMBER per name - MySQL 8 and SQLite both have it) and the first of each is kept.
  def self.headline_ratios(scope)
    # The scope's rows for the headline names, each numbered within its name: the Default scenario first,
    # then the latest end_date, then the newest row
    ranked = scope.where(owner_type: "Fund", name: HEADLINE_RATIOS).unscope(:order, :select)
                  .select("fund_ratios.*",
                          Arel.sql("ROW_NUMBER() OVER (PARTITION BY fund_ratios.name ORDER BY " \
                                   "CASE WHEN fund_ratios.scenario = 'Default' THEN 0 ELSE 1 END, " \
                                   "fund_ratios.end_date DESC, fund_ratios.id DESC) AS headline_rank"))
    # Each name's first row (unscoped: the subquery already applied the scope's own conditions)
    latest = unscoped.from(ranked, :fund_ratios).where("fund_ratios.headline_rank = 1").index_by(&:name)
    # In the headline order, leaving out the ratios the fund has none of
    HEADLINE_RATIOS.filter_map { |name| latest[name] }
  end

  # FP-P1: which payments each ratio counts. IRR counts every payment by its payment date (verified or not,
  # completed or not); TVPI / DPI / RVPI count only verified remittances and completed distributions.
  # XIRR: the fund's, a folio's or an investor's own cash flows (calc.xirr)
  IRR_BASIS = "Every remittance payment by its payment date, verified or not, and every distribution payment by its payment date, completed or not".freeze
  # "IRR" / "IRR (EUR)": a portfolio company's or holding's (fund_ratios_job.rb _create_portfolio_company_irr_ratios /
  # _create_api_irr_ratios) - buys, sells (and stock conversions), portfolio income and the fair value, not fund payments
  # B5c review 6: stock conversions and portfolio income are flows too (fund_portfolio_calcs.rb gross_portfolio_irr / api irr)
  PORTFOLIO_IRR_BASIS = "Buys, sells and stock conversions of the holding or company by date, plus its portfolio income and its fair value on the ratio date".freeze
  # B5c review 1: a Fund-owned "IRR" is a scenario's (FinalizePortfolioScenario#save_fund_irr, FundScenarioPublisher), never the
  # fund's recorded payments, so the portfolio wording must not be stated for it
  FUND_IRR_HELP = "Annualised return on the fund's cash flows, taking the timing of each one into account".freeze
  # B5c review 7: rows a scenario wrote (computation_context is the scenario) are projections, not the fund's recorded figures
  SCENARIO_CONTEXT_TYPES = %w[FundScenario PortfolioScenario].freeze
  SCENARIO_NOTE = "From a scenario's assumed cash flows, not the payments recorded in the fund".freeze
  # Owners whose "IRR" is a portfolio company's or holding's own (FundRatiosJob, ImportFundRatio, FinalizePortfolioScenario companies)
  PORTFOLIO_IRR_OWNER_TYPES = %w[Investor AggregatePortfolioInvestment].freeze
  FUND_PAID_IN_BASIS = "Paid in = verified remittances' collected amount by payment date".freeze
  FUND_DISTRIBUTION_BASIS = "distributions = completed payments (gross − reinvested)".freeze
  FOLIO_PAID_IN_BASIS = "Paid in by remittance date".freeze
  # FP-P2: the folio's DPI and TVPI count distributions net of tax, expenses and reinvestment
  FOLIO_NET_NOTE = "Net of tax, expenses and reinvestment (net payable). The fund's DPI uses gross payable less reinvestment".freeze
  # FP-P3: these multiples are not converted into the tracking currency; IRR and MOIC are
  UNCONVERTED_MULTIPLES = ["RVPI", "DPI", "TVPI", "Paid In to Committed Capital", "Portfolio Value to Cost"].freeze
  UNCONVERTED_NOTE = "Same as the base-currency figure: these multiples are not converted (only formula entries are)".freeze
  # An IRR stored as value NULL + "Not defined" (FundRatiosJob, not_defined_as_nil); no amount here - that needs the stored working
  NOT_DEFINED_NOTE = "Not defined: up to this date the cash flows go only one way (money paid in and nothing back, or the reverse), or there are none yet, so there is no IRR.".freeze

  # True for an XIRR row that shows "Not defined" in place of an IRR. NOT_DEFINED_NOTE explains the XIRR rule
  # (FundRatiosJob not_defined_as_nil), so it is only offered for XIRR names (B5c review 8)
  def self.not_defined?(value, display_value, name = nil)
    value.nil? && display_value == "Not defined" && split_name(name).first == "XIRR"
  end

  # A folio's (CapitalCommitment) and an investor's across folios (InvestorKyc, InvestorKycCalcs) rows: both count
  # remittances by remittance date and distributions at net payable
  FOLIO_OWNER_TYPES = %w[CapitalCommitment InvestorKyc].freeze

  # FP-P2: the folio-level rows that are net (shown as a "net" badge beside the name)
  def self.net_for_folio?(name, owner_type)
    FOLIO_OWNER_TYPES.include?(owner_type) && %w[DPI TVPI].include?(split_name(name).first)
  end

  # "TVPI (EUR)" -> ["TVPI", "EUR"]; "TVPI" -> ["TVPI", nil]
  def self.split_name(name)
    name.to_s.match(/\A(.+?)(?:\s*\(([A-Z]{3})\))?\z/)&.captures || [name.to_s, nil]
  end

  # FP-P3: the currency a tracking-currency multiple is just a copy of the base figure for (nil when the ratio
  # is not a tracking-currency multiple, or is in the fund's own currency, or a ratio formula adds entries to this
  # ratio - then the tracking figure may differ, so no "same as" claim). `fund` is optional: without it the formula
  # check is skipped (the tooltip hedges instead).
  def self.unconverted_in(name, base_currency, fund = nil)
    base, currency = split_name(name)
    return unless currency && currency != base_currency && UNCONVERTED_MULTIPLES.include?(base)
    # B5c review 4: apply_static_formulas reads a formula by its ratio code ("PIC", not the display name), so map the name
    return if fund && formula_ratios(fund).include?(FORMULA_RATIO_CODES.fetch(base, base))

    currency
  end

  # The ratio display names whose formulas are stored under another code (fund_portfolio_calcs.rb paid_in_to_committed_capital
  # reads "PIC")
  FORMULA_RATIO_CODES = { "Paid In to Committed Capital" => "PIC" }.freeze

  # The ratios (base names) that have a numerator / denominator ratio formula in the fund, at any level - what
  # apply_static_formulas reads. One small read per Fund instance (FundRatioList preloads one instance per fund).
  def self.formula_ratios(fund)
    fund.instance_variable_get(:@formula_ratios) ||
      fund.instance_variable_set(:@formula_ratios, fund.ratio_formulas.where(action: %w[add_numerator reduce_numerator add_denominator reduce_denominator], label: nil).distinct.pluck(:ratio))
  end

  # Tooltip text for a ratio name, or nil when it is not a standard ratio. `owner_type` (FP-P1/P2) picks the
  # fund or folio wording for TVPI / DPI / RVPI; nil reads as the fund's. `scenario_row` (B5c review 7): the row was
  # written by a scenario (computation_context_type in SCENARIO_CONTEXT_TYPES) - neutral wording, no claim about
  # which payments it counts.
  def self.help_for(name, owner_type: nil, scenario_row: false)
    # "TVPI (USD)" -> base "TVPI" + a currency note
    base, currency = split_name(name)
    text = RATIO_HELP[base]
    return unless text

    parts = [text]
    # A Fund-owned IRR is the fund's own cash flows, scenario row or not (every real Fund IRR is a scenario row), so the
    # fund wording goes first and the scenario wording is appended after it
    parts[0] = FUND_IRR_HELP if base == "IRR" && owner_type == "Fund"
    if scenario_row
      parts << SCENARIO_NOTE # FP-P1 / review 7: a projection, not the recorded payments
    elsif base == "XIRR"
      parts << IRR_BASIS # FP-P1
    elsif base == "IRR"
      # Review 1: the portfolio wording only for a company's / holding's row; a Fund-owned IRR is the fund's own cash flows
      if owner_type == "Fund"
        parts[0] = FUND_IRR_HELP
      elsif PORTFOLIO_IRR_OWNER_TYPES.include?(owner_type)
        parts << PORTFOLIO_IRR_BASIS # FP-P1: a holding's / company's IRR, not the fund's payments
      end
    elsif %w[TVPI DPI RVPI].include?(base)
      if FOLIO_OWNER_TYPES.include?(owner_type)
        parts << FOLIO_PAID_IN_BASIS # FP-P1
        parts << FOLIO_NET_NOTE if base != "RVPI" # FP-P2
      elsif owner_type.nil? || owner_type == "Fund"
        parts << (base == "RVPI" ? FUND_PAID_IN_BASIS : "#{FUND_PAID_IN_BASIS}; #{FUND_DISTRIBUTION_BASIS}") # FP-P1
      end
    end
    # FP-P3: multiples are not converted; everything else in a tracking currency is. Review 2: "XIRR (EUR)", not "IRR (EUR)"
    if currency
      parts << (UNCONVERTED_MULTIPLES.include?(base) ? "#{UNCONVERTED_NOTE}. XIRR (#{currency}) and MOIC (#{currency}) are converted" : "Computed in #{currency}")
    end
    parts.join(". ")
  end

  # The scenario flag the views pass to help_for
  def scenario_row?
    SCENARIO_CONTEXT_TYPES.include?(computation_context_type)
  end

  CONDENSED_COLUMNS = {
    "Name; text-col" => "name; text-col",
    "Display Value; num-col" => "display_value; num-col",
    "On; date-col" => "end_date; date-col"
  }.freeze

  COMMITMENT_CONDENSED_COLUMNS = {
    "For; text-col" => "owner_name; text-col",
    "Name; text-col" => "name; text-col",
    "Display Value; num-col" => "display_value; num-col",
    "On; date-col" => "end_date; date-col"
  }.freeze

  validates :display_value, :label, length: { maximum: 50 }
  validates :scenario, length: { maximum: 40 }, allow_blank: true
  validates :name, :owner_type, length: { maximum: 255 }

  scope :latest, -> { where(latest: true) }
  scope :default, -> { where(scenario: "Default") }
  # A portfolio company is an investors row, so its ratios have owner_type "Investor" (FundRatiosJob
  # #_create_gross_portfolio_irr_ratios, ImportFundRatio#find_owner, FinalizePortfolioScenario). No ratio
  # has owner_type "PortfolioCompany", which made this scope always empty. The only other owners are
  # Fund, CapitalCommitment, InvestorKyc and AggregatePortfolioInvestment, so "Investor" means a portco.
  # Test F6-4 — features/security/security_review_2026_10_followups.feature
  scope :for_portfolio_companies, -> { where(owner_type: "Investor") }
  scope :for_fund, ->(fund_id) { where(fund_id:, owner_type: "Fund") }

  # Cross-fund rows (fund_id: nil) have no parent fund to join against, so the INNER
  # JOIN in ForInvestor#for_company_admin would silently drop them. LEFT JOIN lets them
  # through; the WHERE then scopes them by the fund_ratio's own entity_id. Fund-linked
  # rows still require a live (non-deleted, non-snapshot) fund via the JOIN condition.
  # for_employee intentionally keeps the INNER JOIN, hiding nil-fund rows from employees.
  scope :for_company_admin, lambda { |user|
    entity_ids = user.entity_type == "Group Company" ? user.entity.child_ids : [user.entity_id]
    left_joins(:fund)
      .where(
        "(fund_ratios.fund_id IS NULL AND fund_ratios.entity_id IN (?)) OR funds.entity_id IN (?)",
        entity_ids, entity_ids
      )
  }

  # Marks the latest=true flag per scenario independently, so that e.g. a Default job
  # run never clears the latest flag on Bull Case rows (or any other scenario).
  def self.update_latest(fund, end_date)
    where(fund:).distinct.pluck(:scenario).each do |scenario|
      scoped = where(fund:, scenario:)

      # Only a scenario whose newest rows are of this date changes. A newer date keeps its flag. An older one means
      # this run wrote nothing for the scenario: publishing a what-if dated to its horizon used to clear the flag on
      # the fund's real (Default) ratios this way, and they vanished from every screen that reads `latest`.
      # Rows without a date (portfolio scenarios) are passed over by MAX, so a scenario with only those is skipped.
      next unless scoped.maximum(:end_date) == end_date.to_date

      scoped.update_all(latest: false)
      scoped.where(end_date:).update_all(latest: true)
    end
  end

  before_create :set_scenario_if_missing
  def set_scenario_if_missing
    # Derive scenario label from the parent computation context's name so FundRatio rows
    # are self-contained for filtering without joining to the parent table.
    # Check against the column default ("Default") because that value is assigned by the
    # database before the callback runs, making scenario.blank? always false on new records.
    col_default = self.class.column_defaults["scenario"]
    if computation_context.present? && (scenario.blank? || scenario == col_default)
      # scenario is VARCHAR(40); FundRatioRun names are 64-char SHA-256 digests,
      # so truncate to fit. Filtering by computation_context is preferred over
      # filtering by scenario for run-based rows anyway.
      self.scenario = computation_context.name.to_s.first(40)
    end
  end

  def to_s
    "#{name} #{value}"
  end

  def self.ransackable_attributes(_auth_object = nil)
    %w[name value owner_type owner_id end_date latest fund_id scenario computation_context_type computation_context_id].sort
  end

  def self.ransackable_associations(_auth_object = nil)
    %w[fund computation_context fund_ratio_run]
  end

  def create_cashflow_document(cash_flows, user_id)
    return if cash_flows.blank?

    csv_data = if cash_flows.is_a?(Array)
                 # If it's XirrCashflow (Array of XirrTransaction), we need to handle it differently
                 if cash_flows.first.is_a?(XirrTransaction)
                   all_keys = %w[date amount notes]
                   CSV.generate do |csv|
                     csv << all_keys.map(&:titleize)
                     cash_flows.each do |tx|
                       csv << [tx.date, tx.amount, tx.notes]
                     end
                   end
                 else
                   all_keys = cash_flows.flat_map { |cf| cf.respond_to?(:keys) ? cf.keys : [] }.uniq
                   CSV.generate do |csv|
                     csv << all_keys.map { |x| x.to_s.titleize }
                     cash_flows.each do |cf|
                       csv << all_keys.map { |key| cf[key] }
                     end
                   end
                 end
               elsif cash_flows.is_a?(Hash)
                 CSV.generate do |csv|
                   csv << cash_flows.keys.map { |x| x.to_s.titleize }
                   csv << cash_flows.values
                 end
               end

    return if csv_data.blank?

    # Cross-run rows have fund_id nil, so fall back to the computation context's fund.
    # Both FundRatioRun (#fund → anchor_fund) and PortfolioScenario (#fund) respond to
    # .fund, so duck typing works without branching. Silently skip if no fund is found.
    effective_fund = fund || computation_context&.fund
    return if effective_fund.nil?

    folder = effective_fund.get_or_create_folder("FundRatios")

    temp_file = Tempfile.new(["cash_flows_#{id}", ".csv"])
    temp_file.write(csv_data)
    temp_file.rewind

    begin
      Document.create!(
        name: "Cash Flows - #{name} - #{end_date}.csv",
        file: temp_file,
        user_id: user_id,
        owner: self,
        folder: folder,
        entity_id: entity_id,
        orignal: true
      )
    ensure
      temp_file.close
      temp_file.unlink
    end
  end
end
