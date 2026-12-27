# frozen_string_literal: true

# "Everything under this record": a note, task, event or document about an investor is mostly filed on its commitment, its KYC or its row in a
# deal, not on the investor itself. Asked about the investor alone, list_notes gave one note of six and list_tasks none (Dec 27, 2026).
#
# One rule for what counts as under a record, shared by list_notes, list_tasks, list_fund_events, find_documents and about_record, so that two of
# them never disagree. A child counts only when its area is open to the user and it is in the user's own policy scope for it.
#
# One database query per record, however much is under it.
#
# @example
#   family = RecordFamily.new(user, deal)
#   family.filed(Pundit.policy_scope(user, Task)) # => the tasks on the deal and on its investors' rows
class RecordFamily
  # The most children looked at. Beyond it `part?` is true, and the lookup must say that only part was read
  MAX_CHILDREN = 10_000

  # record type => { child type => how the child is found from the record's id }
  CHILDREN = {
    "Investor" => {
      "CapitalCommitment" => ->(scope, id) { scope.where(investor_id: id) },
      "InvestorKyc" => ->(scope, id) { scope.where(investor_id: id) },
      "CapitalRemittance" => ->(scope, id) { scope.where(investor_id: id) },
      "CapitalDistributionPayment" => ->(scope, id) { scope.where(investor_id: id) },
      "DealInvestor" => ->(scope, id) { scope.where(investor_id: id) },
      "SideLetterObligation" => ->(scope, id) { ListSideLetterObligationsTool.of_source(scope, :investor_id, id) },
      # A portfolio company is an investor too: its KPI reports and our investments in it (the rule of PortfolioCompanyPapers)
      "KpiReport" => ->(scope, id) { scope.where(portfolio_company_id: id) },
      "PortfolioInvestment" => ->(scope, id) { scope.where(portfolio_company_id: id) }
    },
    "Fund" => {
      "CapitalCall" => ->(scope, id) { scope.where(fund_id: id) },
      "CapitalDistribution" => ->(scope, id) { scope.where(fund_id: id) },
      "CapitalCommitment" => ->(scope, id) { scope.where(fund_id: id) },
      "Loan" => ->(scope, id) { scope.where(fund_id: id) },
      "SideLetterObligation" => ->(scope, id) { ListSideLetterObligationsTool.of_source(scope, :fund_id, id) },
      "ComplianceDuty" => ->(scope, id) { scope.where(fund_compliance_pack_id: FundCompliancePack.where(fund_id: id).select(:id)) }
    },
    "Deal" => { "DealInvestor" => ->(scope, id) { scope.where(deal_id: id) } },
    "CapitalCommitment" => {
      "CapitalRemittance" => ->(scope, id) { scope.where(capital_commitment_id: id) },
      "CapitalDistributionPayment" => ->(scope, id) { scope.where(capital_commitment_id: id) },
      "SideLetterObligation" => ->(scope, id) { scope.where(side_letter_id: SideLetter.where(capital_commitment_id: id).select(:id)) }
    },
    "CapitalCall" => { "CapitalRemittance" => ->(scope, id) { scope.where(capital_call_id: id) } },
    "CapitalDistribution" => { "CapitalDistributionPayment" => ->(scope, id) { scope.where(capital_distribution_id: id) } }
  }.freeze

  # The switch that shows a child's own screens (mcp_areas.yml), for the types McpRecordLookup does not name
  AREAS = { "KpiReport" => "kpis", "ComplianceDuty" => "compliance" }.freeze

  # Said to the user: "looked on the deal and its investors' rows"
  WORDS = {
    "CapitalCommitment" => "commitments", "InvestorKyc" => "KYCs", "CapitalRemittance" => "call payments", "CapitalDistributionPayment" => "distribution payments",
    "DealInvestor" => "rows on deals", "SideLetterObligation" => "side letter promises", "KpiReport" => "KPI reports", "PortfolioInvestment" => "our investments in it",
    "CapitalCall" => "capital calls", "CapitalDistribution" => "distributions", "Loan" => "loans", "ComplianceDuty" => "compliance duties"
  }.freeze

  # What an investor's papers and notes are counted on, for "which investors have none"
  OF_INVESTOR = %w[CapitalCommitment InvestorKyc CapitalRemittance CapitalDistributionPayment DealInvestor].freeze

  # Of these, the ones that belong to one fund. A KYC and a row on a deal are the investor's own
  OF_FUND = %w[CapitalCommitment CapitalRemittance CapitalDistributionPayment].freeze

  attr_reader :record

  # @param record [ApplicationRecord] already found through McpRecordLookup, so the user may open it
  # @param related [Boolean] false for the record alone
  def initialize(user, record, related: true)
    @user = user
    @record = record
    @related = related
  end

  # @param relation [ActiveRecord::Relation] rows with a polymorphic owner, already in the user's own scope
  # @return [ActiveRecord::Relation] those filed on the record or on anything under it
  def filed(relation)
    owners.map { |type, ids| relation.where(owner_type: type, owner_id: ids) }.reduce(:or)
  end

  # @return [Hash{String => Array<Integer>}] owner type => ids, the record itself first
  def owners
    @owners ||= { own_type => [@record.id] }.merge(children) { |_type, own, under| own | under }
  end

  # @return [Boolean] whether there was more under the record than was read
  def part?
    owners
    @part == true
  end

  # @return [String, nil] said beside the rows when part? is true
  def part_note = ("Only part of what is under #{name} was looked at, as it has more than #{MAX_CHILDREN.to_fs(:delimited)} records: ask about one of them." if part?)

  # @return [String] where it was looked: "Bharat Pension Trust and its commitments, KYCs and rows on deals"
  def looked_on
    kinds = open_children.keys.map { |type| type == "DealInvestor" && @record.is_a?(Deal) ? "investors" : WORDS.fetch(type) }
    kinds.empty? ? name : "#{name} and its #{kinds.to_sentence(last_word_connector: ' and ')}"
  end

  def name = @record.try(:investor_name).presence || @record.try(:name).presence || RecordNames.words_for(@record)

  # How many rows each investor has, on itself or on anything of its own: one query for each kind of record, however many investors.
  # @param relation [ActiveRecord::Relation] rows with a polymorphic owner, in the user's own scope
  # @param fund [Fund, nil] only its own commitments and payments: an investor is often in another fund too, and a paper on that one is not this fund's
  # @return [Hash{Integer => Integer}] investor id => count; an investor with none is not in it
  def self.count_by_investor(relation, investor_ids, fund: nil)
    relation = relation.unscope(:order)
    counts = relation.where(owner_type: "Investor", owner_id: investor_ids).group(:owner_id).count
    OF_INVESTOR.each do |type|
      owned = type.constantize.where(investor_id: investor_ids).select(:id, :investor_id)
      owned = owned.where(fund_id: fund.id) if fund && OF_FUND.include?(type)
      found = relation.where(owner_type: type).joins("INNER JOIN (#{owned.to_sql}) owned ON owned.id = #{relation.klass.table_name}.owner_id")
                      .group("owned.investor_id").count
      counts.merge!(found) { |_id, one, two| one + two }
    end
    counts
  end

  private

  def own_type = @record.class.polymorphic_name

  def open_children
    return {} unless @related && !@user.curr_role_investor?

    @open_children ||= CHILDREN.fetch(own_type, {}).select { |type, _| wanted?(type) && McpAreas.open?(@user, area_of(type)) }
  end

  # An LP has no KPI reports and a portfolio company has no commitments: neither is said as looked at
  def wanted?(type)
    return true unless own_type == "Investor"

    %w[KpiReport PortfolioInvestment].include?(type) ? company? : (!company? || type == "SideLetterObligation" || type == "DealInvestor")
  end

  def company? = @record.category == "Portfolio Company"

  def area_of(type) = AREAS[type] || McpRecordLookup::TYPES.dig(type, :area)

  # Every child's type and id in one UNION query
  def children
    queries = open_children.map { |type, finder| child_sql(type, finder) }
    return {} if queries.empty?

    rows = ActiveRecord::Base.connection.select_rows("#{queries.join(' UNION ')} LIMIT #{MAX_CHILDREN + 1}")
    @part = rows.size > MAX_CHILDREN
    rows.first(MAX_CHILDREN).group_by(&:first).transform_values { |pairs| pairs.map { |_type, id| id.to_i } }
  end

  def child_sql(type, finder)
    model = type.constantize
    scope = finder.call(Pundit.policy_scope(@user, model).unscope(:order, :select, :includes), @record.id)
    # The type is one of our own constants, never something a client sent
    scope.select("#{model.connection.quote(type)} AS owner_type, #{model.table_name}.id AS owner_id").to_sql
  end
end
