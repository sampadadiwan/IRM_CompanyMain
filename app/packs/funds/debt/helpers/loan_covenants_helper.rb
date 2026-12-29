# ⑤ What the covenant screens say: limits and figures with their unit, the badge, and what to do next.
# Worked examples H47–H53, E43–E46, E50, X34 — openspec/changes/debt-fund-management/business-rules.md#5-credit-covenants-and-ratios--phase-4
module LoanCovenantsHelper
  COVENANT_BADGES = {
    "breach" => %w[danger ti-alert-triangle], "missing" => %w[warning ti-calendar-question], "untestable" => %w[warning ti-help-circle], "due" => %w[info ti-calendar-due],
    "warning" => %w[warning ti-alert-circle], "waived" => %w[secondary ti-file-check], "pass" => %w[success ti-circle-check],
    "not_due" => %w[secondary ti-calendar], "ended" => %w[secondary ti-player-stop]
  }.freeze
  # A promise is kept or broken; only a figure passes or fails a limit
  COVENANT_PROMISE_WORDS = { "document" => { "pass" => "Met", "breach" => "Not met" }, "confirmation" => { "pass" => "Kept", "breach" => "Not kept" } }.freeze
  # Answers in the Record result popup => what each says
  COVENANT_ANSWERS = {
    "figure" => { "figure" => "I have the figure", "untestable" => "Can’t be tested: the figure is missing or can’t be trusted" },
    "document" => { "accepted" => "Accepted: this is the document promised", "broken" => "Not met: it wasn’t sent, or it isn’t what was promised" },
    "confirmation" => { "kept" => "Kept", "broken" => "Not kept", "untestable" => "Can’t be tested: we don’t know yet" }
  }.freeze
  COVENANT_GUIDE = [
    ["A figure was typed wrong, or the audited one is different", "Correct, beside the result"],
    ["The figure is right, but you accept this breach until a date", "Ask for a waiver. An approver decides"],
    ["The agreement’s limit changes from a date", "Edit covenant, then add the new limit"],
    ["The covenant no longer applies", "Stop testing. Its results are kept"]
  ].freeze

  # "4.3x"; money in the units the user picked, as on the other loan screens
  def loan_covenant_figure(covenant, value, currency)
    return loan_money(value * 100, currency) if covenant.unit == "amount" && value

    LoanCovenantLimit.text(value, covenant.unit, currency)
  end

  # "At most 4.0x", or how often a promise is due
  def loan_covenant_limit(covenant, limit, currency)
    return LoanCovenantEditor::FREQUENCIES[covenant.frequency] unless covenant.kind == "figure"

    "#{LoanCovenantLimit::COMPARES[covenant.compare]} #{loan_covenant_figure(covenant, limit, currency)}"
  end

  # The limit the latest result was judged by, or the one the next test will use
  def loan_covenant_level(row)
    latest = row.latest
    return Struct.new(:limit, :warning).new(latest.limit_used, latest.warning_used) if latest&.limit_used

    LoanCovenantLimit.on(row.covenant, row.covenant.next_test_on || Time.zone.today)
  end

  def loan_covenant_warning(covenant, warning, currency)
    "#{covenant.compare == 'at_most' ? 'Warn from' : 'Warn below'} #{loan_covenant_figure(covenant, warning, currency)}" if warning
  end

  # "0.3x of room left", "0.3x over"
  def loan_covenant_room(covenant, value, limit, currency)
    return if value.nil? || limit.nil?

    most = covenant.compare == "at_most"
    room = most ? limit - value : value - limit
    return "Exactly at the limit" if room.zero?

    text = loan_covenant_figure(covenant, room.abs, currency)
    return "#{text} of room left" if room.positive?

    "#{text} #{most ? 'over' : 'short'}"
  end

  # How much of the limit is used, 0 to 100, or nil when a bar would mean nothing
  def loan_covenant_used(covenant, test)
    return unless test&.value&.positive? && test.limit_used&.positive?

    used = covenant.compare == "at_most" ? test.value / test.limit_used : test.limit_used / test.value
    [(used * 100).round, 100].min
  end

  def loan_covenant_result(covenant, test) = COVENANT_PROMISE_WORDS.dig(covenant.kind, test.result) || LoanCovenantList::RESULTS.fetch(test.result)

  def loan_covenant_state(row)
    case row.state
    when "waived" then "Waived to #{l(row.latest.waived_until)}"
    when "due" then "Result due"
    when "not_due" then "Not due"
    when "ended" then "Stopped"
    else loan_covenant_result(row.covenant, row.latest)
    end
  end

  def loan_covenant_badge(state, text)
    colour, icon = COVENANT_BADGES.fetch(state)
    tag.span(safe_join([tag.i(class: "ti #{icon} me-1"), text]), class: "badge bg-#{colour}-subtle text-#{colour}")
  end

  # In a covenant's history: waived while the waiver runs
  def loan_covenant_test_badge(covenant, test)
    return loan_covenant_badge("waived", "Waived to #{l(test.waived_until)}") if LoanCovenantList.waived?(test)

    loan_covenant_badge(test.result, loan_covenant_result(covenant, test))
  end

  # What to do next, as short lines
  def loan_covenant_next(row)
    covenant = row.covenant
    return ["Stopped on #{l(covenant.ended_on)}"] if covenant.ended_on

    lines = [loan_covenant_open_line(row)]
    lines += row.gaps.reject { |gap| gap.id == row.latest&.id }.map { |gap| "Still no result for #{l(gap.test_on)}" }.first(3)
    lines << loan_covenant_next_date(covenant)
    lines.compact
  end

  # What the latest result asks for
  def loan_covenant_open_line(row)
    test = row.latest
    case test&.result
    when "breach" then loan_covenant_breach_line(row)
    when "missing" then "No result for #{l(test.test_on)}. Record it"
    when "untestable" then "No answer for #{l(test.test_on)}: #{test.note}"
    end
  end

  def loan_covenant_breach_line(row)
    test = row.latest
    return "A waiver to #{l(row.waiver.until_on)} is waiting for approval" if row.waiver&.status == "requested"
    return "Waived: #{row.waiver&.reason}" if row.state == "waived"

    ended = "The waiver ended on #{l(test.waived_until)}. " if test.waived_until
    return "#{ended}Agree with the borrower how to fix it" if test.fix_by.nil?

    "#{ended}#{test.fix_by < Time.zone.today ? 'Was to be fixed by' : 'Fix by'} #{l(test.fix_by)}"
  end

  def loan_covenant_next_date(covenant)
    on = covenant.next_test_on
    return if on.nil?
    return "Result due since #{l(on)}" if on < Time.zone.today

    "#{covenant.kind == 'document' ? 'Next due' : 'Next test'} #{l(on)}"
  end

  # A link that opens a popup of loan_covenants/_modal. return_to: "credit" on the fund's Credit screen
  def loan_covenant_link(label, icon, path, colour: "primary", **)
    link_to(path, class: "btn btn-sm btn-outline-#{colour} d-inline-flex align-items-center gap-1 text-nowrap", data: { turbo_frame: "loan_covenant_frame" }, **) do
      safe_join([tag.i(class: "ti #{icon}"), label])
    end
  end

  # Opens the credit decisions' own popup (LoanCreditHelper)
  def loan_covenant_waiver_link(row, return_to: nil)
    loan_credit_link("Ask for a waiver", new_loan_loan_credit_decision_path(row.loan, { kind: "waiver", loan_covenant_test_id: row.latest.id, return_to: }.compact), icon: "ti-file-pencil")
  end

  # A waiver's end date: as asked, or the next test, which is judged afresh
  def loan_covenant_waiver_until(decision)
    next_on = decision.loan_covenant_test.loan_covenant.next_test_on
    decision.until_on || (next_on if next_on && next_on >= Time.zone.today)
  end

  # The date the Record result button is for, or nil when nothing waits for an answer
  def loan_covenant_open_date(row)
    return if row.covenant.ended_on || row.loan.status == "closed"

    row.gaps.map(&:test_on).min || (row.covenant.next_test_on if LoanCovenantRecorder.ready?(row.covenant))
  end

  def loan_covenant_waivable?(row) = row.state == "breach" && row.waiver&.status != "requested" && row.loan.status != "closed"

  # The answer a saved result stands for, to start a correction from
  def loan_covenant_answer(covenant, test)
    return "untestable" if test.result == "untestable"

    case covenant.kind
    when "figure" then "figure"
    when "document" then test.result == "pass" ? "accepted" : "broken"
    else test.result == "pass" ? "kept" : "broken"
    end
  end

  # KPI names this borrower reports, to choose from
  def loan_covenant_kpi_names(loan)
    InvestorKpiMapping.where(entity_id: loan.entity_id, investor_id: loan.portfolio_company_id).unscope(:order).distinct.pluck(:standard_kpi_name).compact_blank.sort
  end

  # ---------- What each popup does ----------

  def loan_covenant_form_summary(covenant, tested)
    fs_action_summary([
      ["blue", "ti-calendar-check", tested ? "Later tests use what you save here" : "It is tested on the dates you choose", "CapHive lists each test when it falls due. A date that passes with no result shows as missing, never as a pass"],
      (["green", "ti-history", "Results already recorded don’t change", "Each keeps the limit it was judged by"] if tested),
      ["amber", "ti-eye", "A breach only suggests Watch", "A person decides. It never puts a loan in default"],
      ["grey", "ti-file-text", "The loan’s terms and payments don’t change", "To change the rate or dates, use Actions › Change terms"]
    ].compact, intro_action: covenant.persisted? ? "Save covenant" : "Add covenant")
  end

  def loan_covenant_end_summary
    fs_action_summary([
                        ["amber", "ti-player-stop", "No more tests are listed", "To test it again later, add it as a new covenant"],
                        ["green", "ti-history", "Every result stays on record", "Shown under Stopped, with your reason in History"],
                        ["grey", "ti-alert-triangle", "It doesn’t excuse a breach", "To accept one until a date, ask for a waiver instead"]
                      ], intro_action: "Stop testing")
  end

  def loan_covenant_record_summary(covenant, replaced)
    if replaced && replaced.result != "missing"
      waiver = "The waiver doesn’t carry over to the new result" if LoanCovenantList.waived?(replaced)
      return fs_action_summary([
        ["amber", "ti-pencil", "The new result counts", "Next tests aren’t affected"],
        ["green", "ti-history", "The old one stays on record", "Marked Replaced, with your reason"],
        (["red", "ti-file-x", waiver, "If it is still a breach, ask for a new one"] if waiver),
        ["grey", "ti-user-check", "No approval is needed", "A waiver is: ask for one if the figure is right but you accept the breach"]
      ].compact, intro_action: "Save result")
    end

    fs_action_summary([
                        ["blue", "ti-scale", covenant.kind == "figure" ? "The figure is compared with the limit on the test date" : "Your answer is the result", "You see the result below before you save"],
                        ["amber", "ti-eye", "A breach only suggests Watch", "A person decides, and it never puts the loan in default"],
                        ["grey", "ti-cash", "The loan’s payments and value don’t change", "No approval is needed. You can correct a mistake later"]
                      ], intro_action: "Save result")
  end
end
