# Read-only "deadline" entries derived from dates the funds already hold, so a fund's calendar is
# never empty and nobody retypes them:
#   calls          capital call due dates
#   distributions  capital distribution dates
#   side_letters   obligations (approved, active) from side letters and portfolio investments -
#                  next due date, plus later dates of a recurring obligation (RecurrenceDates)
#   compliance     compliance duties not yet done (due date) and open register items (fix-by date)
#   filings        SEC and state filings a US SPV still owes (due date) - openspec/changes/us-spv-filings
# They are not Event rows: they cannot be edited or dragged, and they link to their own record.
# Done duties, closed items and fulfilled / waived obligations are left out.
#
# Shown on fund calendars and the entity-wide calendar (EventCalendar#deadlines_on), the
# subscription feed, the fund page's breadcrumb badge, the weekly digest and the AI tools.
# Every query goes through the user's own Pundit scopes, and side letters / compliance only
# appear for users who can use those modules (#available_sources).
class FundDeadlines
  SOURCES = %w[calls distributions side_letters compliance filings].freeze
  KINDS_BY_SOURCE = {
    "calls" => %i[capital_call], "distributions" => %i[distribution],
    "side_letters" => %i[obligation], "compliance" => %i[compliance_duty register_item],
    "filings" => %i[spv_filing]
  }.freeze
  ICONS = {
    capital_call: "ti-cash", distribution: "ti-cash-banknote", obligation: "ti-file-certificate",
    compliance_duty: "ti-shield-check", register_item: "ti-alert-triangle",
    spv_filing: "ti-file-check"
  }.freeze

  # state: :open or :overdue (done / closed / fulfilled never appear)
  # detail: second line - the investor for an obligation, nil otherwise
  # owner_id: the user responsible (obligation owner, duty owner, register item assignee)
  Deadline = Struct.new(:kind, :record, :fund, :date, :state, :name, :detail, :owner_id, keyword_init: true) do
    def title
      I18n.t("events.deadlines.#{kind}", name:)
    end

    def icon = ICONS.fetch(kind)
    def overdue? = state == :overdue
    def source = KINDS_BY_SOURCE.find { |_, kinds| kinds.include?(kind) }&.first
    # Unique per occurrence (a recurring obligation has several)
    def key = "#{kind}-#{record.id}-#{date.strftime('%Y%m%d')}"
  end

  # Upper bound on rows per query - a calendar period or a feed never needs more. Each query orders by
  # its date first, so when a range does hold more it is the soonest that are kept, not an arbitrary set.
  LIMIT = 200

  # Calls and distributions load only what a Deadline reads (id for the link, updated_at for the
  # feed's DTSTAMP, the name and the date) - the policy scopes join funds, so includes(:fund) used to
  # eager-load every call and fund column. Funds come back as id + name only (#funds_by_id).
  CALL_COLUMNS = %i[id fund_id name due_date updated_at].freeze
  DISTRIBUTION_COLUMNS = %i[id fund_id title distribution_date updated_at].freeze

  # Sources this user can see at all (side letters and compliance are separately switched on)
  def self.available_sources(user)
    SOURCES.select do |source|
      case source
      when "side_letters" then user.entity&.support_agents&.set?(:side_letter_obligation_agent)
      when "compliance" then ComplianceAccess.viewer?(user)
      when "filings" then SpvFilingAccess.viewer?(user)
      else true
      end
    end
  end

  # @param user [User] whose scopes decide what is visible
  # @param fund_ids [Array<Integer>, nil] restrict to these funds; nil = every fund the user can see
  # @param sources [Array<String>, nil] which SOURCES to include; nil = all available
  # @param mine [Boolean] only deadlines owned by / assigned to the user (calls and distributions
  #   have no owner, so they drop out)
  def initialize(user, fund_ids: nil, sources: nil, mine: false)
    @user = user
    @fund_ids = fund_ids
    available = self.class.available_sources(user)
    @sources = sources ? (Array(sources).map(&:to_s) & available) : available
    @mine = mine
  end

  # Deadlines with a date in from..to (Dates, inclusive), soonest first
  def between(from, to)
    deadlines = []
    deadlines.concat(capital_calls(from, to)) if include?("calls")
    deadlines.concat(distributions(from, to)) if include?("distributions")
    deadlines.concat(obligations(from, to)) if include?("side_letters")
    deadlines.concat(compliance_duties(from, to) + register_items(from, to)) if include?("compliance")
    deadlines.concat(spv_filings(from, to)) if include?("filings")
    deadlines = deadlines.select { |d| d.owner_id == @user.id } if @mine
    deadlines.sort_by { |d| [d.date, d.title] }
  end

  private

  def include?(source) = @sources.include?(source)

  def today = Time.zone.today

  def state_for(date) = date < today ? :overdue : :open

  def capital_calls(from, to)
    return [] if @mine

    calls = scoped(CapitalCall).where(due_date: from..to).order(:due_date, :id).limit(LIMIT)
                               .select(*CALL_COLUMNS).to_a
    funds = funds_by_id(calls)
    calls.map do |c|
      Deadline.new(kind: :capital_call, record: c, fund: funds[c.fund_id], date: c.due_date, state: :open, name: c.name)
    end
  end

  def distributions(from, to)
    return [] if @mine

    distributions = scoped(CapitalDistribution).where(distribution_date: from..to).order(:distribution_date, :id)
                                               .limit(LIMIT).select(*DISTRIBUTION_COLUMNS).to_a
    funds = funds_by_id(distributions)
    distributions.map do |d|
      Deadline.new(kind: :distribution, record: d, fund: funds[d.fund_id], date: d.distribution_date, state: :open,
                   name: d.title.presence || "##{d.id}")
    end
  end

  # Deadline#fund is only ever read for its name (chips, feed, digest, AI tools)
  def funds_by_id(records)
    Fund.where(id: records.map(&:fund_id).uniq).select(:id, :name).index_by(&:id)
  end

  # Approved, active obligations - from side letters (owed to an investor) and from portfolio
  # investments (sourceable; owed by / to the portfolio company). A one-off appears on its next due
  # date; a recurring one on its next due date (overdue if that has passed) and every later date of
  # its rule inside the range. Fund and counterparty come from the model's own source_fund /
  # source_investor, so both paths are covered.
  def obligations(from, to)
    relation = Pundit.policy_scope!(@user, SideLetterObligation).where(review_status: "approved").obligation_active
                     .where.not(next_due_date: nil).where(next_due_date: ..to)
    if @fund_ids
      side_letter_ids = SideLetter.joins(:capital_commitment).where(capital_commitments: { fund_id: @fund_ids }).select(:id)
      investment_ids = PortfolioInvestment.where(fund_id: @fund_ids).select(:id)
      relation = relation.where(side_letter_id: side_letter_ids)
                         .or(relation.where(sourceable_type: "PortfolioInvestment", sourceable_id: investment_ids))
    end
    relation = relation.where(owner_user_id: @user.id) if @mine
    obligations = relation.includes(:task_recurrence_rule, :sourceable, side_letter: { capital_commitment: %i[fund investor] })
                          .order(:next_due_date, :id).limit(LIMIT).to_a
    investments = obligations.map(&:sourceable).grep(PortfolioInvestment)
    ActiveRecord::Associations::Preloader.new(records: investments, associations: %i[fund portfolio_company]).call

    obligations.flat_map do |o|
      fund = o.source_fund
      next [] unless fund

      counterparty = o.source_investor
      dates = [o.next_due_date].grep(from..to)
      if o.recurring?
        dates |= RecurrenceDates.between(o.frequency_rrule, start: o.next_due_date, from:, to:,
                                                            until_date: o.task_recurrence_rule&.end_date)
      end
      dates.map do |date|
        Deadline.new(kind: :obligation, record: o, fund:, date:, state: state_for(date), name: o.title,
                     detail: counterparty.respond_to?(:investor_name) ? counterparty.investor_name : counterparty&.to_s,
                     owner_id: o.owner_user_id)
      end
    end
  end

  def compliance_duties(from, to)
    relation = Pundit.policy_scope!(@user, ComplianceDuty).not_done.where(due_on: from..to)
                     .joins(:fund_compliance_pack)
                     .where(fund_compliance_packs: { fund_id: compliance_fund_ids })
                     .includes(fund_compliance_pack: %i[fund compliance_pack_version])
    relation = relation.where(owner_id: @user.id) if @mine
    relation.order(:due_on, :id).limit(LIMIT).map do |duty|
      Deadline.new(kind: :compliance_duty, record: duty, fund: duty.fund_compliance_pack.fund, date: duty.due_on,
                   state: state_for(duty.due_on), name: duty.name, owner_id: duty.owner_id)
    end
  end

  # Open breaches by their fix-by date. An accepted one is not a deadline (E16 in
  # openspec/changes/compliance-trust-and-daily-use/business-rules.md)
  def register_items(from, to)
    relation = Pundit.policy_scope!(@user, ComplianceRegisterItem).needs_action.where(fix_by: from..to)
                     .where(fund_id: compliance_fund_ids)
                     .includes(:fund, :first_result, fund_compliance_pack: :compliance_pack_version)
    relation = relation.where(assignee_id: @user.id) if @mine
    relation.order(:fix_by, :id).limit(LIMIT).map do |item|
      Deadline.new(kind: :register_item, record: item, fund: item.fund, date: item.fix_by,
                   state: state_for(item.fix_by), name: item.check_name, owner_id: item.assignee_id)
    end
  end

  # Filings have no owner, like calls. One dated from an unconfirmed first sale says so
  def spv_filings(from, to)
    return [] if @mine

    scoped(SpvFiling).open_rows.where(due_on: from..to).includes(:fund).order(:due_on, :id).limit(LIMIT).map do |filing|
      Deadline.new(kind: :spv_filing, record: filing, fund: filing.fund, date: filing.due_on, state: state_for(filing.due_on),
                   name: filing.provisional ? "#{filing.name} (unconfirmed)" : filing.name)
    end
  end

  def compliance_fund_ids
    @compliance_fund_ids ||= begin
      ids = ComplianceAccess.fund_ids(@user)
      @fund_ids ? ids & @fund_ids.map(&:to_i) : ids
    end
  end

  def scoped(model)
    relation = Pundit.policy_scope!(@user, model).where(entity_id: @user.entity_id)
    @fund_ids ? relation.where(fund_id: @fund_ids) : relation
  end
end
