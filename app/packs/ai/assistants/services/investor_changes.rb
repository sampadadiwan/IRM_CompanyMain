# frozen_string_literal: true

# What changed in investors' commitments, and which holdings passed from one investor to another (investor_positions, view changes).
#
# A transfer is one row naming both sides, and only when the user can see both folios. The two commitment changes it made are in that row, not
# listed again: Seshadri's fall from 10 to 5 crore is a sale, not a cut.
#
# The typed reason on a commitment change is never returned: only its kind, date and amounts.
class InvestorChanges
  include CallReview::Formatting

  KINDS = { "Top Up" => ["commitment raised", "commitment reduced"], "Exchange Rate" => ["restated for the exchange rate", "restated for the exchange rate"] }.freeze
  SUBSCRIPTION = "new subscription"
  TRANSFER = "transfer"
  MAX_ROWS = 100
  COLUMNS = %i[change date fund investor commitment_from commitment_to changed_by calls_made_before seller buyer percent_transferred units_transferred unit_class price_per_unit
               sale_amount our_value_per_unit our_value_as_of price_against_our_value_percent our_value_of_units commitment_transferred seller_commitment_now
               payments_moved payments_moved_for distributions_moved ledger_entries_moved paid_by_seller_itself paid_by_buyer_itself note covers view_link].freeze
  COPIED = "The payments moved were made by the seller: the transfer split them between the two folios, so they are not counted twice in money collected. " \
           "The value of units issued does count the units transferred on both folios"
  SOLD_ON = "One of the two took part in another transfer as well, so what each paid itself and our value at the time are not worked out here"
  Transfer = Struct.new(:id, :fund_id, :from, :to, :percent, :date, :price, :premium, :with_ledger, :left_out, :token)

  # @param data [InvestorPositionFolios]
  # @param investor_ids [Array<Integer>, nil] only changes these investors took part in
  def initialize(user:, data:, investor_ids: nil)
    @user = user
    @data = data
    @investor_ids = investor_ids
  end

  # The newest first
  def rows
    found = (adjustments.map { |values| adjustment_row(*values) } + transfers.map { |transfer| transfer_row(transfer) }).sort_by { |row| [row[:date].to_s, row[:view_link]] }.reverse
    # An empty list would leave open whether anything was looked at
    return [blank.merge(change: "none recorded", note: "No commitment change and no transfer is recorded", covers: @data.covers)] if found.empty?

    found.size > MAX_ROWS ? CutList.new(found.first(MAX_ROWS), total_count: found.size) : found
  end

  private

  def folios = @folios ||= @data.all.index_by(&:id)
  def asked?(*folio_ids) = @investor_ids.nil? || folio_ids.any? { |id| @investor_ids.include?(folios[id].investor_id) }
  def fund(folio) = @data.funds[folio.fund_id]
  def visible(klass) = klass.where(id: Pundit.policy_scope!(@user, klass).unscope(:order).reselect(klass.arel_table[:id]))
  def blank = COLUMNS.index_with(nil)

  # ---- Commitments raised or reduced ------------------------------------------------------------------------------------------------------

  def raw_adjustments
    @raw_adjustments ||= visible(::CommitmentAdjustment).unscope(:order).where(fund_id: @data.funds.keys, adjustment_type: [*KINDS.keys, "Transfer"])
                                                        .pluck(:capital_commitment_id, :adjustment_type, :as_of, :pre_adjustment_cents, :post_adjustment_cents, :amount_cents, :owner_type, :transfer_date)
                                                        .select { |folio_id, *| folios.key?(folio_id) }
  end

  def adjustments = raw_adjustments.select { |folio_id, kind, *| kind != "Transfer" && asked?(folio_id) }.map { |values| values.first(7) }

  def adjustment_row(folio_id, kind, as_of, before, after, cents, owner_type)
    folio = folios[folio_id]
    currency = fund(folio).currency
    # An order in an open-ended fund raises the commitment by itself: nobody changed their mind about it
    raised, reduced = KINDS.fetch(kind)
    change = cents.to_d.negative? ? reduced : raised
    change = SUBSCRIPTION if owner_type == "DealingOrder"
    earlier = @data.calls.select { |call| call.fund_id == folio.fund_id && call.approved && call.called_on && as_of && call.called_on < as_of }.map(&:name) unless change == SUBSCRIPTION
    blank.merge(change:, date: as_of&.iso8601, fund: fund(folio).name, investor: folio.investor, commitment_from: money(before, currency), commitment_to: money(after, currency),
                changed_by: money(cents.to_d.abs, currency), calls_made_before: earlier&.join("; ").presence, covers: @data.covers,
                view_link: commitment_link(folio_id))
  end

  # ---- Transfers --------------------------------------------------------------------------------------------------------------------------

  def all_transfers
    @all_transfers ||= ::FundUnitTransfer.unscope(:order).where(fund_id: @data.funds.keys, status: "completed").order(:transfer_date, :id)
                                         .pluck(:id, :fund_id, :from_commitment_id, :to_commitment_id, :transfer_ratio, :transfer_date, :price, :premium, :transfer_account_entries,
                                                :account_entries_excluded, :transfer_token).map { |values| Transfer.new(*values) }
  end

  # Both folios have to be visible to the user: the row names both investors
  def transfers = @transfers ||= all_transfers.select { |transfer| folios.key?(transfer.from) && folios.key?(transfer.to) && asked?(transfer.from, transfer.to) }

  def facts = @facts ||= TransferFacts.new(user: @user, transfers:)

  # A folio in two transfers: its records were split twice, and the first split can no longer be read from them
  def in_another?(transfer) = all_transfers.any? { |other| other.id != transfer.id && [other.from, other.to].intersect?([transfer.from, transfer.to]) }

  def transfer_row(transfer)
    seller, buyer = folios.values_at(transfer.from, transfer.to)
    tangled = in_another?(transfer)
    blank.merge(change: TRANSFER, date: transfer.date.iso8601, fund: fund(seller).name, seller: seller.investor, buyer: buyer.investor, percent_transferred: transfer.percent,
                unit_class: seller.unit_class, **price_columns(transfer, seller, tangled), **moved_columns(transfer, seller), **paid_columns(transfer, seller, tangled),
                note: tangled ? SOLD_ON : (COPIED if facts.payments(transfer).any?), covers: @data.covers, view_link: commitment_link(seller.id))
  end

  # list_fund_units gives the price of every unit already, so it is no secret from the fund's staff
  def price_columns(transfer, seller, tangled)
    return {} unless McpAreas.open?(@user, "units")

    currency = fund(seller).currency
    price = (transfer.price.to_d + transfer.premium.to_d) * 100
    units = facts.units(transfer)
    sold = { units_transferred: units&.round(4)&.to_s("F"), price_per_unit: money(price, currency), sale_amount: (money(price * units, currency) if units) }
    ours, day = facts.value_per_unit(transfer) unless tangled
    return sold unless ours&.positive?

    sold.merge(our_value_per_unit: money(ours, currency), our_value_as_of: day.iso8601, price_against_our_value_percent: ((price - ours) * 100 / ours).round(1).to_f,
               our_value_of_units: (money(ours * units, currency) if units))
  end

  def moved_columns(transfer, seller)
    currency = fund(seller).currency
    # The buyer's own rise on that day; two transfers to one buyer on a day cannot be told apart
    rises = raw_adjustments.select { |folio_id, kind, *, date| folio_id == transfer.to && kind == "Transfer" && date == transfer.date }
    copies = facts.payments(transfer)
    paid_out = facts.distributions(transfer)
    { commitment_transferred: (money(rises.first[5], currency) if rises.one?), seller_commitment_now: money(seller.committed, currency),
      payments_moved: (money(copies.sum(&:last), currency) if copies.any?), payments_moved_for: copies.map(&:first).uniq.join("; ").presence,
      distributions_moved: paid_out.positive? ? money(paid_out, currency) : "none", ledger_entries_moved: ledger_words(transfer) }
  end

  def ledger_words(transfer)
    return "none" unless transfer.with_ledger

    "#{transfer.percent}% of each of the seller's entries#{", but these in full to both: #{transfer.left_out}" if transfer.left_out.present?}"
  end

  def paid_columns(transfer, seller, tangled)
    return {} if tangled

    moved = facts.payments(transfer).sum(&:last)
    seller_paid, buyer_paid = facts.paid(transfer)
    { paid_by_seller_itself: money(seller_paid + moved, fund(seller).currency), paid_by_buyer_itself: money(buyer_paid - moved, fund(seller).currency) }
  end
end
