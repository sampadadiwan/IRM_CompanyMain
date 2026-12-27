# frozen_string_literal: true

# What borrowers promised and what the firm decided, across all of a fund's loans. Read by the loan_covenants_and_decisions lookup.
# Covenants are LoanCovenantList's rows, as on the Credit screen. Decisions are the loans' credit decisions, with who asked and who decided.
class LoanCovenantsAndDecisions < LoanLookup
  VIEWS = %w[covenants decisions].freeze
  # How covenants are listed: most urgent first (the screen's order), the next test first, or the least room left first
  SORTS = %w[urgent next_test room].freeze
  SHOWS = %w[all waiting same_person].freeze
  FAR = Date.new(9999, 1, 1)

  def covenants(sort)
    list = LoanCovenantList.new(open_loans, user:, on:).current
    rows = sorted(list, sort).map { |row| covenant_row(row) }
    without = open_loans.select { |loan| loan.status == "active" }.map(&:id) - list.map { |row| row.loan.id }
    { fund: fund.name, view: "covenants", **shown(:covenants, rows), loans_with_no_covenant: open_loans.select { |loan| loan.id.in?(without) }.map(&:borrower_name).presence,
      message: ("No covenant is recorded on these loans" if rows.empty?), view_link: "/funds/#{fund.id}/loan_credit" }.compact
  end

  def decisions(show)
    list = every_decision
    chosen = { "waiting" => list.select(&:open?), "same_person" => list.select { |row| same_person?(row) } }.fetch(show, list)
    { fund: fund.name, view: "decisions", showing: show, **shown(:decisions, chosen.map { |row| decision_row(row) }), decisions_in_all: list.size, waiting_for_approval: list.count(&:requested?),
      suggested_by_caphive: list.count(&:suggested?),
      same_person_asked_and_decided: list.count { |row| same_person?(row) },
      about_the_same_person: "CapHive lets a person with the Approver role approve what they asked for. It is a fact to look at, not a breach",
      covers: "Credit decisions on loans. The approval of loan terms and of period closes isn't in this list", message: ("No credit decision is recorded" if list.empty?) }.compact
  end

  private

  def open_loans = @open_loans ||= loans.reject { |loan| loan.status == "closed" }

  # ---------- Covenants ----------

  def sorted(list, sort)
    case sort
    when "next_test" then list.sort_by { |row| [row.covenant.next_test_on || FAR, row.loan.borrower_name, row.covenant.id] }
    # Without a figure there is no room to compare, so those come last
    when "room" then list.sort_by { |row| [room_percent(row) || Float::INFINITY, row.loan.borrower_name, row.covenant.id] }
    else list
    end
  end

  def covenant_row(row)
    covenant = row.covenant
    latest = row.latest
    figure = ->(value) { LoanCovenantLimit.text(value, covenant.unit, row.loan.currency) }
    { **loan_name(row.loan),
      covenant: covenant.name, promise: loan_text(covenant.plain_words), state: loan_words.loan_covenant_state(row),
      limit: ("#{LoanCovenantLimit::COMPARES[covenant.compare]} #{figure.call(loan_words.loan_covenant_level(row).limit)}" if covenant.kind == "figure"),
      latest_result: (figure.call(latest.value) if latest&.value), tested_on: latest&.test_on, room: room_words(row, figure), room_percent_of_limit: room_percent(row),
      fix_by: (latest.fix_by if latest&.result == "breach"), waived_to: (latest.waived_until if row.state == "waived"), waiver_waiting_for_approval: (true if row.waiver&.requested?),
      no_result_for: row.gaps.map(&:test_on).sort.presence, next_test_on: covenant.next_test_on, days_to_next_test: covenant.next_test_on && (covenant.next_test_on - on).to_i,
      **limit_change(covenant, latest, figure), breaches_so_far: results[[covenant.id, "breach"]], tests_so_far: results.sum { |(id, _), count| id == covenant.id ? count : 0 },
      view_link: loan_link(row.loan, "credit-tab") }.compact
  end

  # Below zero is how far outside the limit
  def room(row)
    test = row.latest
    return if row.covenant.kind != "figure" || test&.value.nil? || test.limit_used.nil?

    row.covenant.compare == "at_most" ? test.limit_used - test.value : test.value - test.limit_used
  end

  def room_percent(row)
    left = room(row)
    left && row.latest.limit_used.positive? ? (left * 100 / row.latest.limit_used).round(1).to_f : nil
  end

  # "1.1x of room left", "0.1x over the limit"
  def room_words(row, figure)
    left = room(row) or return
    return "Exactly at the limit" if left.zero?
    return "#{figure.call(left)} of room left" if left.positive?

    "#{figure.call(left.abs)} #{row.covenant.compare == 'at_most' ? 'over' : 'under'} the limit"
  end

  # The limit can change on a date agreed at the start: the next test may use another one than the last did
  def limit_change(covenant, latest, figure)
    return {} if covenant.kind != "figure" || covenant.next_test_on.nil? || latest&.limit_used.nil?

    upcoming = LoanCovenantLimit.on(covenant, covenant.next_test_on).limit
    upcoming == latest.limit_used ? {} : { limit_at_next_test: figure.call(upcoming) }
  end

  # { [covenant id, result] => how many }, the results a correction replaced left out
  def results
    @results ||= LoanCovenantTest.counting.joins(:loan_covenant).where(loan_covenants: { loan_id: open_loans.map(&:id) }).group(:loan_covenant_id, :result).count
  end

  # ---------- Decisions ----------

  # Newest first. The rows get their loan from the list above, so none is read again
  def every_decision
    @every_decision ||= begin
      by_id = loans.index_by(&:id)
      LoanCreditDecision.where(loan_id: by_id.keys).order(id: :desc).preload(:requested_by, :decided_by).to_a.each { |row| row.association(:loan).target = by_id[row.loan_id] }
    end
  end

  # Only what somebody approved: turning down one's own request is not a decision to look at
  def same_person?(row) = row.approved? && row.requested_by_id.present? && row.requested_by_id == row.decided_by_id

  def decision_row(row)
    currency = row.loan.currency
    { **loan_name(row.loan),
      decision: row.label, status: row.status_label, applies_from: row.effective_on, **GetLoanTool.decision_amount(row, currency),
      agreed: (row.restructure_words if row.restructure?), asked_for_by: row.requested_by&.full_name || ("CapHive (a suggestion)" if row.suggested?), asked_on: row.requested_at&.to_date,
      decided_by: row.decided_by&.full_name, decided_on: row.decided_at&.to_date, same_person: (true if same_person?(row)),
      days_waiting: ((on - (row.requested_at || row.created_at).to_date).to_i if row.open?), reason: loan_text(row.reason), view_link: loan_link(row.loan, "credit-tab") }.compact
  end
end
