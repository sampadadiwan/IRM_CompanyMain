# frozen_string_literal: true

# Calls past their due date with money still to collect: high, naming the two biggest unpaid investors. Always live, whatever the
# window (an overdue call is still a problem tomorrow). The unpaid investors come from the remittances, counted and ranked in SQL.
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
      short = @ctx.scoped(CapitalCall).where("capital_calls.collected_amount_cents < capital_calls.call_amount_cents")
      stale(short.where(due_date: ...(@ctx.today - RECENT_DAYS)))
      calls = short.where(due_date: (@ctx.today - RECENT_DAYS)...@ctx.today).order(due_date: :desc).limit(LIMIT).includes(:fund).to_a
      return if calls.empty?

      @twins = calls.group_by(&:name).select { |_, list| list.size > 1 }.keys

      unpaid = @ctx.scoped(CapitalRemittance).where(capital_call_id: calls.map(&:id)).where.not(status: JarvisBriefingInbox::PAID_STATUSES)
                   .group(:capital_call_id).count
      calls.each { |call| flag(call, unpaid.fetch(call.id, 0)) }
      tile(calls)
      @ctx.ask("Who hasn't paid #{label(calls.first)}?")
      @ctx.ask("Review #{label(calls.first)}")
      @ctx.ask("Draft reminders for #{label(calls.first)}") if @ctx.outbox?
    end

    private

    def stale(scope)
      count = scope.count
      return if count.zero?

      @ctx.flag("low", "Data issues", "#{count} older #{'call'.pluralize(count)} (due before #{@ctx.date(@ctx.today - RECENT_DAYS)}) still #{count == 1 ? 'shows' : 'show'} " \
                                      "money outstanding. If it will not be collected, close #{count == 1 ? 'it' : 'them'} so the figures are right.",
                short: "#{count} old calls look open", kind: "data", key: "calls_stale")
    end

    # "Drawdown 1 is overdue" twice is no use when two funds each have one: the fund goes in when names repeat
    def label(call) = @twins.include?(call.name) ? "#{call.name} of #{call.fund&.name}" : call.name

    def tile(calls)
      totals = calls.group_by { |call| call.fund&.currency }.transform_values { |list| list.sum { |call| call.call_amount_cents - call.collected_amount_cents } }
      @ctx.tile(:overdue, "Overdue", "#{calls.size} #{'call'.pluralize(calls.size)}", sub: "#{@ctx.money_by_currency(totals)} outstanding", tone: "bad")
    end

    def flag(call, unpaid_count)
      left = call.call_amount_cents - call.collected_amount_cents
      who = names(call)
      text = "#{call.name} of #{call.fund&.name} was due #{@ctx.date(call.due_date)} and #{@ctx.money(left, call.fund&.currency)} is still outstanding" \
             "#{" from #{unpaid_count} #{'investor'.pluralize(unpaid_count)}" if unpaid_count.positive?}#{", mainly #{who}" if who.present?}."
      @ctx.flag("high", "Needs you", text, short: "#{label(call)} is overdue", who: "investor",
                                           actions: [["Open #{call.name}", @ctx.paths.capital_call_path(call)]], key: "call_overdue:#{call.id}",
                                           new: @ctx.new_since_marker?(call.due_date.next_day.in_time_zone))
    end

    # The biggest unpaid parts: "Bhavna Shah ₹50.00 L and Chetan Rao ₹40.00 L"
    def names(call)
      rows = @ctx.scoped(CapitalRemittance).where(capital_call_id: call.id).where.not(status: JarvisBriefingInbox::PAID_STATUSES)
                 .where("capital_remittances.call_amount_cents > capital_remittances.collected_amount_cents").order(Arel.sql("capital_remittances.call_amount_cents - capital_remittances.collected_amount_cents DESC"))
                 .limit(NAMED).includes(:investor).to_a
      rows.map do |row|
        "#{row.investor_name.presence || row.investor&.investor_name} #{@ctx.money(row.call_amount_cents - row.collected_amount_cents, call.fund&.currency)}"
      end.to_sentence
    end
  end
end
