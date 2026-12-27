# frozen_string_literal: true

# Old periods that would not come out the same if they were run again: the rules use today's shares and commitments, and an investor joined or
# changed a commitment after that period ended. Worked out from stored dates; nothing is run.
class FormulaPastPeriods < FormulaFinding::Check
  SHARE = %w[percentage].freeze
  COMMITTED = %w[committed_amount_cents folio_committed_amount_cents committed_amount].freeze
  MAX_PERIODS = 12

  private

  def find
    shares, commitments = [SHARE, COMMITTED].map { |reads| book.running.select { |rule| rule.text.calls?(*reads) } }
    return clean!("no rule uses today's shares or commitments, so an old period can be run again") if (shares + commitments).empty?

    # The last period is where a change is expected: running it again is how it is corrected
    past = data.periods.drop(1).reject(&:locked).filter_map { |period| (changes = after(period)).any? && [period, changes] }
    return clean!("every earlier period is locked, or nobody joined or changed a commitment after it") if past.empty?

    # Each group of periods with the same reason is told once
    late, moved = past.partition { |_, changes| changes.any? { |change| change[:kind] == :joined } }
    [(joined(late, shares, commitments) if late.any?), (changed(moved, shares, commitments) if moved.any?)]
  end

  def after(period)
    newcomers = data.folios.select { |folio| folio.joined && folio.joined > period.to }.map { |folio| { kind: :joined, folio:, on: folio.joined } }
    # What was changed after an investor joined: a newcomer's is part of joining
    newcomers + data.commitment_changes.filter_map do |id, on, cents|
      folio = by_id[id]
      { kind: :changed, folio:, on:, cents: cents.to_d } if folio && on > period.to && (folio.joined.nil? || folio.joined <= period.to)
    end
  end

  def by_id = @by_id ||= data.folios.index_by(&:id)

  def joined(periods, shares, commitments)
    newest = periods.first.last.select { |change| change[:kind] == :joined }
    left = 100 - newest.sum { |change| change[:folio].share.to_d }
    who = periods.flat_map(&:last)
    finding("running an old period again", "check", "#{spelt(periods)} would not come out the same: #{listed(who.select { |change| change[:kind] == :joined }.map { |change| "#{change[:folio].investor} joined on #{data.date(change[:on])}" }, 3)}. " \
                                                    "The rules use today's shares, so only #{left.round(2).to_s('F')}% of the costs and values of #{data.period_words(newest_period(periods).dates)} would be shared#{also(who)}.",
            rules: shares + commitments, affects: "every investor, in #{count(periods.size, 'period')} that #{periods.one? ? 'is' : 'are'} not locked", sure: :likely, todo: "Do not run #{periods.one? ? 'it' : 'them'} again; lock #{periods.one? ? 'it' : 'them'}")
  end

  def newest_period(periods) = periods.first.first

  def also(changes)
    said = changed_words(changes)
    said ? "; and #{said}" : ""
  end

  def changed(periods, shares, commitments)
    finding("running an old period again", "check", "#{spelt(periods)} would not come out the same: #{changed_words(periods.flat_map(&:last))}. The shares still add up to 100%, split differently; a fee on the commitment would be on today's amount.",
            rules: shares + commitments, affects: "every investor, in #{count(periods.size, 'period')} that #{periods.one? ? 'is' : 'are'} not locked", sure: :likely, todo: "Do not run #{periods.one? ? 'it' : 'them'} again; lock #{periods.one? ? 'it' : 'them'}")
  end

  # "Priya Raman had ₹5,00,00,000.00 until 30/01/2025 and has ₹7,00,00,000.00 today"
  def changed_words(changes)
    moves = changes.select { |change| change[:kind] == :changed }.uniq { |change| [change[:folio].id, change[:on]] }.group_by { |change| change[:folio] }
    said = moves.map do |folio, list|
      "#{folio.investor} had #{data.money(folio.cents.to_d - list.sum { |change| change[:cents] })} until #{data.date(list.map { |change| change[:on] }.min)} and has #{data.money(folio.cents)} today"
    end
    listed(said, 3)
  end

  def spelt(periods)
    words = periods.map { |period, _| data.period_words(period.dates) }
    words.size > MAX_PERIODS ? "#{words.size} periods, #{words.last} to #{words.first}," : words.reverse.to_sentence
  end
end
