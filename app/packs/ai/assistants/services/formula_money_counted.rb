# frozen_string_literal: true

# Calls and payments a rule would count that nobody has approved or verified, up to the last day of a period.
class FormulaMoneyCounted
  Call = Struct.new(:id, :name, :day, :due, :cents)
  Payment = Struct.new(:investor, :call, :cents)

  # Reading any of these takes every call, or every payment, dated by the day
  CALL_READS = %w[capital_remittances call_amount_cents_start_end].freeze
  CALL_VALUES = /@remittances_called\b/
  PAYMENT_READS = %w[capital_remittance_payments].freeze
  PAYMENT_VALUES = /@remittances_collected\b/

  def initialize(data, period)
    @data = data
    @period = period
  end

  def rules_counting_calls = @rules_counting_calls ||= counting(CALL_READS, CALL_VALUES, /approved|verified/)
  def rules_counting_payments = @rules_counting_payments ||= counting(PAYMENT_READS, PAYMENT_VALUES, /verified/)

  # @return [Array<Call>] with what they call from the investors, by day
  def calls_not_approved
    @calls_not_approved ||= remittances.where(capital_calls: { approved: [false, nil] }).group("capital_calls.id", "capital_calls.name", "capital_calls.due_date")
                                       .order(Arel.sql("MIN(capital_remittances.remittance_date)"))
                                       .pluck("capital_calls.id", "capital_calls.name", Arel.sql("MIN(capital_remittances.remittance_date)"), "capital_calls.due_date", Arel.sql("SUM(capital_remittances.call_amount_cents)"))
                                       .map { |id, name, day, due, cents| Call.new(id, name, day&.to_date, due, cents.to_d) }
  end

  # @return [Array<Payment>] by investor and call, the largest first
  def payments_not_verified
    @payments_not_verified ||= paid.where(capital_remittances: { verified: [false, nil] }).joins(capital_remittance: :capital_call)
                                   .group("capital_remittances.investor_name", "capital_calls.name").order(Arel.sql("SUM(capital_remittance_payments.amount_cents) DESC"))
                                   .pluck("capital_remittances.investor_name", "capital_calls.name", Arel.sql("SUM(capital_remittance_payments.amount_cents)"))
                                   .map { |investor, call, cents| Payment.new(investor, call, cents.to_d) }
  end

  # Called by the last day and not received by then: what the balances would hold that is not money yet
  def called_not_received = remittances.sum(:call_amount_cents).to_d - paid.sum(:amount_cents).to_d
  def received_in_period = paid.where(payment_date: @period.dates).sum(:amount_cents).to_d

  def call_words(calls)
    said = calls.first(3).map { |call| "#{call.name}, #{@data.money(call.cents)}, dated #{@data.date(call.day)}#{" and due on #{@data.date(call.due)}" if call.due}" }
    [*said, ("and #{calls.size - 3} more" if calls.size > 3)].compact.join("; ")
  end

  def payment_words(payments)
    said = payments.first(3).map { |payment| "#{payment.investor}, #{@data.money(payment.cents)} for #{payment.call}" }
    [*said, ("and #{payments.size - 3} more" if payments.size > 3)].compact.join("; ")
  end

  private

  # A rule that asks for approval, or for verified money, counts only that
  def counting(calls, values, test)
    @data.book.running.select { |rule| (rule.text.calls?(*calls) || rule.text.mentions?(values)) && !rule.text.mentions?(test) }
  end

  def remittances = @data.visible(CapitalRemittance).where(fund_id: @data.fund.id, remittance_date: ..@period.to).unscope(:order).joins(:capital_call)
  def paid = @data.visible(CapitalRemittancePayment).where(fund_id: @data.fund.id, payment_date: ..@period.to).unscope(:order).joins(:capital_remittance)
end
