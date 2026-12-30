# My Clients: what an investor advisor's clients have going on, for all clients together. One row per record, in five
# sections. Used by the page and its Excel (MyClientsController) and the dashboard widget.
#
# Access: the clients and records come from AdvisorClientAccess, and every query below matches a record on the client AND
# the opportunity / sale / deal / fund that was granted for that client. So a client's rows are what the advisor sees
# after switching into them, never more. Filters are applied to those rows afterwards, so they can only narrow them.
#
# Each section is read once for all clients: the number of queries does not grow with the number of clients.
class MyClientsReport
  # columns: the headings between the client and the status. In a row's cells amounts are Money, dates are Date and yes/no are
  # true/false: the screen and the Excel each format them.
  Section = Struct.new(:key, :title, :help, :icon, :columns, keyword_init: true)
  SECTIONS = [
    Section.new(key: "interests", title: "Interests", icon: "hand-finger", columns: ["Opportunity", "Amount", "Sent On", "Allocated", "KYC Attached"],
                help: "Interests your clients sent, and whether the firm has approved them."),
    Section.new(key: "open_opportunities", title: "Open Opportunities", icon: "bulb", columns: ["Opportunity", "Smallest Interest", "Last Date"],
                help: "Opportunities shared with you for a client who has not sent an interest yet."),
    Section.new(key: "bids_and_offers", title: "Bids and Offers", icon: "arrows-exchange",
                columns: ["Sale", "Side", "Quantity", "Price", "Verified", "Contract Accepted"],
                help: "Your clients' bids to buy and offers to sell in secondary sales."),
    Section.new(key: "deals", title: "Deals", icon: "briefcase", columns: %w[Deal Stage], help: "Deals your clients are part of, and the stage they are at."),
    Section.new(key: "payments", title: "Payments", icon: "cash", columns: ["Fund", "For", "Amount", "Paid", "Due or Paid On"],
                help: "Capital calls and distributions: everything still open, and the last 12 months of the rest.")
  ].freeze
  PAYMENT_MONTHS = 12
  SETTLED = %w[Paid Overpaid].freeze

  # cells: the values of the section's columns, in order. path: the record's own page
  Row = Struct.new(:section, :investor, :status, :cells, :path, keyword_init: true) do
    def firm
      investor.entity
    end

    def client_id
      investor.investor_entity_id
    end
  end

  attr_reader :filters

  # filters: client_id (the client's company), firm_id (the company whose record it is), section, status. Blank ones are ignored
  def initialize(user:, filters: {})
    @user = user
    @filters = filters.to_h.compact_blank.with_indifferent_access
    @access = AdvisorClientAccess.new(user)
  end

  # Starts on the client the advisor is switched into, when they have any row: with none the list would be empty
  def start_on_current_client
    filters[:client_id] = user.entity_id if all_rows.any? { |row| row.client_id == user.entity_id }
    self
  end

  def rows
    @rows ||= all_rows.select do |row|
      matches?(:client_id, row.client_id) && matches?(:firm_id, row.firm.id) && matches?(:section, row.section) && matches?(:status, row.status)
    end
  end

  # [section, its rows], only those with rows after the filters
  def sections
    by_section = rows.group_by(&:section)
    SECTIONS.filter_map { |section| [section, by_section[section.key]] if by_section.key?(section.key) }
  end

  # Every row the advisor may see, by client and then as each section orders them
  def all_rows
    @all_rows ||= (interests + open_opportunities + bids_and_offers + deals + payments)
                  .sort_by.with_index { |row, index| [row.investor.investor_name.to_s.downcase, index] }
  end

  # The filters' choices, from the rows themselves
  def clients
    all_rows.map { |row| [row.investor.investor_name, row.client_id] }.uniq(&:last).sort_by { |name, _| name.to_s.downcase }
  end

  def firms
    all_rows.map(&:firm).uniq.map { |firm| [firm.name, firm.id] }.sort_by { |name, _| name.to_s.downcase }
  end

  def statuses
    all_rows.map(&:status).uniq.sort
  end

  delegate :grant_id, to: :access

  private

  attr_reader :user, :access

  def matches?(filter, value)
    filters[filter].blank? || filters[filter].to_s == value.to_s
  end

  def urls
    Rails.application.routes.url_helpers
  end

  # [[owner, investor], ...] the advisor may see for these rights: each client with exactly what was granted for it
  def granted_pairs(rights)
    rights.flat_map { |right| access.investors_for(right).map { |investor| [right.owner, investor] } }
  end

  # The records of klass on the granted pairs, as [record, owner, investor]. Both ids are matched together in Ruby: the
  # SQL alone would also return client A's records on something granted only for client B.
  def records_for(pairs, klass, owner_key, scope = klass.all)
    return [] if pairs.empty?

    by_ids = pairs.index_by { |owner, investor| [owner.id, investor.id] }
    scope.where(owner_key => pairs.map { |owner, _| owner.id }.uniq, investor_id: pairs.map { |_, investor| investor.id }.uniq)
         .order(id: :desc).filter_map do |record|
      owner, investor = by_ids[[record.public_send(owner_key), record.investor_id]]
      [record, owner, investor] if owner
    end
  end

  # ── Interests and open opportunities ─────────────────────────────────────────

  def opportunity_pairs
    @opportunity_pairs ||= granted_pairs(access.rights("InvestmentOpportunity"))
  end

  # A withdrawn interest no longer takes part (E28), so its opportunity is open to the client again
  def sent_interests
    @sent_interests ||= records_for(opportunity_pairs, ExpressionOfInterest, :investment_opportunity_id,
                                    ExpressionOfInterest.active.includes(:investment_opportunity))
  end

  def interests
    sent_interests.map do |eoi, opportunity, investor|
      # As the interest's own page: an allocation is the investor's to see once the firm has settled it
      allocated = eoi.allocation_amount if opportunity.allocations_shown_to_investors? && eoi.allocation_amount_cents.positive?
      # Only whether a KYC is attached: before a commitment an advisor cannot open the KYC itself
      Row.new(section: "interests", investor:, status: eoi.approved ? "Approved" : "Waiting for approval",
              cells: [opportunity.name, eoi.amount, eoi.created_at.to_date, allocated, eoi.investor_kyc_id.present?],
              path: urls.expression_of_interest_path(eoi))
    end
  end

  def open_opportunities
    answered = sent_interests.to_set { |eoi, _, _| [eoi.investment_opportunity_id, eoi.investor_id] }
    waiting = opportunity_pairs.select { |opportunity, investor| opportunity.accepting_eois? && answered.exclude?([opportunity.id, investor.id]) }
    # One with an SPV takes no more interests. One query for all of them
    converted = SpvConversion.live.where(investment_opportunity_id: waiting.map { |opportunity, _| opportunity.id }).pluck(:investment_opportunity_id).to_set

    waiting.reject { |opportunity, _| converted.include?(opportunity.id) }.sort_by { |opportunity, _| opportunity.last_date || Date.new(9999) }.map do |opportunity, investor|
      Row.new(section: "open_opportunities", investor:, status: "No interest sent",
              cells: [opportunity.name, opportunity.min_ticket_size, opportunity.last_date], path: urls.investment_opportunity_path(opportunity))
    end
  end

  # ── Secondary sales ──────────────────────────────────────────────────────────

  # A right labelled Buyer opens the client's bids and never their offers, and Seller the reverse, as InterestInvestorPolicy
  # and OfferInvestorPolicy ask. One with no label opens neither.
  def bids_and_offers
    by_side = access.rights("SecondarySale").group_by { |right| right.metadata.to_s.strip.downcase }
    bids = records_for(granted_pairs(by_side.fetch("buyer", [])), Interest, :secondary_sale_id)
    offers = records_for(granted_pairs(by_side.fetch("seller", [])), Offer, :secondary_sale_id)

    bids.map { |bid, sale, investor| sale_row(bid, sale, investor, "Buying", bid.short_listed_status.humanize, urls.interest_path(bid)) } +
      offers.map { |offer, sale, investor| sale_row(offer, sale, investor, "Selling", offer.approved ? "Approved" : "Waiting for approval", urls.offer_path(offer)) }
  end

  def sale_row(record, sale, investor, side, status, path)
    price = Money.from_amount(record.price || 0, sale.entity.currency)
    Row.new(section: "bids_and_offers", investor:, status:, path:,
            cells: [sale.name, side, record.quantity, price, record.verified ? true : false, record.final_agreement ? true : false])
  end

  # ── Deals ────────────────────────────────────────────────────────────────────

  # Only the stage and status: the firm's own notes on the investor (why they declined, next step, tier, lead) are never read
  def deals
    scope = DealInvestor.select(:id, :deal_id, :investor_id, :status, :deal_activity_id).includes(:deal_activity)
    records_for(granted_pairs(access.rights("Deal")), DealInvestor, :deal_id, scope).map do |deal_investor, deal, investor|
      Row.new(section: "deals", investor:, status: deal_investor.status, cells: [deal.name, deal_investor.deal_activity&.title],
              path: urls.deal_investor_path(id: deal_investor.id))
    end
  end

  # ── Payments ─────────────────────────────────────────────────────────────────

  # The client's own rows only, never a call's or distribution's fund-wide figures. The tables are large, so what was settled
  # more than 12 months ago is left out and only the columns shown are read.
  def payments
    pairs = granted_pairs(access.rights("Fund"))
    (remittance_rows(pairs) + distribution_rows(pairs)).sort_by { |row| row.cells.last || Date.new(0) }.reverse
  end

  def remittance_rows(pairs)
    scope = CapitalRemittance.joins(:capital_call).includes(:capital_call)
                             .select("capital_remittances.id, capital_remittances.fund_id, capital_remittances.investor_id, capital_remittances.capital_call_id",
                                     "capital_remittances.call_amount_cents, capital_remittances.collected_amount_cents",
                                     "capital_remittances.status, capital_remittances.verified")
                             .where("capital_remittances.status IS NULL OR capital_remittances.status NOT IN (?) OR capital_calls.due_date >= ?", SETTLED, since)
    records_for(pairs, CapitalRemittance, :fund_id, scope).map do |remittance, fund, investor|
      Row.new(section: "payments", investor:, status: remittance.lp_status.presence || "Pending",
              cells: [fund.name, "Capital call: #{remittance.capital_call.name}", money(remittance.call_amount_cents, fund),
                      money(remittance.collected_amount_cents, fund), remittance.capital_call.due_date],
              path: urls.capital_remittance_path(remittance))
    end
  end

  def distribution_rows(pairs)
    scope = CapitalDistributionPayment.includes(:capital_distribution)
                                      .select(:id, :fund_id, :investor_id, :capital_distribution_id, :net_payable_cents, :completed, :payment_date)
                                      .where("capital_distribution_payments.completed = ? OR capital_distribution_payments.completed IS NULL OR capital_distribution_payments.payment_date >= ?", false, since)
    records_for(pairs, CapitalDistributionPayment, :fund_id, scope).map do |payment, fund, investor|
      payable = money(payment.net_payable_cents, fund)
      Row.new(section: "payments", investor:, status: payment.completed ? "Paid" : "Pending",
              cells: [fund.name, "Distribution: #{payment.capital_distribution&.title}", payable, (payment.completed ? payable : money(0, fund)), payment.payment_date],
              path: urls.capital_distribution_payment_path(payment))
    end
  end

  def money(cents, fund)
    Money.new(cents.to_d, fund.currency)
  end

  def since
    Time.zone.today - PAYMENT_MONTHS.months
  end
end
