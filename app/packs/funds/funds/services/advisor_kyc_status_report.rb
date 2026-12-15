# The "Advisor KYC Status" report: one row per investor advisor + folio, with where that folio's KYC
# stands. Used by its two pages and their Excel downloads (FundsController), and the advisor's dashboard
# widget (funds/widgets/_lp_advisor_kyc_status).
#
# How an advisor reaches a folio: an AccessRight on the fund names the advisor (user_id) and the
# client they act for (entity_id, the LP's own entity); that client's stakeholder record holds the
# commitments; each commitment links its KYC. Nothing records an advisor against one folio, so an
# advisor is listed on every folio the client has in the fund.
#
# Who sees what:
# - fund staff (with a fund) see every advisor of that fund. A row appears only if their own
#   commitment and KYC lists would show its records.
# - an advisor (no fund) sees only their own rows, for all their clients in every fund they have
#   access to. Nothing shows that they would not see by switching into each client in turn. The
#   lists above know one client at a time, so the same conditions are checked here, for all together:
#   an advisor may have 75 clients, and a pass per client would be about 1,000 queries.
class AdvisorKycStatusReport
  include KycDashboardHelper # kyc_agent_status, kyc_result_summary: the KYC agent dashboard's wording

  NO_KYC = "no_kyc".freeze
  NO_COMMITMENT = "no_commitment".freeze
  # KYC Status values in the order they happen, plus the two "nothing to track yet" cases
  KYC_STATUS_LABELS = InvestorKyc.submission_statuses.keys.index_with(&:humanize)
                                 .merge(NO_KYC => "No KYC linked", NO_COMMITMENT => "No commitment yet").freeze
  SUBMITTED = %w[completed verified].freeze
  AGENT_STATUSES = ["Pending", "Successful", "Partially Failed", "Failed", "Expired"].freeze
  # Agent results somebody has to act on
  AGENT_ATTENTION = ["Partially Failed", "Failed", "Expired"].freeze

  Row = Struct.new(:advisor, :advisor_firm, :fund, :investor, :commitment, :kyc, :kyc_status, :agent_status, :agent_result,
                   :extraction, # KycExtractionSummary, or nil without a KYC
                   :access_approved, keyword_init: true) do
    def kyc_status_label
      KYC_STATUS_LABELS.fetch(kyc_status)
    end
  end

  # filters holds only those filled in
  attr_reader :fund, :company_id, :filters

  # company_id: an advisor's own report for one fund company only (the dashboard widget)
  # filters: advisor_entity_id, fund_id, investor_id, kyc_status, agent_status, extraction_status - blank ones are ignored
  def initialize(user:, fund: nil, company_id: nil, filters: {})
    @fund = fund
    @company_id = company_id.presence
    @user = user
    @filters = filters.to_h.compact_blank.with_indifferent_access
  end

  # An advisor's own report, rather than a fund's
  def own_rows_only?
    fund.nil?
  end

  # Starts the report on the client the advisor is switched into (the top bar's choice), as if they had
  # picked that stakeholder. Only when it is exactly one stakeholder of the report: with none the list
  # would be empty, and with several (one per fund company) picking one would hide the others.
  def start_on_current_client
    current = all_rows.map(&:investor).uniq.select { |investor| investor.investor_entity_id == user.entity_id }
    filters[:investor_id] = current.first.id if current.one?
    self
  end

  # What the advisor can do next on a row's KYC: fill it in while it is not yet sent to the fund, or ask
  # for changes when the agent check of a sent one needs attention. nil: nothing for the advisor to do.
  def advisor_action(row)
    return if row.kyc.nil?
    return :complete unless SUBMITTED.include?(row.kyc_status)

    :request_updates if AGENT_ATTENTION.include?(row.agent_status)
  end

  # The advisor's grant on a client, which switching into that client needs
  def grant_id(client_id)
    @grant_ids ||= InvestorAdvisor.where(user_id: user.id).pluck(:entity_id, :id).to_h
    @grant_ids[client_id]
  end

  # The rows after the filters
  def rows
    @rows ||= all_rows.select do |row|
      matches?(:advisor_entity_id, row.advisor_firm&.id) &&
        matches?(:fund_id, row.fund.id) &&
        matches?(:investor_id, row.investor.id) &&
        matches?(:kyc_status, row.kyc_status) &&
        matches?(:agent_status, row.agent_status) &&
        matches?(:extraction_status, row.extraction&.status)
    end
  end

  # Every row the user may see, sorted by firm, advisor, fund, stakeholder, folio
  def all_rows
    @all_rows ||= rights.flat_map { |right| rows_for(right) }.sort_by do |row|
      [row.advisor_firm&.name.to_s.downcase, row.advisor.full_name.downcase, row.fund.name.downcase,
       row.investor.investor_name.to_s.downcase, row.commitment&.folio_id.to_s]
    end
  end

  # [name, id] of the firms in the report, for the filter
  def advisor_firms
    all_rows.filter_map(&:advisor_firm).uniq.map { |firm| [firm.name, firm.id] }
  end

  # Has the KYC document extractor run on any of these KYCs? Its columns, card and filter show only
  # then: for a company that does not use it they would say "Not Run" on every row.
  def extraction_used?
    all_rows.any? { |row| row.extraction&.run? }
  end

  # Company name => [[fund name, id]] of the funds in the report, for the filter: two companies may
  # have funds of the same name
  def funds_by_company
    all_rows.map(&:fund).uniq.group_by { |fund| fund.entity.name }.sort.to_h do |company, funds|
      [company, funds.map { |fund| [fund.name, fund.id] }.sort]
    end
  end

  # Does any of the report's companies run AML checks?
  def aml_used?
    all_rows.map { |row| row.fund.entity }.uniq.any? { |company| company.entity_setting.aml_enabled? }
  end

  # [name, id] of the stakeholders in the report, for the filter
  def stakeholders
    all_rows.map(&:investor).uniq.map { |investor| [investor.investor_name, investor.id] }.sort_by { |name, _| name.to_s.downcase }
  end

  # The cards' figures, over the rows shown. A folio or KYC handled by two advisors counts once.
  # committed is one total per currency: a company's funds may differ in currency.
  def totals
    kycs = rows.select(&:kyc).uniq { |row| row.kyc.id }
    {
      advisors: rows.map { |row| row.advisor.id }.uniq.size,
      committed: committed_by_currency,
      kycs: kycs.size,
      kycs_submitted: kycs.count { |row| SUBMITTED.include?(row.kyc_status) },
      agent_attention: kycs.count { |row| AGENT_ATTENTION.include?(row.agent_status) },
      extraction_review: kycs.count { |row| row.extraction.needs_review? }
    }
  end

  private

  attr_reader :user

  def committed_by_currency
    amounts = rows.filter_map(&:commitment).uniq.map(&:committed_amount)
    amounts.group_by { |amount| amount.currency.iso_code }.sort.map { |_, same_currency| same_currency.sum }
  end

  def matches?(filter, value)
    filters[filter].blank? || filters[filter].to_s == value.to_s
  end

  # The rows of one advisor's access to the fund: one per folio they may be shown on, or a single
  # "no commitment yet" row when the client has none in this fund
  def rows_for(right)
    investors_by_client.fetch([fund_of(right).entity_id, right.entity_id], []).flat_map do |investor|
      # Checked against every commitment, not only the visible ones: a folio the user may not see
      # must not read as "no commitment yet"
      # Always fund + stakeholder together: access to a client's one fund says nothing of their others
      key = [right.owner_id, investor.id]
      next [build_row(right, investor, nil)] if committed_keys.exclude?(key)

      commitments_by_key.fetch(key, []).map { |commitment| build_row(right, investor, commitment) }
    end
  end

  def build_row(right, investor, commitment)
    kyc = kycs_by_id[commitment&.investor_kyc_id]
    report = kyc&.kyc_onboarding_agent_report
    Row.new(advisor: right.user, advisor_firm: right.user.advisor_entity, fund: fund_of(right), investor:, commitment:, kyc:,
            kyc_status: kyc_status_for(commitment, kyc),
            # Nothing for the agent to check without a KYC
            agent_status: (kyc_agent_status(kyc, report) if kyc),
            agent_result: (kyc_result_summary(report) if kyc),
            extraction: (KycExtractionSummary.new(kyc) if kyc),
            access_approved: approved_pairs.include?([investor.id, right.user_id]))
  end

  def kyc_status_for(commitment, kyc)
    return NO_COMMITMENT if commitment.nil?
    return NO_KYC if kyc.nil?
    # The two flags first: submission_status was added later without filling in existing KYCs, so
    # thousands of verified ones still read "not_sent" there. It is only needed for the earlier stages.
    return "verified" if kyc.verified
    return "completed" if kyc.completed_by_investor

    kyc.submission_status
  end

  # The advisors' access rights on the report's funds. Investor Advisors only: their grant is on the LP's
  # entity. A Fund Advisor (same InvestorAdvisor model) is granted on the fund's own company and is
  # left out by comparing the two. Not decided by InvestorAdvisor#kind, which goes by role: the
  # advisor import's blank-roles default (employee,investor) makes it call real LP advisors Fund Advisors.
  def rights
    @rights ||= begin
      scope = AccessRight.where(owner_type: "Fund").where.not(user_id: nil)
      scope = own_rows_only? ? scope.where(user_id: user.id, entity_id: granted_client_ids) : scope.where(owner_id: fund.id)
      # A right on a deleted fund or on a snapshot has no owner here, so an advisor's report leaves it out
      loaded = scope.includes({ owner: { entity: :entity_setting } }, user: :advisor_entity).to_a.select { |right| right.user && fund_of(right) }
      loaded.select! { |right| fund_of(right).entity_id == company_id.to_i } if company_id

      # The grant must still exist: a right left behind after the advisor was removed is not an advisor
      grants = InvestorAdvisor.where(user_id: loaded.map(&:user_id), entity_id: loaded.map(&:entity_id)).pluck(:user_id, :entity_id).to_set
      loaded.select { |right| fund_of(right).entity_id != right.entity_id && grants.include?([right.user_id, right.entity_id]) && open_to_user?(right) }
            .uniq { |right| [right.owner_id, right.user_id, right.entity_id] }
    end
  end

  # The report's own fund first: it may be a snapshot, which right.owner would not find
  def fund_of(right)
    fund || right.owner
  end

  # An advisor's report: only clients the fund's company has approved them for. Company and client
  # together: one company's approval says nothing about another's.
  def open_to_user?(right)
    !own_rows_only? || approved_clients.include?([fund_of(right).entity_id, right.entity_id])
  end

  # [fund company id, client company id] the advisor is approved for
  def approved_clients
    @approved_clients ||= InvestorAccess.approved.where(user_id: user.id, investor_entity_id: granted_client_ids)
                                        .distinct.pluck(:entity_id, :investor_entity_id).to_set
  end

  # The client companies whose grant would let this advisor see folios after switching into them
  def granted_client_ids
    @granted_client_ids ||= InvestorAdvisor.where(user_id: user.id).includes(:entity).select do |grant|
      InvestorAdvisorPolicy.new(user, grant).kyc_status_all_clients?
    end.map(&:entity_id)
  end

  # [fund company id, client company id] => the client's stakeholder records in that company
  def investors_by_client
    @investors_by_client ||= Investor.where(entity_id: rights.map { |right| fund_of(right).entity_id }.uniq,
                                            investor_entity_id: rights.map(&:entity_id).uniq)
                                     .group_by { |investor| [investor.entity_id, investor.investor_entity_id] }
  end

  def investor_ids
    @investor_ids ||= investors_by_client.values.flatten.map(&:id)
  end

  def fund_ids
    @fund_ids ||= rights.map(&:owner_id).uniq
  end

  # [fund_id, investor_id] of every stakeholder with a folio in the fund
  def committed_keys
    @committed_keys ||= CapitalCommitment.where(fund_id: fund_ids, investor_id: investor_ids)
                                         .distinct.pluck(:fund_id, :investor_id).to_set
  end

  # The folios the user may see. One whose KYC they may not see is left out whole, rather than shown
  # as if it had no KYC.
  def commitments_by_key
    @commitments_by_key ||= visible(CapitalCommitment).where(fund_id: fund_ids, investor_id: investor_ids).includes(:fund)
                                                      .select { |commitment| kyc_visible?(commitment) }
                                                      .group_by { |commitment| [commitment.fund_id, commitment.investor_id] }
  end

  def kyc_visible?(commitment)
    return true if commitment.investor_kyc_id.nil?

    kyc = kycs_by_id[commitment.investor_kyc_id]
    return false if kyc.nil?

    # An advisor's report: the KYC must be the folio's own client's. The KYC list checks this after a switch
    !own_rows_only? || client_of(kyc.investor_id) == client_of(commitment.investor_id)
  end

  # investor id => its [fund company id, client company id]
  def client_of(investor_id)
    @clients ||= investors_by_client.flat_map { |client, investors| investors.map { |investor| [investor.id, client] } }.to_h
    @clients[investor_id]
  end

  def kycs_by_id
    @kycs_by_id ||= visible(InvestorKyc)
                    .where(id: CapitalCommitment.where(fund_id: fund_ids, investor_id: investor_ids).select(:investor_kyc_id))
                    .includes(:kyc_onboarding_agent_report).index_by(&:id)
  end

  # [investor_id, user_id] of the advisors whose stakeholder access is approved
  def approved_pairs
    @approved_pairs ||= InvestorAccess.approved.where(investor_id: investor_ids, user_id: rights.map(&:user_id))
                                      .pluck(:investor_id, :user_id).to_set
  end

  # The user's Pundit scope of a model, as an id subquery: the advisor scopes join through access
  # tables and may return a record several times, which would repeat its row and double its amount
  def visible(klass)
    # An advisor's report: these scopes know only the client switched into. The records are limited by
    # the rights instead (open_to_user?, the fund + stakeholder keys in rows_for, kyc_visible?)
    return klass.where(investor_id: investor_ids) if own_rows_only?

    ids = Pundit.policy_scope!(user, klass).unscope(:order).reselect(klass.arel_table[:id])
    klass.where(id: ids)
  end
end
