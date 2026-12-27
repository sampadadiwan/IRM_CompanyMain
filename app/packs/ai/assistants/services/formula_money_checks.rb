# frozen_string_literal: true

# Money the rules count, or miss: calls nobody has approved, payments not verified, costs typed and shared by no rule, sharing rules nothing is
# typed for, old valuations and missing exchange rates. For the next period a run would be made for.
class FormulaMoneyChecks < FormulaFinding::Check
  private

  def find = [calls, payments, unshared, idle_sharers, valuations, rates]

  def inputs = @inputs ||= FormulaMoneyCounted.new(data, data.next_period)
  def market = @market ||= FormulaMarketData.new(data, data.next_period)

  def calls
    rules = inputs.rules_counting_calls
    return clean!("no rule counts calls that nobody has approved") if rules.empty?

    waiting = inputs.calls_not_approved
    return clean!("#{listed(rules.map(&:name))} would count a call before it is approved; none is waiting by #{data.date(data.next_period.to)}") if waiting.empty?

    finding("calls not approved", "check", "#{listed(rules.map(&:name))} #{rules.one? ? 'counts' : 'count'} every call dated by the last day, approved or not. Today that takes in #{inputs.call_words(waiting)}.",
            rules:, amount: data.money(waiting.sum(&:cents)), affects: "every investor called, in a run to #{data.date(data.next_period.to)}", sure: :likely,
            todo: "Approve the call, or move its date, before the run")
  end

  def payments
    rules = inputs.rules_counting_payments
    return clean!("no rule counts payments that nobody has verified") if rules.empty?

    waiting = inputs.payments_not_verified
    return clean!("#{listed(rules.map(&:name))} would count a payment before it is verified; none is waiting") if waiting.empty?

    finding("payments not verified", "check", "#{listed(rules.map(&:name))} #{rules.one? ? 'counts' : 'count'} every payment recorded, verified or not. Today that takes in #{inputs.payment_words(waiting)}.",
            rules:, amount: data.money(waiting.sum(&:cents)), affects: listed(waiting.map(&:investor)), sure: :likely, todo: "Verify the payments before the run")
  end

  # Of the last period: a cost before that is in the coverage of its own period
  def unshared
    return clean!("no rule shares out typed costs, so none can be missed by one") if book.running.none?(&:shares_typed?)
    return [] unless data.last_period

    period = data.last_period
    lines = data.missed(period)
    left_out = data.left_out(period)
    unsure!("#{listed(left_out)}: taken for #{left_out.one? ? 'a balance or a period total' : 'balances or period totals'} of other entries, not costs, and left out of the costs looked at") if left_out.any?
    return clean!("every cost typed for #{data.period_words(period.dates)} has been shared out") if lines.empty?

    late, unshared = lines.partition(&:late)
    [(cost_finding(unshared, "no rule shares #{unshared.one? ? 'it' : 'them'} out", "Type it as #{shared_types}, or ask CapHive support for a rule that shares this type; then run the period again") if unshared.any?),
     (cost_finding(late, "a rule shares #{late.one? ? 'its type' : 'their types'}, and no investor has a share: probably typed after the run", "Run the period again") if late.any?)]
  end

  def cost_finding(lines, why, todo)
    said = lines.first(MAX_NAMED).map { |line| "#{line.name}, #{data.money(line.cents)}, typed as #{line.type}" }
    said << "and #{lines.size - said.size} more" if lines.size > said.size
    dates = data.period_words(data.last_period.dates)
    finding(lines.first.late ? "costs typed after the run" : "costs no rule shares", "check", "#{said.join('; ')}: #{why}.",
            amount: data.money(lines.sum(&:cents)), affects: "every investor's balance leaves it out, in #{dates}", names: lines.map(&:name), todo:)
  end

  def shared_types = book.running.select(&:shares_by_type?).map(&:name).uniq.first(3).to_sentence(two_words_connector: " or ", last_word_connector: " or ").presence || "a type a rule shares"

  # "Reinvestment Fee" shares nothing when people type "Reinvestment Fees"
  def idle_sharers
    return [] if book.running.none?(&:shares_typed?)

    # Asked of the whole ledger: every type and name ever used in it
    kept = [data.ledger(:entry_type), data.ledger(:name)].map(&:keys)
    idle = book.running.select { |rule| rule.shares_typed? && kept[rule.shares_by_type? ? 0 : 1].exclude?(rule.name.to_s.downcase) }
    return clean!("every rule that shares typed entries has something of that type or name in the ledger") if idle.empty?

    close = idle.filter_map { |rule| (near = kept.flatten.find { |typed| typed.singularize == rule.name.to_s.downcase.singularize }) && "#{rule.name} (entries are typed as #{near})" }
    finding("sharing rules with nothing to share", close.any? ? "check" : "note",
            "#{count(idle.size, 'rule')} #{idle.one? ? 'shares' : 'share'} entries the fund has never had#{": #{listed(close)}" if close.any?}.", rules: idle,
                                                                                                                                                  affects: "nothing today; an entry typed under another spelling is missed", todo: "Check the spelling against how the entries are typed")
  end

  def valuations
    old = market.old_valuations
    return clean!("no company is held, so no valuation is needed") if market.held.empty?
    return clean!("every company held has a valuation within #{market.valuation_days} days of #{data.date(data.next_period.to)}") if old.empty?

    never = old.any? { |company| company.last.nil? }
    finding("old valuations", never ? "problem" : "check", "#{market.valuation_words(old)}, more than #{market.valuation_days} days before #{data.date(data.next_period.to)}. #{market.day_limit_words}",
            affects: "a run uses the old value#{', or none' if never}, for every investor", todo: "Add a valuation before the run")
  end

  def rates
    return clean!("the fund needs no exchange rate") if market.pairs.empty?

    bad = market.pairs.select { |pair| pair.last.nil? || pair.old }
    return clean!("every exchange rate needed is there: #{market.pairs.map(&:words).join('; ')}") if bad.empty?

    finding("exchange rates", bad.any? { |pair| pair.last.nil? } ? "problem" : "check", "#{bad.map(&:words).join('; ')}.",
            affects: "with no rate the run stops; with an old one it uses it", todo: "Add the rate for the last day of the period")
  end
end
