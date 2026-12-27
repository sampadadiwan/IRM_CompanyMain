# frozen_string_literal: true

# The rows under the closing balance of a capital account (CapitalAccountLines): carry and whether the balance has it taken off, the money received, the
# commitment and what is not called of it, and the percentage of the fund's costs that one investor carries.
module CapitalAccountBeside
  private

  # ---- Beside the balance ----------------------------------------------------------------------------------------------------------------

  def carry_rows
    carry = at(carry_name, as_of)
    return [carry_not_known, *stored_rows(:carry)].compact unless carry

    row = { line: carry_name, on_date: cents(carry), source: CapitalAccountStored::STORED, note: "An estimate at that date, not paid. #{carry_taken_off_note}" }
    after = { line: "Closing balance less #{carry_name.downcase}", on_date: cents(closing - carry), source: CapitalAccountLines::WORKED_OUT } if closing && before_carry? && carry.nonzero?
    [row, after, *stored_rows(:carry)].compact
  end

  def carry_not_known
    names = carry_choice.unknown(books.fund.id)
    { line: "Carry", source: "not known", note: "Several carry figures are kept and which one is owed to the manager is not recorded: #{named(names)}. Ask for one with name" } if names.any?
  end

  # Whether the rule of the closing balance reads the carry, however far back. nil when it is not known: a balance or a carry that was uploaded.
  # The rules are only read here, never run
  def before_carry?
    return @before_carry if defined?(@before_carry)

    name = closing_name(as_of)
    @before_carry = !ledger.built_from?(name, carry_name, as_of) if ledger.rules_of?(name, carry_name, as_of)
  end

  def carry_taken_off_note
    case before_carry?
    when true then "The closing balance is before carry: its rule does not take any off"
    when false then "The rule of the closing balance reads the carry, so do not take it off again"
    else "Whether the closing balance already has it taken off is not recorded: say so"
    end
  end

  # The other side of the money in: received when the balance goes by what was called, and called when it goes by what was received
  def other_money_rows
    return received_rows unless follows == :collected

    stored_rows(:called).presence&.map { |row| row.except(:effect) } || [worked_out_row(:called, "Capital called", nil)]
  end

  def received_rows
    own = stored_rows(:collected)
    return own if own.any?

    [{ line: "Capital received", **three(money_sums(:collected)), source: CapitalAccountLines::RECORDS, note: sentence("Verified payments by the day they were paid", CapitalAccountTieOut::RECEIVED[follows]) }]
  end

  def commitment_rows
    ids = books.whole? ? money.committed.keys : books.folios.map(&:id)
    committed = ids.sum(0.to_d) { |id| money.committed.fetch(id, 0.to_d) }
    # The firm may store an unfunded figure of its own: then the names tell the two apart
    label = "Unfunded commitment#{' (committed less called)' if stored_lines(:unfunded).any?}"
    [{ line: "Committed", on_date: cents(committed), source: CapitalAccountLines::RECORDS },
     { line: label, on_date: cents(ids.sum(0.to_d) { |id| money.unfunded(id) }), source: CapitalAccountLines::RECORDS, note: sentence("Committed less called by that date, not less paid", (CapitalAccountMoney::UNMARKED if money.unmarked?), (CapitalAccountInvestors::MOVED if ids.any? { |id| money.moved_since.include?(id) })) },
     *stored_rows(:unfunded).map { |row| row.merge(line: "#{row[:line]} (the firm's own figure)") }]
  end

  # What this investor carries of the costs that are shared out, and since when
  def share_row
    return if books.whole?

    found = ledger.shares(flows_of(:cost).map(&:name).uniq, spans[:start]).reject { |_, _, all| all.zero? }
    return if found.empty?

    of = ->(span) { found.select { |day, *| spans[span].cover?(day) }.then { |list| list.sum { |_, mine, _| mine } * 100 / list.sum { |_, _, all| all } if list.any? } }
    { line: "Share of the fund's other costs", quarter: percent(of[:quarter]), year_to_date: percent(of[:year]), since_inception: percent(of[:start]), source: CapitalAccountLines::WORKED_OUT, note: sentence(share_steps(found), shared_by(of[:quarter])) }
  end

  # "27.91% from 20/03/2024, 23.81% from 20/06/2024"
  def share_steps(found)
    steps = found.map { |day, mine, all| [percent(mine * 100 / all), day] }.chunk_while { |one, other| one.first == other.first }.map(&:first)
    "#{'The latest: ' if steps.size > CapitalAccountLines::MAX_NAMES}#{steps.last(CapitalAccountLines::MAX_NAMES).map { |share, day| "#{share} from #{date(day)}" }.join(', ')}"
  end

  # The commitments give the same percentage: that is what the costs are shared by
  def shared_by(share)
    all = money.committed.values.sum(0.to_d)
    own = money.committed.values_at(*books.folios.map(&:id)).compact.sum(0.to_d)
    return if share.nil? || all.zero? || ((own * 100 / all) - share).abs > 0.01

    "The same as its share of the commitments: #{books.amount(own)} of #{books.amount(all)}"
  end
end
