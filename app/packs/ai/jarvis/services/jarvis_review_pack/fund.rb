# frozen_string_literal: true

# The pack for "review this fund" (reviews design §3.1 and §3.5, prefix FUND). Reads, as the user and by the fund's id:
#
#   list_fund_ratios          the latest TVPI, DPI, RVPI, IRR and MOIC, and the one before each (same name, earlier end date)
#   explain_ratio_change      what moved a ratio that changed (for at most RATIO_EXPLAINED of them: each one rebuilds the ratio)
#   why_no_fund_ratio         why a ratio is not stored (at most MISSING_EXPLAINED of them)
#   list_capital_calls        calls past their due date, with what is still due and whether they are approved
#   list_portfolio_holdings   held / exited / written off, cost against FMV, unrealised gain, all in the fund's currency
#   list_fund_deadlines       what is overdue and what falls due soon (default window: 30 days back, 90 ahead)
#
# The fund's committed / called / collected / distributed totals are the ones kept on the fund itself (the MCP ontology says not to rebuild
# them); uncalled is worked out here as committed less called. Ratios are never averaged or added across funds: a review is of one fund, and a
# feeder or master fund is named so the reader does not add the two. A snapshot fund (a historical copy) is not reviewable: it reads as missing.
# The ::Fund model is written with the leading colons: inside this namespace a bare Fund would be this class.
class JarvisReviewPack::Fund # rubocop:disable Style/ClassAndModuleChildren
  SECTIONS = ["Capital position", "Performance", "Calls and collections", "Portfolio", "Deadlines"].freeze
  RATIOS = %w[TVPI DPI RVPI IRR MOIC].freeze
  # IRR is stored as XIRR; a firm may add a currency or scenario suffix, which is ignored
  RATIO_NAME = /\A\s*(TVPI|DPI|RVPI|XIRR|IRR|MOIC)\b/i
  PERCENT_RATIOS = %w[IRR].freeze
  RATIO_EXPLAINED = 3
  MISSING_EXPLAINED = 4
  # Ratios last worked out longer ago than this are stale
  STALE_RATIO_DAYS = 100
  # Same as CapitalRemittance#set_status: a balance within 10 of zero is settled
  TOLERANCE = 10
  NAMED = 6
  LIST_LIMIT = 500
  CALL_LIMIT = 100
  UPCOMING_DAYS = 30
  CAUSE_WORDS = { "distributions" => "Distributions paid out", "fmv_new_investments" => "New investments, at cost",
                  "fmv_revalued" => "Holdings revalued or sold", "cash_in_hand" => "Cash in hand", "net_current_assets" => "Net current assets",
                  "formula_adjustments" => "Ratio formula adjustments", "paid_in" => "Capital paid in", "time" => "The passing of time",
                  "calls_and_distributions" => "Calls and distributions between the two dates", "value" => "The value at the later date" }.freeze
  Holding = Struct.new(:company, :status, :cost, :fmv, :gain, :invested, keyword_init: true)

  # @return [::Fund, nil] the fund, only when the user's scope and policy both let them see it; a snapshot (historical copy) reads as missing
  def self.find(user, id)
    number = Integer(id.to_s, exception: false)
    fund = number && Pundit.policy_scope(user, ::Fund).find_by(id: number)
    fund if fund && !fund.snapshot? && Pundit.policy(user, fund).show?
  end

  # @return [String, nil]
  def self.subject_for(user, id)
    fund = find(user, id)
    fund && "fund #{fund.name}"
  end

  def initialize(user:, id:, on_step: nil)
    @user = user
    @id = id
    @on_step = on_step
    @today = Time.zone.today
    @sheet = JarvisReviewPack::Sheet.new(@today)
  end

  # @return [JarvisReviewPack::Pack, nil] nil when the user cannot see the fund or the reading tools are not offered to them
  def build
    @fund = self.class.find(@user, @id)
    return nil unless @fund

    @tools = McpToolBridge.tools_for(user: @user, entity: @user.entity).index_by(&:name)
    return nil unless @tools["list_fund_ratios"] && @tools["list_capital_calls"]

    @currency = @fund.currency
    step("Reading the fund's capital")
    capital_flags
    group_flags
    step("Reading the ratios")
    ratio_flags
    step("Reading calls and collections")
    call_flags
    step("Reading the holdings")
    holding_flags
    step("Reading the deadlines")
    deadline_flags
    JarvisReviewPack::Pack.new(kind: "fund", id: @fund.id, subject: "fund #{@fund.name}", as_of: @today, sections: SECTIONS, facts: @sheet.facts,
                               flags: @sheet.ordered_flags)
  end

  private

  def step(label) = @on_step&.call(label)

  # @return [Hash, Array, nil] the tool's JSON; nil when it refused, failed or is not offered (the pack then says what it could not read)
  def read(name, **args)
    tool = @tools[name]
    return nil unless tool

    parsed = JSON.parse(tool.execute(**args).to_s)
    parsed.is_a?(Hash) && parsed["error"] ? nil : parsed
  rescue JSON::ParserError, KeyError
    nil
  end

  def unread(section, what)
    @sheet.flag("low", section, "#{what} could not be read, so nothing about it was checked.", [@sheet.fact("#{what} read", "No", unit: "text")])
  end

  def cents(value) = (value.to_d / 100).round(2).to_f

  def money(label, value) = @sheet.fact(label, value, unit: "currency", currency: @currency)

  # "₹1,500,000.00" or "-$5.00" -> a number in major units
  def amount(text) = text.to_s.gsub(/[^\d.-]/, "").then { |digits| digits.match?(/\A-?\d*\.?\d+\z/) ? digits.to_d : 0.to_d }

  def date_of(text) = Date.iso8601(text.to_s)

  def others(list) = (" and #{list.size - NAMED} others" if list.size > NAMED)

  # ---- Capital position -----------------------------------------------------------------------------------------------------------

  def capital_flags
    committed = cents(@fund.committed_amount_cents)
    called = cents(@fund.call_amount_cents)
    collected = cents(@fund.collected_amount_cents)
    committed_fact = money("Committed", committed)
    called_fact = money("Called", called)
    collected_fact = money("Collected (verified payments only)", collected)
    uncalled = (committed.to_d - called.to_d).to_f
    uncalled_fact = money("Uncalled (committed less called)", uncalled)
    money("Distributed", cents(@fund.distribution_amount_cents))
    if committed.positive?
      @sheet.fact("Share of commitments called", (called.to_d / committed.to_d * 100).round(2).to_f, unit: "percent")
      @sheet.fact("Share of called capital collected", (collected.to_d / called.to_d * 100).round(2).to_f, unit: "percent") if called.positive?
    end
    if uncalled.negative?
      @sheet.flag("high", SECTIONS[0], "The fund has called more than it was committed. Check the commitments and the calls.",
                  [committed_fact, called_fact, uncalled_fact])
    end
    gap = (called.to_d - collected.to_d).to_f
    return unless gap > TOLERANCE

    gap_fact = money("Called but not yet collected", gap)
    @sheet.flag("low", SECTIONS[0], "Part of the capital called is not yet collected (verified payments only).", [called_fact, collected_fact, gap_fact])
  end

  # A feeder's capital also sits in its master; adding the two double counts it
  def group_flags
    if @fund.master_fund_id
      master = Pundit.policy_scope(@user, ::Fund).find_by(id: @fund.master_fund_id)
      name = master ? master.name : "its master fund"
      fact = @sheet.fact("Master fund of this feeder", name, unit: "text")
      @sheet.flag("low", SECTIONS[0], "This fund is a feeder of #{name}. Its capital also appears in the master's figures, so the two must not be added together.", [fact])
    else
      feeders = Pundit.policy_scope(@user, ::Fund).where(master_fund_id: @fund.id, snapshot: false)
      count = feeders.count
      return if count.zero?

      names = feeders.limit(NAMED).pluck(:name)
      facts = [@sheet.fact("Feeder funds investing in this master", count)]
      facts += names.map { |n| @sheet.fact("Feeder fund: #{n}", n, unit: "text") }
      @sheet.flag("low", SECTIONS[0], "#{count} feeder #{'fund'.pluralize(count)} invest through this master (#{names.join(', ')}). " \
                                      "Its figures already include theirs, so they must not be added together.", facts)
    end
  end

  # ---- Performance ------------------------------------------------------------------------------------------------------------------

  def canonical(name)
    found = name.to_s[RATIO_NAME, 1]&.upcase
    found == "XIRR" ? "IRR" : found
  end

  def ratio_text(name, value)
    return "Not defined" if value.nil?

    PERCENT_RATIOS.include?(name) ? "#{format('%.2f', value)}%" : "#{format('%.2f', value)}x"
  end

  def change_text(name, diff)
    unit = PERCENT_RATIOS.include?(name) ? " percentage points" : "x"
    "#{diff.negative? ? 'down' : 'up'} #{format('%.2f', diff.abs)}#{unit}"
  end

  # A scenario row is a what-if run, not the fund's own figure; the stored default is named "Default"
  def plain_scenario?(row) = row["scenario"].to_s.in?(["", "Default"]) && row["portfolio_scenario"].blank?

  def ratio_flags
    latest = ratio_rows(read("list_fund_ratios", fund_ids: [@fund.id], scope: "latest", limit: 100))
    return unread(SECTIONS[1], "The fund's ratios") unless latest.is_a?(Array)

    rows = latest.select { |r| plain_scenario?(r) && canonical(r["name"]) }.index_by { |r| canonical(r["name"]) }
    present = RATIOS.select { |n| rows[n] }
    missing_flag(RATIOS - present, rows.empty?)
    return if present.empty?

    as_of = rows.values.filter_map { |r| r["end_date"] }.max
    as_of_fact = @sheet.fact("Ratios as of", as_of, unit: "date")
    stale_flag(as_of, as_of_fact)
    moved = []
    present.each do |name|
      row = rows[name]
      value = row["value"]&.to_d
      fact = @sheet.fact("#{name} (latest)", row["display_value"].presence || ratio_text(name, value), unit: "text")
      if value.nil?
        @sheet.flag("medium", SECTIONS[1], "#{name} is not defined on the fund's latest ratio date. It is not zero.", [fact, as_of_fact])
        next
      end
      previous = previous_of(row, name)
      moved << [name, row, value, fact, previous] if previous
    end
    moved.each_with_index { |entry, index| change_flag(*entry, explain: index < RATIO_EXPLAINED) }
  end

  # list_fund_ratios answers {results: [], message:} (not an empty list) when the fund has none stored
  def ratio_rows(answer) = answer.is_a?(Hash) && answer.key?("results") ? answer["results"] : answer

  def previous_of(row, name)
    rows = read("list_fund_ratios", fund_ids: [@fund.id], query: { name_eq: row["name"], end_date_lt: row["end_date"] }, sort: "end_date desc", limit: 5)
    prev = (ratio_rows(rows) || []).find { |r| plain_scenario?(r) && canonical(r["name"]) == name && !r["value"].nil? }
    prev if prev && prev["end_date"].to_s < row["end_date"].to_s
  end

  def change_flag(name, row, value, fact, previous, explain:)
    diff = (value - previous["value"].to_d).round(2)
    return if diff.zero?

    facts = [fact, @sheet.fact("#{name} (previous)", ratio_text(name, previous["value"].to_d), unit: "text"),
             @sheet.fact("Previous #{name} as of", previous["end_date"], unit: "date"),
             @sheet.fact("#{name} change since the previous date", change_text(name, diff), unit: "text")]
    text = "#{name} moved #{change_text(name, diff)} since the previous date."
    out_of_date = false
    if explain
      why = read("explain_ratio_change", fund_id: @fund.id, name: row["name"], from_date: previous["end_date"], to_date: row["end_date"])
      if why.is_a?(Hash)
        cause = CAUSE_WORDS[why["main_cause"].to_s]
        if cause
          facts << @sheet.fact("Main cause of the #{name} change", cause, unit: "text")
          text += " The main cause is: #{cause}."
        end
        out_of_date = why["earlier_ratio_out_of_date"] || why["later_ratio_out_of_date"]
      end
    end
    @sheet.flag(diff.negative? ? "medium" : "low", SECTIONS[1], text, facts)
    return unless out_of_date

    @sheet.flag("medium", SECTIONS[1], "A stored #{name} no longer matches its records, so part of the change is a recompute, not a movement in the fund.", facts.first(2))
  end

  def stale_flag(as_of, as_of_fact)
    days = (@today - date_of(as_of)).to_i
    return if days <= STALE_RATIO_DAYS

    @sheet.flag("medium", SECTIONS[1], "The latest ratios were worked out for a date #{days} days ago.",
                [as_of_fact, @sheet.fact("Days since the ratios' date", days, unit: "days")])
  end

  # A ratio the fund has none of: the tool's own reason, in its own words
  def missing_flag(missing, none_at_all)
    return if missing.empty?

    explained = missing.first(MISSING_EXPLAINED).filter_map do |name|
      why = read("why_no_fund_ratio", fund_id: @fund.id, name: name)
      next unless why.is_a?(Hash) && why["detail"].present?

      @sheet.fact("Why there is no #{name}", clip(why["detail"], 300), unit: "text")
    end
    count = @sheet.fact("Standard ratios with no stored value", missing.size)
    text = if none_at_all
             "No ratios are stored for this fund."
           else
             "#{missing.join(', ')} #{missing.size == 1 ? 'is' : 'are'} not stored for this fund."
           end
    @sheet.flag(none_at_all ? "high" : "medium", SECTIONS[1], text, [count] + explained)
  end

  # Cuts a tool's text at the last sentence that fits, else at a word, and says it was cut
  def clip(text, limit)
    text = text.to_s.squish
    return text if text.length <= limit

    head = text[0, limit - 1]
    sentence = head[/\A.*[.!?](?=\s)/m]
    sentence && sentence.length > limit / 2 ? sentence : "#{head[/\A.*(?=\s)/m] || head}…"
  end

  # ---- Calls and collections --------------------------------------------------------------------------------------------------------

  def call_flags
    query = { due_date_lt: @today.iso8601 }
    counted = read("list_capital_calls", fund_ids: [@fund.id], query: query, aggregate: "count")
    listed = read("list_capital_calls", fund_ids: [@fund.id], query: query, sort: "due_date asc", limit: CALL_LIMIT)
    return unread(SECTIONS[2], "The fund's past-due calls") unless listed.is_a?(Array) && counted.is_a?(Hash)

    total = counted["count"].to_i
    calls = listed.map { |c| { name: c["name"].to_s, due: c["due_date"], due_amount: amount(c["due_amount"]), approved: c["approved"] == true } }
                  .select { |c| c[:due] }
    if calls.size < total
      @sheet.flag("low", SECTIONS[2], "Only #{calls.size} of #{total} past-due calls were read; every figure here covers those #{calls.size}.",
                  [@sheet.fact("Past-due calls read for this review", calls.size), @sheet.fact("Calls past their due date", total)])
    end
    overdue_flag(calls.select { |c| c[:approved] && c[:due_amount] > TOLERANCE })
    unapproved_flag(calls.reject { |c| c[:approved] })
  end

  def late_days(call) = (@today - date_of(call[:due])).to_i

  def overdue_flag(calls)
    return if calls.empty?

    calls = calls.sort_by { |c| -c[:due_amount] }
    facts = [@sheet.fact("Calls past due with money still due", calls.size),
             money("Still due on those calls", calls.sum { |c| c[:due_amount] }.to_f),
             @sheet.fact("Days the oldest of them is past due", calls.map { |c| late_days(c) }.max, unit: "days")]
    calls.first(NAMED).each do |c|
      facts << money("#{c[:name]}: still due", c[:due_amount].to_f)
      facts << @sheet.fact("#{c[:name]}: days past the due date", late_days(c), unit: "days")
    end
    @sheet.flag("high", SECTIONS[2], "#{calls.size} approved #{'call'.pluralize(calls.size)} past the due date still #{calls.size == 1 ? 'has' : 'have'} money due. " \
                                     "Named: #{calls.first(NAMED).pluck(:name).join(', ')}#{others(calls)}.", facts)
  end

  def unapproved_flag(calls)
    return if calls.empty?

    calls = calls.sort_by { |c| -late_days(c) }
    facts = [@sheet.fact("Calls past their due date and not approved", calls.size)]
    calls.first(NAMED).each { |c| facts << @sheet.fact("#{c[:name]}: days past the due date", late_days(c), unit: "days") }
    @sheet.flag("high", SECTIONS[2], "#{calls.size} #{'call'.pluralize(calls.size)} passed the due date without being approved. " \
                                     "Named: #{calls.first(NAMED).pluck(:name).join(', ')}#{others(calls)}.", facts)
  end

  # ---- Portfolio -----------------------------------------------------------------------------------------------------------------------

  def holding_flags
    query = { fund_id_eq: @fund.id }
    counted = read("list_portfolio_holdings", query: query, aggregate: "count")
    listed = read("list_portfolio_holdings", query: query, limit: LIST_LIMIT)
    return unread(SECTIONS[3], "The fund's holdings") unless listed.is_a?(Array) && counted.is_a?(Hash)

    total = counted["count"].to_i
    rows = listed.map do |h|
      Holding.new(company: h["portfolio_company"].to_s, status: h["status"].to_s, cost: h["cost_of_remaining"].to_d, fmv: h["fmv"].to_d,
                  gain: h["unrealized_gain"].to_d, invested: h["invested"].to_d)
    end
    count_fact = @sheet.fact("Positions in the fund", total)
    return @sheet.flag("low", SECTIONS[3], "The fund holds no positions yet.", [count_fact]) if total.zero?

    if rows.size < total
      return @sheet.flag("low", SECTIONS[3], "Only #{rows.size} of #{total} positions were read, so no holding totals are given.",
                         [@sheet.fact("Positions read for this review", rows.size), count_fact])
    end
    holding_facts(rows, count_fact)
  end

  def holding_facts(rows, count_fact)
    by = rows.group_by(&:status)
    held = by.fetch("held", [])
    written = by.fetch("written_off", [])
    held_fact = @sheet.fact("Positions still held", held.size)
    @sheet.fact("Positions fully exited", by.fetch("exited", []).size)
    written_fact = @sheet.fact("Positions written off", written.size)
    cost_fact = money("Cost of the positions still held", held.sum(&:cost).round(2).to_f)
    fmv_fact = money("Fair market value of the positions still held", held.sum(&:fmv).round(2).to_f)
    gain = held.sum(&:gain).round(2)
    gain_fact = money("Unrealised gain on the positions still held", gain.to_f)
    @sheet.flag("medium", SECTIONS[3], "The positions still held are valued below their cost.", [held_fact, cost_fact, fmv_fact, gain_fact]) if held.any? && gain.negative?
    written_flag(written, written_fact, count_fact)
    zero_value_flag(held.select { |h| h.fmv.zero? && h.cost.positive? }, held_fact)
  end

  def written_flag(written, written_fact, count_fact)
    return if written.empty?

    facts = [written_fact, count_fact, money("Invested in the written-off positions", written.sum(&:invested).round(2).to_f)]
    facts += written.first(NAMED).map { |h| money("#{h.company}: invested (written off)", h.invested.round(2).to_f) }
    @sheet.flag("medium", SECTIONS[3], "#{written.size} #{'position'.pluralize(written.size)} written off. " \
                                       "Named: #{written.first(NAMED).map(&:company).join(', ')}#{others(written)}.", facts)
  end

  def zero_value_flag(zero, held_fact)
    return if zero.empty?

    facts = [@sheet.fact("Positions held at zero fair market value", zero.size), held_fact]
    facts += zero.first(NAMED).map { |h| money("#{h.company}: cost (held at zero value)", h.cost.round(2).to_f) }
    @sheet.flag("medium", SECTIONS[3], "#{zero.size} #{'position'.pluralize(zero.size)} still held at zero fair market value. " \
                                       "Named: #{zero.first(NAMED).map(&:company).join(', ')}#{others(zero)}.", facts)
  end

  # ---- Deadlines ---------------------------------------------------------------------------------------------------------------------------

  def deadline_flags
    rows = read("list_fund_deadlines", fund_ids: [@fund.id], limit: 50)
    return unread(SECTIONS[4], "The fund's deadlines") unless rows.is_a?(Array)

    rows = rows.select { |d| d["date"] }
    # Overdue capital calls are under Calls and collections already
    overdue = rows.select { |d| d["state"] == "overdue" && d["kind"] != "capital_call" }.sort_by { |d| d["date"] }
    soon = rows.select { |d| d["state"] != "overdue" && date_of(d["date"]) <= @today + UPCOMING_DAYS }.sort_by { |d| d["date"] }
    deadline_flag(overdue, "overdue", "high", "#{overdue.size} #{overdue.size == 1 ? 'deadline is' : 'deadlines are'} overdue and not done")
    deadline_flag(soon, "due soon", "low", "#{soon.size} #{soon.size == 1 ? 'deadline falls' : 'deadlines fall'} due in the next #{UPCOMING_DAYS} days")
  end

  def deadline_flag(list, what, severity, lead)
    return if list.empty?

    facts = [@sheet.fact("Deadlines #{what}", list.size)]
    facts << @sheet.fact("Days looked ahead for deadlines", UPCOMING_DAYS, unit: "days") if what == "due soon"
    list.first(NAMED).each do |d|
      # The title as a text fact too: a date fact's label numbers ("Call 4") are not read, a text fact's value is
      facts << @sheet.fact("Deadline: #{d['title']}", d["title"], unit: "text")
      facts << @sheet.fact("#{d['title']}: date", d["date"], unit: "date")
      facts << @sheet.fact("#{d['title']}: days overdue", (@today - date_of(d["date"])).to_i, unit: "days") if what == "overdue"
    end
    @sheet.flag(severity, SECTIONS[4], "#{lead}. Named: #{list.first(NAMED).pluck('title').join('; ')}#{others(list)}.", facts)
  end
end
