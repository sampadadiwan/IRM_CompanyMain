# frozen_string_literal: true

# Approved calls past their due date with money still owed: high, naming the two biggest unpaid investors. Always live, whatever the
# window (an overdue call is still a problem tomorrow). What is owed, and by whom, is CapitalRemittance.late: the same rule as Jarvis's
# lookups, so the brief and "who is late?" always say the same amount (money received and not verified yet is not owed).
module JarvisBrief
  class OverdueCalls
    LIMIT = 10
    NAMED = 2
    # A call still short this long after its due date is a ledger left open, not this morning's chase (prod firms carry 2018 calls that were
    # never closed): those are one Data issues line, the recent ones are Needs you, newest first
    RECENT_DAYS = 180

    def self.call(ctx) = new(ctx).call

    def initialize(ctx) = @ctx = ctx

    def call
      @owed = @ctx.late_cents_by_call.merge(not_issued)
      return if @owed.empty?

      calls = @ctx.scoped(CapitalCall).where(id: @owed.keys).order(due_date: :desc).includes(:fund).to_a
      return if calls.empty?

      # The tile covers every late call, old ones too: it is the total "how much is overdue?" answers with
      tile(calls)
      recent, old = calls.partition { |call| call.due_date >= @ctx.today - RECENT_DAYS }
      @twins = calls.group_by(&:name).select { |_, list| list.size > 1 }.keys
      stale(old) if old.any?
      needs_you(recent.first(LIMIT)) if recent.any?
    end

    private

    # An approved call with no remittances issued yet is owed in full: only the call itself says how much (E431)
    def not_issued
      @ctx.scoped(CapitalCall).where(approved: true, due_date: ...@ctx.today)
          .where("NOT EXISTS (?)", CapitalRemittance.where("capital_remittances.capital_call_id = capital_calls.id").select(:id))
          .pluck(:id, :call_amount_cents, :collected_amount_cents)
          .to_h { |id, called, collected| [id, called.to_d - collected.to_d] }
          .select { |_, cents| cents > CapitalRemittance::LATE_ALLOWANCE_CENTS }
    end

    def needs_you(calls)
      unpaid = @ctx.late_remittances.where(capital_call_id: calls.map(&:id)).group(:capital_call_id).distinct.count(:investor_id)
      calls.each { |call| flag(call, unpaid.fetch(call.id, 0)) }
      @ctx.ask("Who hasn't paid #{label(calls.first)}?")
      @ctx.ask("Review #{label(calls.first)}", extra: true)
      @ctx.ask("Draft reminders for #{label(calls.first)}") if @ctx.outbox?
    end

    # The old ones in one line, with the amount and the biggest of them
    def stale(calls)
      count = calls.size
      biggest = calls.max_by { |call| @owed[call.id] }
      amount = @ctx.money_by_currency(totals(calls))
      named = count == 1 ? "#{biggest.name} of #{biggest.fund&.name}" : "the biggest is #{biggest.name} of #{biggest.fund&.name}, #{owed_money(biggest)}"
      @ctx.flag("low", "Data issues", "#{count} older #{'call'.pluralize(count)} (due before #{@ctx.date(@ctx.today - RECENT_DAYS)}) still #{count == 1 ? 'has' : 'have'} " \
                                      "#{amount} outstanding: #{named}. If it will not be collected, close #{count == 1 ? 'it' : 'them'} so the figures are right.",
                short: "#{amount} is still open on #{count} older #{'call'.pluralize(count)}", kind: "data",
                actions: [["Open #{biggest.name}", @ctx.paths.capital_call_path(biggest)]], key: "calls_stale")
    end

    # "Drawdown 1 is overdue" twice is no use when two funds each have one: the fund goes in when names repeat
    def label(call) = @twins.include?(call.name) ? "#{call.name} of #{call.fund&.name}" : call.name

    def totals(calls) = calls.group_by { |call| call.fund&.currency }.transform_values { |list| list.sum { |call| @owed[call.id] } }

    def owed_money(call) = @ctx.money(@owed[call.id], call.fund&.currency)

    def tile(calls)
      @ctx.tile(:overdue, "Overdue", "#{calls.size} #{'call'.pluralize(calls.size)}", sub: "#{@ctx.money_by_currency(totals(calls))} outstanding", tone: "bad")
    end

    def flag(call, unpaid_count)
      who = names(call)
      text = "#{call.name} of #{call.fund&.name} was due #{@ctx.date(call.due_date)} and #{owed_money(call)} is still outstanding" \
             "#{" from #{unpaid_count} #{'investor'.pluralize(unpaid_count)}" if unpaid_count.positive?}#{", mainly #{who}" if who.present?}."
      @ctx.flag("high", "Needs you", text, short: "#{label(call)} is overdue", who: "investor",
                                           actions: [["Open #{call.name}", @ctx.paths.capital_call_path(call)]], key: "call_overdue:#{call.id}",
                                           new: @ctx.new_since_marker?(call.due_date.next_day.in_time_zone))
    end

    # The biggest unpaid parts: "Bhavna Shah ₹50.00 L and Chetan Rao ₹40.00 L"
    def names(call)
      owed = Arel.sql(CapitalRemittance::OUTSTANDING_CENTS_SQL)
      rows = @ctx.late_remittances.where(capital_call_id: call.id).order(Arel.sql("#{owed} DESC")).limit(NAMED).pluck(:investor_name, :investor_id, owed)
      # Older rows may carry no name of their own: the investor's is read only then
      missing = rows.select { |name, _, _| name.blank? }.pluck(1)
      known = missing.empty? ? {} : Investor.where(id: missing).pluck(:id, :investor_name).to_h
      rows.map { |name, investor_id, cents| "#{name.presence || known[investor_id]} #{@ctx.money(cents, call.fund&.currency)}" }.to_sentence
    end
  end
end
