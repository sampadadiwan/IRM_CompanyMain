class CapitalDistribution < ApplicationRecord
  # Journeys (capital-distribution-journey): auto-assigned on create, evaluated from the data.
  # Worked examples H2, H9 — openspec/changes/archive/2026-10-02-capital-distribution-journey/design.md#worked-examples
  include Workflowable

  # Auto-assignment rules may also test "Imported" — the seeded Light journey rule routes on it.
  # distribution_amount / gross_amount are rolled up from payments after commit (always 0 when the
  # distribution is created, the only time a rule is checked), so they are left out
  workflow_rule_fields extra: %w[manual_generation],
                       except: %w[updated_at distribution_amount gross_amount]
  include WithCustomField
  include Trackable.new

  include WithFolder
  include RansackerAmounts.new(fields: %w[carry cost_of_investment distribution_amount fee gross_amount income reinvestment])

  include ForInvestor
  include WithCustomNotifications
  include CapitalDistributionShared
  include BlocksDestroyWithFundUnits

  # M13 (OWASP 2026-11) K5 — maker–checker: who prepared this distribution (③) and the change watcher (②).
  # openspec/changes/archive/2026-11-10-capital-call-distribution-maker-checker/design.md cards ② ③
  include WithApprovalMakers
  include ApprovalFigureWatch

  # The figures that decide what LPs receive; roll-ups (gross / distribution / completed amounts, fee) move with the
  # payments, which are watched themselves
  APPROVAL_FIGURES = %w[income_cents cost_of_investment_cents reinvestment_cents distribution_date distribution_on
                        unit_prices].freeze
  watches_approval_figures APPROVAL_FIGURES

  # Evergreen settlement records (created by a dealing date) get no journey of their own — the dealing
  # date's journey replaces it. The flag covers the create callback, before the dealing date links it.
  # Backward compatibility B4 — openspec/changes/open-ended-funds/design.md#backward-compatibility
  attr_accessor :evergreen_settlement_flag

  def skip_journey?
    evergreen_settlement_flag || (persisted? && DealingDate.exists?(redemption_distribution_id: id))
  end

  FEE_TYPES = ["Fees Part Of Capital", "Other Fees"].freeze

  belongs_to :fund, touch: true
  attr_readonly :fund_id # never moves to another fund (funds_api_security_policy_plan.md, B)
  belongs_to :entity
  belongs_to :approved_by_user, class_name: "User", optional: true

  has_many :distribution_fees, inverse_of: :capital_distribution, dependent: :destroy
  accepts_nested_attributes_for :distribution_fees, allow_destroy: true

  has_many :capital_distribution_payments, dependent: :destroy, inverse_of: :capital_distribution
  has_many :capital_commitments, through: :capital_distribution_payments
  has_many :investors, through: :capital_distribution_payments
  # These are the PIs whose sale gains were distributed via this CD
  has_many :portfolio_investments

  # Stores the prices for unit types for this call
  serialize :unit_prices, type: Hash

  self.ignored_columns += %w[net_amount_cents]
  # cost_of_investment - this is the FV for Redemption
  # distribution_amount - this what has actually been distributed via payments & marked as completed
  # gross_amount - this is the total amount that has to be distributed
  # reinvestment - This is the amount that is reinvested
  # income - This is the income from sale of portfolio that is to be distributed
  # The Distributions list's columns before a firm chooses its own — what the list showed when it was a hand-built
  # table (openspec/changes/grid-columns-inline-settings — D21). Plain attributes, so the report builder can use them.
  STANDARD_COLUMNS = {
    "Name; text-col" => "title; text-col",
    "Distribution Date; date-col" => "distribution_date; date-col",
    "Gross Payable; num-col" => "gross_amount; num-col",
    "Net Payable; num-col" => "distribution_amount; num-col",
    "Distributed; num-col" => "completed_distribution_amount; num-col",
    "Approved; text-col" => "approved; text-col"
  }.freeze

  # Filterable fields offered as optional grid columns (not shown by default)
  ADDITIONAL_COLUMNS = {
    "Completed; text-col" => "completed; text-col",
    "Income; num-col" => "income; num-col",
    "Cost Of Investment; num-col" => "cost_of_investment; num-col",
    "Reinvestment; num-col" => "reinvestment; num-col",
    "Fee; num-col" => "fee; num-col"
  }.freeze
  # The list itself links the name (CapitalDistributionDecorator#title_link)
  LIST_COLUMNS = STANDARD_COLUMNS.merge("Name; text-col" => "title_link; text-col").freeze
  # List-only cells the columns editor offers (never the report builder)
  GRID_COLUMNS = { "Name (link); text-col" => "title_link; text-col" }.freeze

  monetize :income_cents, :reinvestment_cents, :gross_amount_cents, :distribution_amount_cents, :completed_distribution_amount_cents, :cost_of_investment_cents, :fee_cents, with_currency: ->(i) { i.fund.currency }

  # Totals of the fund Distributions grid's money columns, for the stats cards above it
  # (capital_distributions/_grid_stats). Summed per row, truncated to whole cents as each cell displays.
  # A fund has tens of distributions, so plucking the few columns is cheap.
  def self.grid_totals(scope)
    rows = scope.pluck(:distribution_amount_cents, :completed_distribution_amount_cents, :approved)
    totals = { net: 0, distributed: 0, unapproved: 0, unapproved_count: 0 }
    rows.each do |net, distributed, approved|
      totals[:net] += net.truncate
      totals[:distributed] += distributed.truncate
      next if approved

      # Distributions still waiting for approval, by their Net Payable (legacy rows store gross as 0)
      totals[:unapproved] += net.truncate
      totals[:unapproved_count] += 1
    end

    totals
  end

  validates_uniqueness_of :title, scope: :fund_id
  validates :title, presence: true
  normalizes :title, with: ->(title) { title.strip.squeeze(" ") }
  validates :title, length: { maximum: 255 }

  validates :distribution_date, presence: true

  after_create_commit :generate_distribution_payments, unless: :destroyed?

  def generate_distribution_payments
    if generate_payments
      # if the distribution_on is "Upload", we do not generate payments as the payments are also uploaded
      return if distribution_on_upload?

      Rails.logger.debug { "generate_distribution_payments called for #{id}" }
      CapitalDistributionJob.perform_later(id)
    else
      Rails.logger.debug { "Skipping generate_distribution_payments for #{id}, generate_payments is false" }
    end
  end

  def to_s
    title
  end

  def folder_path
    "#{fund.folder_path}/Capital Distributions/#{title.delete('/')}"
  end

  # Falls back to the fund's default CapitalDistribution notification (for_type: "CapitalDistribution")
  # when this specific distribution has no override of its own for the given email_method.
  def custom_notification(email_method, for_type: nil, custom_notification_id: nil)
    super || fund.custom_notification(email_method, for_type: "CapitalDistribution", custom_notification_id:)
  end

  # D-G2 — one commitment's share of this distribution: the percentage used, the three shared amounts and how
  # the percentage was chosen. The job's own arithmetic, moved here unchanged so a preview can call it too.
  # icp_entry: the Investable Capital Percentage entry used (id, reporting_date, raw amount_cents), nil otherwise.
  # fell_back: ICP basis with no entry on or before the distribution date, so the commitment percentage was used.
  Share = Data.define(:percentage, :income_cents, :cost_of_investment_cents, :reinvestment_cents, :basis, :icp_entry, :fell_back) do
    # D-G1 — the working stored on the payment (allocation_breakdown); percentages as exact strings
    def breakdown(distribution)
      { "v" => 1, "basis" => basis, "pct_exact" => BigDecimal(percentage.to_s).to_s("F"), "as_of" => distribution.distribution_date.to_s,
        "icp_entry" => icp_entry && { "id" => icp_entry.id, "reporting_date" => icp_entry.reporting_date.to_s, "amount_cents" => icp_entry.amount_cents.to_s },
        "fell_back_to_commitment_pct" => fell_back,
        "of" => { "income_cents" => distribution.income_cents.to_s, "cost_of_investment_cents" => distribution.cost_of_investment_cents.to_s,
                  "reinvestment_cents" => distribution.reinvestment_cents.to_s } }
    end
  end

  # B2 decision 2 — does the stored working still explain the payment's own column? "of × pct / 100" rounded to 2 places
  # (the job's arithmetic) must equal the column. A hand edit of the payment, or of its amounts by a transfer, breaks it,
  # and the "=" row would then be a false equation. key: "income_cents" | "cost_of_investment_cents" | "reinvestment_cents".
  def self.share_matches?(breakdown, key, column_cents)
    of = breakdown.dig("of", key)
    return false if of.nil?

    worked = (of.to_d * breakdown["pct_exact"].to_d / 100).round(2)
    # 0.01 of a cent of slack: the job multiplied in floating point, this in decimals
    (worked - column_cents.to_d).abs <= 0.01
  end

  def share_for(capital_commitment)
    icp_entry = nil
    fell_back = false
    # D-G2 — the share percentage, by the distribution's basis
    percentage = case distribution_on
                 when "Commitment Percentage"
                   capital_commitment.percentage
                 when "Investable Capital Percentage"
                   # Same query and order as before; only the columns needed (CLAUDE.md large-table rule)
                   icp_entries = capital_commitment.account_entries.where(name: "Investable Capital Percentage", reporting_date: ..distribution_date)
                   icp_entry = icp_entries.select(:id, :reporting_date, :amount_cents).order(reporting_date: :asc).last
                   fell_back = icp_entry.nil?
                   icp_entry ? icp_entry.amount_cents / 100.0 : capital_commitment.percentage
                 else
                   raise "Unknown distribution_on for CD #{id}"
                 end

    # D-G2 — the job's exact rounding
    Share.new(percentage:, basis: distribution_on, icp_entry:, fell_back:,
              income_cents: (income_cents * percentage / 100.0).round(2),
              cost_of_investment_cents: (cost_of_investment_cents * percentage / 100.0).round(2),
              reinvestment_cents: (reinvestment_cents * percentage / 100.0).round(2))
  end

  # B2 round 2: the share exactly as stored (pct_exact, up to 10 dp), trailing zeros trimmed: "12.5", "33.3333333333", "0"
  def self.pct_as_stored(value)
    text = BigDecimal(value.to_s).to_s("F")
    text.include?(".") ? text.sub(/0+\z/, "").delete_suffix(".") : text
  end

  # D-G2 — kept for existing callers
  def distribution_percentage(capital_commitment)
    share_for(capital_commitment).percentage
  end

  # D-P1 — the distribution's own Income / FVR / Reinvestment against the sum of its payments. Returns nil when
  # nothing is off by more than a cent per payment, else the figures that differ. One indexed aggregate.
  PAYMENT_TOTAL_LABELS = { income: "Income", fvr: "Face value for redemption", reinvestment: "Reinvestment" }.freeze

  # B2 review: ONE aggregate over the payments (count, three sums, first created_at, summed percentage), so a caller that
  # needs the count and the drift (Diagnosis) reads it once and passes it to payment_totals_drift
  def payment_totals
    count, income, fvr, reinvestment, first_at, percentage = capital_distribution_payments.unscope(:order)
                                                                                          .pick(Arel.sql("COUNT(*)"), Arel.sql("SUM(income_cents)"), Arel.sql("SUM(cost_of_investment_cents)"),
                                                                                                Arel.sql("SUM(reinvestment_cents)"), Arel.sql("MIN(created_at)"), Arel.sql("SUM(percentage)"))
    # A raw MIN() comes back as text on SQLite (MySQL gives a time): cast it as the column is, so it compares with audit times
    { count: count.to_i, income:, fvr:, reinvestment:, percentage:, first_at: CapitalDistributionPayment.type_for_attribute("created_at").cast(first_at) }
  end

  # whole_skip: false is for the Support Assistant's Diagnosis, which reports every drift (as before D-P1) and words the legacy ones itself
  def payment_totals_drift(totals = payment_totals, whole_skip: true)
    return unless generate_payments && !distribution_on_upload?

    count, income, fvr, reinvestment, first_at, percentage = totals.values_at(:count, :income, :fvr, :reinvestment, :first_at, :percentage)
    return unless count.to_i.positive?

    pairs = { income: [income_cents, income], fvr: [cost_of_investment_cents, fvr], reinvestment: [reinvestment_cents, reinvestment] }
    # B2 round 2 (D-P1): a legacy total of 0 beside non-zero payments (as AmountExplanation#legacy?) means a pre-2025
    # distribution (payment reinvestment_cents was added later with default 0, no backfill), so the whole distribution is
    # skipped: one figure never kept would otherwise show a false warning on the others
    return if whole_skip && pairs.any? { |_, (own, shared)| own.to_d.zero? && shared.to_d.nonzero? }

    off = pairs.select { |_, (own, shared)| (own.to_d - shared.to_d).abs > count.to_i }
    return if off.empty?

    # The latest edit of a shared figure after the first payment was made, with who and when (nil if none is found)
    shared_figures = %w[income_cents cost_of_investment_cents reinvestment_cents]
    audit = audits.where(action: "update").order(created_at: :desc).limit(20).find do |row|
      row.created_at > first_at && row.audited_changes.keys.intersect?(shared_figures)
    end

    # B2 review: on an ICP basis, what the payments' percentages add to, as a cause worth naming
    { count: count.to_i, first_at:, audit:, off: off.transform_values { |own, shared| { own: own.to_d, payments: shared.to_d } },
      percentage_total: (percentage.to_d if distribution_on == "Investable Capital Percentage") }
  end

  # B2 review (decision 1) — the unit types this distribution has a positive price for. The form saves
  # {"A" => "", "B" => ""} when nothing is priced, so "no unit prices" means no positive price, not an empty hash.
  def priced_unit_types
    unit_prices.to_h.select { |_, price| price.to_d.positive? }.keys
  end

  def fee_account_entry_names
    fund.account_entries.where(entry_type: DistributionFee::TYPES).pluck(:name).uniq << "Other"
  end

  def fund_units
    FundUnit.where(fund_id:, owner_type: "CapitalDistributionPayment", owner_id: capital_distribution_payment_ids)
  end

  def self.ransackable_attributes(_auth_object = nil)
    %w[approved carry completed cost_of_investment created_at distribution_amount distribution_date distribution_on fee gross_amount income reinvestment title updated_at fund_id]
  end

  def self.ransackable_associations(_auth_object = nil)
    %w[fund]
  end

  ransacker :distribution_on, formatter: lambda { |value|
    # If user passes something like "Upload", map it to 2
    # If user passes the integer, e.g. "2", then it remains "2"
    # So we handle both cases safely
    distribution_ons[value] || value
  } do |parent|
    parent.table[:distribution_on]
  end

  def distribution_on_upload?
    distribution_on == "Upload"
  end

  # The journey panel on the distribution page: real-time refresh, creator as default owner and
  # journey_progress_for all come from Workflowable.
  # Worked examples E16, E17, E18 — openspec/changes/archive/2026-10-02-capital-distribution-journey/design.md#worked-examples
  has_journey

  # Ids of the fund's commitments set to Skip Doc Gen. Memoized: one journey evaluation (and its
  # warnings) asks for it ~10 times, and each lookup plucks json_fields for every commitment.
  # Worked examples E3, E6 — openspec/changes/archive/2026-10-02-capital-distribution-journey/design.md#worked-examples
  def skip_doc_gen_commitment_ids
    @skip_doc_gen_commitment_ids ||= CapitalCommitment.skip_doc_gen_ids(fund.capital_commitments)
  end

  # Drops memoized lookups along with the attributes
  def reload(*)
    @skip_doc_gen_commitment_ids = nil
    super
  end

  # Units that must be deleted before this record can be (see BlocksDestroyWithFundUnits)
  def allocated_fund_units
    FundUnit.where(owner_type: "CapitalDistributionPayment", owner_id: capital_distribution_payments.select(:id))
  end
end
