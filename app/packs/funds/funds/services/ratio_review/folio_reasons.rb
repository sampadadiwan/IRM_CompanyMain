# frozen_string_literal: true

# Why an investor's return is not the fund's, in the records themselves (compare_folio_with_fund). Every investor holds the same companies, so
# the reason is what each paid in for its share of the value: shares of money and of value, calls somebody did not pay in full or was not in,
# a commitment raised later, a payment counted before it was made, and a class that pays no management fee.
#
# FolioVsFund had only the calculators' rules ("the value is read from another place"), which is true and explains nothing (Dec 27, 2026).
# Other investors are named only when the user may open their commitment. The reason typed on a commitment change is never returned.
module RatioReview
  class FolioReasons
    include Formatting

    MAX_NAMES = 5
    # Shares of money and of value closer than this are the same for a reader
    SAME_SHARE = BigDecimal("0.1")
    Folio = Struct.new(:id, :investor, :unit_type, :committed_on)

    # @param commitments [Array<CapitalCommitment>] the investor's folio, or all of them at investor level
    # @param paid_in, companies [Array(Numeric, Numeric)] the investor's cents, then the fund's
    def initialize(user:, fund:, commitments:, end_date:, paid_in:, companies:)
      @user = user
      @fund = fund
      @commitments = commitments
      @end_date = end_date.to_date
      @paid_in = paid_in
      @companies = companies
    end

    # @return [Array<Hash>] { kind:, detail: }, only those that apply
    def call = [share_of_value, own_calls, others_calls, commitment_raised, payment_not_completed, class_without_fee].compact

    private

    def investor = @commitments.first.investor_name
    def ids = @commitments.map(&:id)

    # The heart of it. Not "so it is below the fund": the dates of the payments also count (Silverline, ahead with the larger part of the money)
    def share_of_value
      return unless [@paid_in.last, @companies.last].all? { |cents| cents.to_d.positive? }

      money_share, value_share = [@paid_in, @companies].map { |own, all| own.to_d * 100 / all.to_d }
      return if (money_share - value_share).abs < SAME_SHARE

      { kind: "share_of_value",
        detail: "#{investor} paid in #{format('%.1f', money_share)}% of the fund's money and holds #{format('%.1f', value_share)}% of its companies, which #{money_share > value_share ? 'holds its return back' : 'lifts its return'}. " \
                "The companies are shared by commitment, not by what was paid in" }
    end

    # Approved calls due by the date. Those a dealing date made only settle its subscriptions: nobody else was meant to be in them
    def calls
      settling = DealingDate.where(fund_id: @fund.id).where.not(subscription_call_id: nil).unscope(:order).select(:subscription_call_id)
      @calls ||= CapitalCall.where(fund_id: @fund.id, approved: true, due_date: ..@end_date).where.not(id: settling).unscope(:order).order(:due_date).pluck(:id, :name, :call_date, :due_date)
    end

    # call id => [[commitment id, cents still owed]]
    def owing
      @owing ||= CapitalRemittance.where(capital_call_id: calls.map(&:first)).unscope(:order)
                                  .where("(#{CapitalRemittance::OUTSTANDING_CENTS_SQL}) > ?", CapitalRemittance::LATE_ALLOWANCE_CENTS)
                                  .pluck(:capital_call_id, :capital_commitment_id, Arel.sql(CapitalRemittance::OUTSTANDING_CENTS_SQL)).group_by(&:first)
    end

    def called = @called ||= CapitalRemittance.where(capital_call_id: calls.map(&:first)).unscope(:order).distinct.pluck(:capital_call_id, :capital_commitment_id).to_set

    # Those the user may open, by id
    def visible_folios
      @visible_folios ||= Pundit.policy_scope(@user, CapitalCommitment).where(fund_id: @fund.id).unscope(:order)
                                .pluck(:id, :investor_name, :unit_type, :commitment_date).to_h { |values| [values.first, Folio.new(*values)] }
    end

    # Had a commitment when the call was made and is not in it
    def absent(call)
      id, _name, on, due = call
      visible_folios.values.select { |folio| folio.committed_on && folio.committed_on <= (on || due) && called.exclude?([id, folio.id]) }
    end

    def own_calls
      said = calls.filter_map do |call|
        owed = owing.fetch(call.first, []).select { |_, folio, _| ids.include?(folio) }.sum { |row| row.last.to_d }
        next "#{call.second}: #{money(owed, @fund.currency)} still owed" if owed.positive?

        "not in #{call.second}" if absent(call).any? { |folio| ids.include?(folio.id) }
      end
      { kind: "calls_not_paid_in_full", detail: "#{investor}: #{said.join('; ')}. It still has its full share of the value, which lifts its return" } if said.any?
    end

    # The others' unpaid calls lower the share of everybody who paid
    def others_calls
      said = calls.filter_map do |call|
        part = owing.fetch(call.first, []).filter_map { |_, folio, _| visible_folios[folio]&.investor unless ids.include?(folio) }.uniq
        out = absent(call).reject { |folio| ids.include?(folio.id) }.map(&:investor).uniq
        words = [("not paid in full by #{names(part)}" if part.any?), ("#{names(out)} not in it" if out.any?)].compact
        "#{call.second}: #{words.join('; ')}" if words.any?
      end
      { kind: "others_paid_less", detail: "#{said.join('. ')}. They still share the value by commitment, which takes from those who paid in full" } if said.any?
    end

    def names(list) = list.size > MAX_NAMES ? "#{list.first(MAX_NAMES).join(', ')} and #{list.size - MAX_NAMES} more" : list.to_sentence

    def commitment_raised
      raised = Pundit.policy_scope(@user, CommitmentAdjustment).where(capital_commitment_id: ids, adjustment_type: "Top Up", as_of: ..@end_date).where("commitment_adjustments.amount_cents > 0")
                     .unscope(:order).order(:as_of).pluck(:as_of, :pre_adjustment_cents, :post_adjustment_cents)
      return if raised.empty?

      said = raised.map { |on, before, after| "from #{money(before, @fund.currency)} to #{money(after, @fund.currency)} on #{date(on)}" }
      { kind: "commitment_raised", detail: "#{investor}'s commitment was raised #{said.join(', then ')}. Value is shared by the commitment, so it has a share of gains made before that money came in" }
    end

    def payment_not_completed
      payments = CapitalDistributionPayment.incomplete.where(capital_commitment_id: ids, payment_date: ..@end_date).joins(:capital_distribution).unscope(:order)
                                           .pluck("capital_distributions.title", Arel.sql("capital_distribution_payments.gross_payable_cents - capital_distribution_payments.reinvestment_with_fees_cents"))
      return if payments.empty?

      { kind: "payment_not_completed",
        detail: "#{money(payments.sum { |row| row.last.to_d }, @fund.currency)} to #{investor} (#{payments.map(&:first).uniq.join(', ')}) is not marked completed. The IRR counts it as paid out, DPI and TVPI do not. " \
                "If the money is still in cash the IRR counts it twice and is too high" }
    end

    # Fees are set for each class: one that pays none lifts the fund's figure above that of those who pay
    def class_without_fee
      fees = FundUnitSetting.where(fund_id: @fund.id).unscope(:order).pluck(:name, :management_fee).to_h { |name, fee| [name, fee.to_d] }
      free = fees.select { |_, fee| fee.zero? }.keys
      return if free.empty? || free.size == fees.size

      own_free = free.include?(@commitments.first.unit_type)
      others = visible_folios.values.select { |folio| free.include?(folio.unit_type) && ids.exclude?(folio.id) }.map(&:investor).uniq
      return if others.empty? && !own_free

      detail = own_free ? "#{investor} is in #{@commitments.first.unit_type}, set up with no management fee, which lifts its return" : "#{names(others)} (#{free.to_sentence}) is set up with no management fee, which lifts the fund's figure above that of those who pay it"
      { kind: "class_without_fee", detail: }
    end
  end
end
