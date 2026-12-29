# frozen_string_literal: true

# A deal's money and people, added up on the server (list_deal_pipeline): interest in new shares against the target, what is pending, the gap, and
# what declined, each on its own. The rows must not be added up instead: they can hold investors who declined, existing shares and fees.
#
# A deal's target is for NEW shares. Existing shares are bought from the current holders and a fee is paid on top: neither counts towards it.
class DealPipelineSummary
  INTEREST = "These are amounts investors say they are in for. A deal does not record money signed or paid: say interest, not raised or committed. " \
             "Only new_shares_completed is from investors who have finished."
  PAGE_FIGURE = "The deal page's Committed (Active) card adds up Active investors only, with their existing shares and fees, and cuts it to one decimal, so it can read a little lower. " \
                "It is not the figure to set against the target."
  PARTLY_SEEN = "You can see only some of this deal's investors: these figures cover those only."
  NO_SOURCE = "not recorded"
  Row = Struct.new(:id, :status, :source, :new_shares, :existing, :fee, :total, :value, :step) do
    def declined? = status == DealInvestor::DECLINED
    def completed? = DealPipelineReading::COMPLETED.include?(status)
  end

  def initialize(user:, deal:)
    @user = user
    @deal = deal
  end

  # @return [Hash]
  def call
    { deal: @deal.name, deal_status: @deal.status, closing_date: @deal.end_date, companys_adviser: companys_adviser, target: amount(@deal.amount_cents) }
      .merge(still_in_figures, against_target, declined_figures, valuation,
             { committed_active_on_the_page: amount(rows.select { |row| row.status == "Active" }.sum { |row| row.total.to_d }),
               quiet_after_days: @deal.stagnant_days, investors_at_each_step: by_step, new_shares_by_source: by_source, notes: notes }).compact
  end

  private

  def amount(cents) = DealPipelineReading.money(@deal, cents)

  def rows
    @rows ||= DealPipelineReading.investors(@user, @deal)
                                 .pluck(:id, :status, :source, :primary_amount_cents, :secondary_investment_cents, :fee_cents, :total_amount_cents, :pre_money_valuation_cents, :deal_activity_id)
                                 .map { |values| Row.new(*values) }
  end

  # Kept on each investor's row, and usually the same on all: one name, or each of them
  def companys_adviser = DealPipelineReading.investors(@user, @deal).where.not(company_advisor: [nil, ""]).unscope(:order).distinct.pluck(:company_advisor).to_sentence.presence

  def still_in = @still_in ||= rows.reject(&:declined?)
  def pending = still_in.select { |row| row.status == "Pending" }
  def new_shares(list) = list.sum { |row| row.new_shares.to_d }

  def still_in_figures
    completed = still_in.select(&:completed?)
    { investors_still_in: still_in.size, new_shares_still_in: amount(new_shares(still_in)),
      investors_pending: pending.size, new_shares_pending: amount(new_shares(pending)),
      investors_completed: completed.size, new_shares_completed: amount(new_shares(completed)),
      existing_shares_still_in: amount(still_in.sum { |row| row.existing.to_d }), fees_still_in: amount(still_in.sum { |row| row.fee.to_d }) }
  end

  # How far the new shares are from the target, with and without those who have not said yes
  def against_target
    gap = @deal.amount_cents.to_d - new_shares(still_in)
    figures = gap.negative? ? { over_the_target_by: amount(-gap) } : { still_to_find: amount(gap) }
    return figures if pending.empty?

    without = gap + new_shares(pending)
    figures.merge(still_to_find_if_pending_drop_out: amount([without, 0].max))
  end

  def declined_figures
    declined = rows.select(&:declined?)
    { investors_declined: declined.size, new_shares_declined: amount(new_shares(declined)), new_shares_declined_by_source: (by_source(declined) if declined.any?) }
  end

  # One value only when every investor still in is at the same one; otherwise each row says its own
  def valuation
    values = still_in.map { |row| row.value.to_d }.select(&:positive?).uniq
    return { pre_money_valuation: (values.many? ? "differs by investor: see the rows" : nil) } unless values.one?

    { pre_money_valuation: amount(values.first), valuation_after_if_the_target_is_met: amount(values.first + @deal.amount_cents.to_d) }
  end

  # In the order of the deal's steps
  def by_step
    names = DealActivity.templates(@deal).pluck(:id, :title)
    working = still_in.reject(&:completed?).group_by(&:step)
    names.filter_map { |id, title| { step: title, investors: working[id].size } if working[id] }
  end

  # "Which source brought the most interest?" is of everyone who came, so those who declined are told apart in the same way
  def by_source(list = still_in)
    list.group_by { |row| row.source.presence || NO_SOURCE }
        .map { |source, own| [source, own.size, new_shares(own)] }.sort_by { |source, _, cents| [-cents, source] }
        .map { |source, count, cents| { source: source, investors: count, new_shares: amount(cents) } }
  end

  def notes
    list = [INTEREST, PAGE_FIGURE]
    # Said, not counted: how many are hidden is not this user's to know
    list << PARTLY_SEEN if DealInvestor.where(deal_id: @deal.id).where.not(id: rows.map(&:id)).exists?
    list
  end
end
