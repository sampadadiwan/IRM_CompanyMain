# frozen_string_literal: true

# The pack for "review this fund" (reviews design §3.1 and §3.5, prefix FUND). Reads, as the user and by the fund's id:
#
#   list_fund_ratios          the latest TVPI, DPI, RVPI, IRR and MOIC, and the one before each (same name, earlier end date)
#   explain_ratio_change      what moved a ratio that changed (for at most RATIO_EXPLAINED of them: each one rebuilds the ratio)
#   why_no_fund_ratio         why a ratio is not stored (at most MISSING_EXPLAINED of them)
#   (SQL, as the user) per-LP past-due balances from the remittances of approved calls, called from approved calls only, distributions paid
#   list_portfolio_holdings   held / exited / written off, cost against FMV, unrealised gain, all in the fund's currency
#   list_fund_deadlines       what is overdue and what falls due soon (from a year back to 30 days ahead, capital calls left out)
#
# The fund's committed / called / collected / distributed totals are the ones kept on the fund itself (the MCP ontology says not to rebuild
# them); uncalled is worked out here as committed less called. Ratios are never averaged or added across funds: a review is of one fund, and a
# feeder or master fund is named so the reader does not add the two. A snapshot fund (a historical copy) is not reviewable: it reads as missing.
# The ::Fund model is written with the leading colons: inside this namespace a bare Fund would be this class.
class JarvisReviewPack::Fund # rubocop:disable Style/ClassAndModuleChildren
  include JarvisReviewPack::Configurable

  SECTIONS = ["Capital position", "Performance", "Calls and collections", "Portfolio", "Deadlines"].freeze
  # The fund's own figure is the row with EXACTLY one of these names (the IRR is stored as XIRR). A tracking-currency row ("TVPI (USD)") or a
  # firm's labelled one ("TVPI - Gross", "Net IRR") is a variant: reported separately, never as the fund's main figure
  RATIOS = %w[TVPI DPI RVPI XIRR MOIC].freeze
  RATIO_FAMILY = /\b(TVPI|DPI|RVPI|XIRR|IRR|MOIC)\b/i
  PERCENT_RATIOS = %w[XIRR].freeze
  # A change smaller than this (multiples in x, the XIRR in percentage points) is rounding, not a movement
  MATERIAL_CHANGE = { "XIRR" => 1.0 }.freeze
  MATERIAL_MULTIPLE = 0.05
  VARIANTS_NAMED = 12
  BASIS = "TVPI, RVPI and XIRR are after fees and costs and before carry, at LP level; DPI is what was paid out; MOIC is gross, on the fund's investments"
  RATIO_EXPLAINED = 3
  MISSING_EXPLAINED = 4
  # Ratios last worked out longer ago than this are stale
  # Now setting(:stale_ratio_days), from the firm's review template; the default is in config/jarvis_review_settings.yml
  # Same as CapitalRemittance#set_status: a balance within 10 of zero is settled
  TOLERANCE = 10
  # The same, in cents, for SQL
  TOLERANCE_CENTS = TOLERANCE * 100
  # What an LP still owes, counting only payments the fund has verified (CapitalRemittance#lp_due_amount) and counting every payment recorded
  LP_DUE_SQL = "(capital_remittances.call_amount_cents + capital_remittances.other_fee_cents - " \
               "CASE WHEN capital_remittances.verified THEN capital_remittances.collected_amount_cents ELSE 0 END)"
  RECORDED_DUE_SQL = "(capital_remittances.call_amount_cents + capital_remittances.other_fee_cents - capital_remittances.collected_amount_cents)"
  # Now setting(:names_per_line), from the firm's review template; the default is in config/jarvis_review_settings.yml
  LIST_LIMIT = 500
  DEADLINE_LIMIT = 500
  # Now setting(:upcoming_days), from the firm's review template; the default is in config/jarvis_review_settings.yml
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
    @ratios = {}
    @deadline_rows = { overdue: [], soon: [] }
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
    build_layout
    JarvisReviewPack::Pack.new(kind: "fund", id: @fund.id, subject: "fund #{@fund.name}", as_of: @today, sections: SECTIONS, facts: @sheet.facts,
                               flags: @sheet.ordered_flags, layout: @sheet.layout.to_h)
  end

  private

  def step(label) = @on_step&.call(label)

  # @return [Hash, Array, nil] the tool's JSON; nil when it refused, failed or is not offered (the pack then says what it could not read)
  def read(name, **args)
    tool = @tools[name]
    return nil unless tool

    parsed = JSON.parse(McpToolBridge.split_cut(tool.execute(**args).to_s).first)
    parsed.is_a?(Hash) && parsed["error"] ? nil : parsed
  rescue JSON::ParserError, KeyError
    nil
  end

  def unread(section, what)
    @sheet.flag("low", section, "#{what} could not be read, so nothing about it was checked.", [@sheet.fact("#{what} read", "No", unit: "text")],
                kind: "data", key: "unread_#{what.parameterize(separator: '_')}")
  end

  def fund_path = "/funds/#{@fund.id}"

  def fund_actions = [["Open the fund", fund_path]]

  def cents(value) = (value.to_d / 100).round(2).to_f

  def money(label, value) = @sheet.fact(label, value, unit: "currency", currency: @currency)

  def date_of(text) = Date.iso8601(text.to_s)

  def others(list) = (" and #{list.size - named_limit} others" if list.size > named_limit)

  # ---- Layout ----------------------------------------------------------------------------------------------------------------------
  # What the card shows besides the findings (owner, Dec 19, 2026): worked out here from what the pack already read, never by the model.
  # Whatever could not be read is left out rather than shown as zero.

  def build_layout
    layout = @sheet.layout
    text, tone = verdict_line
    layout.verdict(text, tone: tone)
    capital_tiles(layout)
    overdue_table(layout)
    calls_table(layout)
    deadline_table(layout)
    ratio_trend(layout)
  end

  def fmt_money(amount) = JarvisReviewFormat.money(amount, @currency)

  def due_total = (@past_due_lps || []).sum { |lp| lp[:due] }

  def overdue_deadline_count = @deadline_rows[:overdue].size

  # One sentence: what is owed late, what is overdue, how performance moved. Bad when money or a duty is late, else warn if anything is open
  def verdict_line
    parts = []
    parts << "#{fmt_money(due_total)} is overdue from #{@past_due_lps.size} #{'LP'.pluralize(@past_due_lps.size)}" if @past_due_lps
    parts << "#{overdue_deadline_count} compliance #{'deadline'.pluralize(overdue_deadline_count)} overdue" if overdue_deadline_count.positive?
    parts << tvpi_phrase if tvpi_phrase
    return ["Nothing needs you on this fund today.", "good"] if parts.empty? && open_items.zero?

    text = parts.empty? ? "#{open_items} #{'item'.pluralize(open_items)} to look at." : "#{parts.join(' and ')}."
    [text.upcase_first, @past_due_lps || overdue_deadline_count.positive? ? "bad" : "warn"]
  end

  def tvpi_phrase
    tvpi = @ratios["TVPI"]
    return nil unless tvpi && tvpi[:previous]

    diff = tvpi[:value] - tvpi[:previous]
    return nil if diff.zero?

    "TVPI #{diff.positive? ? 'rose' : 'fell'} on the quarter to #{JarvisReviewFormat.multiple(tvpi[:value])}"
  end

  def open_items = @sheet.flags.count { |flag| flag[:kind] == "issue" }

  def capital_tiles(layout)
    committed = @capital&.dig(:committed)
    called = @capital&.dig(:called)
    if committed
      layout.tile("Committed", fmt_money(committed))
      share = committed.positive? ? "#{JarvisReviewFormat.percent(called / committed * 100)} of committed" : nil
      layout.tile("Called", fmt_money(called), sub: share)
    end
    layout.tile("Distributed", fmt_money(@distributed), sub: ratio_sub("DPI")) if @distributed
    ratio_tile(layout, "TVPI", "TVPI")
    ratio_tile(layout, "IRR", "XIRR")
    layout.tile("Needs you", JarvisReviewFormat.count(open_items), sub: "open items", tone: open_items.zero? ? "good" : "warn")
  end

  # The ratio is the fund's own computed one at a quarter-end, which can lag the money tiles beside it: say which quarter
  def ratio_sub(name)
    ratio = @ratios[name]
    ratio && "#{name} #{ratio_value(name, ratio[:value])} at #{JarvisReviewFormat.date(ratio[:date])}"
  end

  def ratio_value(name, value) = PERCENT_RATIOS.include?(name) ? JarvisReviewFormat.percent(value) : JarvisReviewFormat.multiple(value)

  def ratio_tile(layout, label, name)
    ratio = @ratios[name]
    return unless ratio

    diff = ratio[:previous] && (ratio[:value] - ratio[:previous])
    sub = diff && "#{PERCENT_RATIOS.include?(name) ? JarvisReviewFormat.points(diff) : "#{'+' if diff.positive?}#{JarvisReviewFormat.multiple(diff)}"} on the quarter"
    layout.tile(label, ratio_value(name, ratio[:value]), sub: sub, tone: move_tone(diff))
  end

  def move_tone(diff)
    return "neutral" if diff.nil? || diff.zero?

    diff.positive? ? "good" : "bad"
  end

  # LPs who owe money past the due date, then those who have paid but are not yet verified (the comment says which)
  def overdue_table(layout)
    late = (@past_due_lps || []).map { |lp| lp_row(lp, "Past due #{JarvisReviewFormat.count(late_days(lp[:oldest]))} days", "bad") }
    unverified = (@unverified_lps || []).map { |lp| lp_row(lp, "Paid in full, not yet verified", "warn") }
    rows = late + unverified
    return if rows.empty?

    columns = ["Investor", { label: "Still due", num: true }, { label: "Days past due", num: true }, { label: "Calls", num: true }, "Comment"]
    layout.table("Overdue investors", columns, rows, total: rows.size)
  end

  def lp_row(lp, comment, tone)
    { cells: [lp[:name], fmt_money(lp[:due]), JarvisReviewFormat.count(late_days(lp[:oldest])), JarvisReviewFormat.count(lp[:calls]), comment], tone: tone }
  end

  def calls_table(layout)
    return unless @unapproved_calls

    rows = @unapproved_calls[:rows].map do |id, name, due|
      { cells: [name, JarvisReviewFormat.date(due), JarvisReviewFormat.count(late_days(due)), "Past its due date and not approved"], link: "/capital_calls/#{id}", tone: "warn" }
    end
    layout.table("Open capital calls", ["Call", "Due", { label: "Days late", num: true }, "Comment"], rows, total: @unapproved_calls[:total])
  end

  def deadline_table(layout)
    rows = @deadline_rows[:overdue].map { |d| deadline_row(d, "bad") } + @deadline_rows[:soon].map { |d| deadline_row(d, nil) }
    return if rows.empty?

    layout.table("Upcoming deadlines", %w[Deadline Date When Owner], rows.first(JarvisReviewLayout::ROWS), total: rows.size)
  end

  def deadline_row(deadline, tone)
    date = date_of(deadline["date"])
    days = (date - @today).to_i
    when_text = days.negative? ? "#{-days} days overdue" : "in #{days} days"
    { cells: [deadline["title"], JarvisReviewFormat.date(date), when_text, deadline["owner"].presence || "Not assigned"], tone: tone }.compact
  end

  # Only the two quarter-end values the pack already read: a line of two points, so it shows direction and not more
  def ratio_trend(layout)
    tvpi = @ratios["TVPI"]
    return unless tvpi && tvpi[:previous]

    points = [[JarvisReviewFormat.date(tvpi[:previous_date]), tvpi[:previous]], [JarvisReviewFormat.date(tvpi[:date]), tvpi[:value]]]
    layout.trend("TVPI by quarter", points, suffix: "x")
  end

  # ---- Capital position -----------------------------------------------------------------------------------------------------------

  def capital_flags
    committed = cents(@fund.committed_amount_cents)
    called = cents(called_cents)
    @capital = { committed: committed, called: called }
    collected = cents(@fund.collected_amount_cents)
    committed_fact = money("Committed", committed)
    called_fact = money("Called (approved calls only)", called)
    money("Collected (verified payments only)", collected)
    uncalled = (committed.to_d - called.to_d).to_f
    uncalled_fact = money("Uncalled (committed less called)", uncalled)
    @sheet.fact("Share of commitments called", (called.to_d / committed.to_d * 100).round(2).to_f, unit: "percent") if committed.positive?
    if uncalled.negative?
      @sheet.flag("high", SECTIONS[0], "The fund has called more than it was committed. That can be right where recallable or recycled distributions are called " \
                                       "again; check the commitments and the calls.", [committed_fact, called_fact, uncalled_fact],
                  key: "over_called", actions: fund_actions)
    end
    distribution_flags
  end

  # Called is the remittances of APPROVED calls only: the fund's own counter also counts the remittances of calls still in draft
  def called_cents
    calls = Pundit.policy_scope(@user, ::CapitalCall).where(fund_id: @fund.id, approved: true).select(:id)
    Pundit.policy_scope(@user, ::CapitalRemittance).where(fund_id: @fund.id, capital_call_id: calls).sum(:call_amount_cents)
  end

  # The fund's distribution counter is gross and counts payments not yet made and distributions not yet approved: shown as "gross declared",
  # next to the net paid (completed payments of approved distributions) and what is declared but still unpaid
  def distribution_flags
    money("Distributed, gross declared (includes payments not yet made)", cents(@fund.distribution_amount_cents))
    approved = Pundit.policy_scope(@user, ::CapitalDistribution).where(fund_id: @fund.id, approved: true).select(:id)
    payments = Pundit.policy_scope(@user, ::CapitalDistributionPayment).where(fund_id: @fund.id, capital_distribution_id: approved)
    @distributed = cents(payments.where(completed: true).sum(:net_payable_cents))
    money("Distributed, net paid (completed payments)", @distributed)
    unpaid = payments.where(completed: false)
    count = unpaid.count
    return if count.zero?

    amount_fact = money("Declared and approved, not yet paid (net)", cents(unpaid.sum(:net_payable_cents)))
    count_fact = @sheet.fact("Distribution payments declared and not yet completed", count)
    late = unpaid.where(payment_date: ...@today).count
    return if late.zero?

    @sheet.flag("medium", SECTIONS[0], "#{late} approved distribution #{'payment'.pluralize(late)} #{late == 1 ? 'is' : 'are'} past the payment date and not completed.",
                [@sheet.fact("Payments past their date and not completed", late), count_fact, amount_fact],
                key: "distribution_payments_late", actions: [["Open distributions", "/capital_distributions"]])
  end

  # A feeder's capital also sits in its master; adding the two double counts it
  def group_flags
    if @fund.master_fund_id
      master = Pundit.policy_scope(@user, ::Fund).find_by(id: @fund.master_fund_id)
      name = master ? master.name : "its master fund"
      fact = @sheet.fact("Master fund of this feeder", name, unit: "text")
      @sheet.flag("low", SECTIONS[0], "This fund is a feeder of #{name}. Its capital also appears in the master's figures, so the two must not be added together.", [fact],
                  kind: "info", key: "feeder_of_master")
    else
      feeders = Pundit.policy_scope(@user, ::Fund).where(master_fund_id: @fund.id, snapshot: false)
      count = feeders.count
      return if count.zero?

      names = feeders.limit(named_limit).pluck(:name)
      facts = [@sheet.fact("Feeder funds investing in this master", count)]
      facts += names.map { |n| @sheet.fact("Feeder fund: #{n}", n, unit: "text") }
      @sheet.flag("low", SECTIONS[0], "#{count} feeder #{'fund'.pluralize(count)} invest through this master (#{names.join(', ')}). " \
                                      "Its figures already include theirs, so they must not be added together.", facts, kind: "info", key: "master_has_feeders")
    end
  end

  # ---- Performance ------------------------------------------------------------------------------------------------------------------

  def exact_name(name) = name.to_s.strip.upcase.then { |n| RATIOS.include?(n) ? n : nil }

  # The ratio a variant row belongs to ("Net IRR" and "XIRR (USD)" are IRR variants, found under XIRR)
  def family(name) = name.to_s[RATIO_FAMILY, 1]&.upcase&.then { |n| n == "IRR" ? "XIRR" : n }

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
    latest = ratio_rows(read("list_fund_ratios", fund_ids: [@fund.id], scope: "latest", limit: 200))
    return unread(SECTIONS[1], "The fund's ratios") unless latest.is_a?(Array)

    plain = latest.select { |r| plain_scenario?(r) && family(r["name"]) }
    rows = plain.select { |r| exact_name(r["name"]) }.index_by { |r| exact_name(r["name"]) }
    variants = plain.reject { |r| exact_name(r["name"]) }
    variant_facts(variants)
    present = RATIOS.select { |n| rows[n] }
    missing_flag(RATIOS.reject { |n| rows[n] || variants.any? { |v| family(v["name"]) == n } }, rows.empty? && variants.empty?)
    return if present.empty?

    @sheet.fact("Basis of the ratios", BASIS, unit: "text")
    as_of = rows.values.filter_map { |r| r["end_date"] }.max
    as_of_fact = @sheet.fact("Ratios as of", as_of, unit: "date")
    stale_flag(as_of, as_of_fact)
    predate_flag(as_of, as_of_fact)
    moved = []
    unmatched = []
    present.each do |name|
      row = rows[name]
      value = row["value"]&.to_d
      fact = @sheet.fact("#{name} (latest)", ratio_text(name, value&.round(2)), unit: "text")
      if value.nil?
        @sheet.flag("medium", SECTIONS[1], "#{name} is not defined on the fund's latest ratio date. It is not zero.", [fact, as_of_fact],
                    kind: "data", key: "ratio_undefined_#{name.downcase}")
        next
      end
      previous = previous_of(row, name)
      @ratios[name] = { value: value.round(2), date: row["end_date"], previous: previous&.dig("value")&.to_d&.round(2), previous_date: previous&.dig("end_date") }
      previous ? moved << [name, row, value, fact, previous] : unmatched << name
    end
    quarter_gap_flag(unmatched, row_date: rows.values.filter_map { |r| r["end_date"] }.max)
    moved.each { |entry| change_flag(*entry) }
    @moves.to_a.sort_by { |m| -m[:size] }.each_with_index { |move, index| move_flag(move, explain: index < RATIO_EXPLAINED) }
  end

  # Tracking-currency and labelled rows (TVPI (USD), TVPI - Gross, Net IRR): shown apart, each under its own name, never as the fund's figure
  def variant_facts(variants)
    return if variants.empty?

    facts = [@sheet.fact("Variant ratios stored (tracking currency or labelled)", variants.size)]
    variants.sort_by { |v| v["name"].to_s }.first(VARIANTS_NAMED).each do |v|
      kind = v["name"].to_s[/\(([A-Za-z]{3})\)\s*\z/, 1]&.then { |c| "tracking currency #{c.upcase}" } || "labelled variant"
      facts << @sheet.fact("Variant ratio: #{v['name']}", "#{v['display_value'].presence || ratio_text(family(v['name']), v['value']&.to_d)} as of #{v['end_date']}, #{kind}", unit: "text")
    end
    @sheet.flag("low", SECTIONS[1], "#{variants.size} other #{'ratio'.pluralize(variants.size)} (tracking currency or labelled, for example gross or net) " \
                                    "#{variants.size == 1 ? 'is' : 'are'} stored. #{variants.size == 1 ? 'It is' : 'They are'} shown separately and are not the fund's main figures.", facts,
                kind: "info", key: "ratio_variants")
  end

  # list_fund_ratios answers {results: [], message:} (not an empty list) when the fund has none stored
  def ratio_rows(answer) = answer.is_a?(Hash) && answer.key?("results") ? answer["results"] : answer

  # The same ratio at the previous quarter-end (a question of "since last quarter" must not compare with an ad-hoc mid-quarter run)
  def previous_quarter_end(row) = date_of(row["end_date"]).beginning_of_quarter - 1

  def previous_of(row, name)
    rows = read("list_fund_ratios", fund_ids: [@fund.id], query: { name_eq: row["name"], end_date_eq: previous_quarter_end(row).iso8601 }, limit: 5)
    (ratio_rows(rows) || []).find { |r| plain_scenario?(r) && exact_name(r["name"]) == name && !r["value"].nil? }
  end

  def quarter_gap_flag(names, row_date:)
    return if names.empty? || row_date.nil?

    quarter_end = previous_quarter_end("end_date" => row_date)
    @sheet.flag("low", SECTIONS[1], "#{names.join(', ')} #{names.size == 1 ? 'has' : 'have'} no stored value at the previous quarter-end, so no quarter-on-quarter change is shown.",
                [@sheet.fact("Previous quarter-end", quarter_end.iso8601, unit: "date")], kind: "data", key: "ratio_quarter_gap")
  end

  # Both ends are compared as shown (two decimals), and a change below the threshold is rounding, not a movement
  def change_flag(name, row, value, fact, previous)
    diff = (value.round(2) - previous["value"].to_d.round(2)).round(2)
    return if diff.abs < (MATERIAL_CHANGE[name] || MATERIAL_MULTIPLE)

    facts = [fact, @sheet.fact("#{name} (previous)", ratio_text(name, previous["value"].to_d.round(2)), unit: "text"),
             @sheet.fact("Previous #{name} as of", previous["end_date"], unit: "date"),
             @sheet.fact("#{name} change since the previous date", change_text(name, diff), unit: "text")]
    (@moves ||= []) << { name: name, row: row, previous: previous, facts: facts, diff: diff, size: diff.abs / (MATERIAL_CHANGE[name] || MATERIAL_MULTIPLE) }
  end

  # The flag for a ratio that moved; the largest moves (relative to their threshold) are the ones whose cause is looked up
  def move_flag(move, explain:)
    name, row, previous, facts, diff = move.values_at(:name, :row, :previous, :facts, :diff)
    text = "#{name} moved #{change_text(name, diff)} since the previous quarter-end."
    out_of_date = false
    why = explain && read("explain_ratio_change", fund_id: @fund.id, name: row["name"], from_date: previous["end_date"], to_date: row["end_date"])
    if why.is_a?(Hash)
      cause = CAUSE_WORDS[why["main_cause"].to_s]
      if cause
        facts << @sheet.fact("Main cause of the #{name} change", cause, unit: "text")
        text += " The main cause is: #{cause}."
      end
      out_of_date = why["earlier_ratio_out_of_date"] || why["later_ratio_out_of_date"]
    end
    # A ratio that rose is good news for the "Going well" strip; one that fell needs the fund team's eye
    @sheet.flag(diff.negative? ? "medium" : "low", SECTIONS[1], text, facts, kind: diff.negative? ? "issue" : "good",
                                                                             key: "ratio_#{diff.negative? ? 'down' : 'up'}_#{name.downcase}", actions: diff.negative? ? [["Open ratios", "/fund_ratios"]] : [])
    return unless out_of_date

    @sheet.flag("medium", SECTIONS[1], "A stored #{name} no longer matches its records, so part of the change is a recompute, not a movement in the fund.", facts.first(2),
                kind: "data", key: "ratio_recompute_#{name.downcase}", actions: [["Open ratios", "/fund_ratios"]])
  end

  def stale_flag(as_of, as_of_fact)
    days = (@today - date_of(as_of)).to_i
    return if days <= setting(:stale_ratio_days)

    @sheet.flag("medium", SECTIONS[1], "The latest ratios were worked out for a date #{days} days ago.",
                [as_of_fact, @sheet.fact("Days since the ratios' date", days, unit: "days")], kind: "data", key: "ratios_stale",
                                                                                              actions: [["Open ratios", "/fund_ratios"]])
  end

  # Ratios worked out before the latest approved call or distribution do not yet reflect it
  def predate_flag(as_of, as_of_fact)
    call_date = Pundit.policy_scope(@user, ::CapitalCall).where(fund_id: @fund.id, approved: true, call_date: ..@today).maximum(:call_date)
    dist_date = Pundit.policy_scope(@user, ::CapitalDistribution).where(fund_id: @fund.id, approved: true, distribution_date: ..@today).maximum(:distribution_date)
    latest = [call_date, dist_date].compact.max
    return unless latest && latest > date_of(as_of)

    @sheet.flag("medium", SECTIONS[1], "The latest ratios predate the fund's latest approved call or distribution, so they do not yet include it.",
                [as_of_fact, @sheet.fact("Date of the latest approved call or distribution", latest.iso8601, unit: "date")],
                kind: "data", key: "ratios_predate_call", actions: [["Open ratios", "/fund_ratios"]])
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
    @sheet.flag(none_at_all ? "high" : "medium", SECTIONS[1], text, [count] + explained, kind: "data", key: none_at_all ? "ratios_none" : "ratios_missing",
                                                                                         actions: [["Open ratios", "/fund_ratios"]])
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

  # Read from the remittances, per LP: a call-level balance nets one LP's overpayment against another's default
  def call_flags
    due = past_due_remittances
    default_flag(due.where("#{LP_DUE_SQL} > ? AND #{RECORDED_DUE_SQL} > ?", TOLERANCE_CENTS, TOLERANCE_CENTS))
    verification_flag(due.where("#{LP_DUE_SQL} > ? AND #{RECORDED_DUE_SQL} <= ?", TOLERANCE_CENTS, TOLERANCE_CENTS))
    unapproved_flag
  rescue ActiveRecord::ActiveRecordError => e
    Rails.logger.warn("[JarvisReviewPack::Fund] calls not read: #{e.message}")
    unread(SECTIONS[2], "The fund's past-due calls")
  end

  def past_due_remittances
    Pundit.policy_scope(@user, ::CapitalRemittance).where(fund_id: @fund.id).joins(:capital_call)
          .where(capital_calls: { approved: true, deleted_at: nil, due_date: ...@today })
  end

  # One row per LP folio: [investor, folio, still due (cents), oldest due date, number of calls], the largest first
  def per_lp(scope, column)
    scope.group("capital_remittances.capital_commitment_id", "capital_remittances.investor_name", "capital_remittances.folio_id")
         .pluck(Arel.sql("capital_remittances.investor_name"), Arel.sql("capital_remittances.folio_id"), Arel.sql("SUM(#{column})"),
                Arel.sql("MIN(capital_calls.due_date)"), Arel.sql("COUNT(*)"))
         .map { |investor, folio, cents, oldest, calls| { name: investor.presence || folio.to_s, due: cents.to_d / 100, oldest: oldest, calls: calls } }
         .sort_by { |lp| -lp[:due] }
  end

  def late_days(date) = (@today - date.to_date).to_i

  def default_flag(scope)
    lps = per_lp(scope, LP_DUE_SQL)
    return if lps.empty?

    @past_due_lps = lps
    facts = [@sheet.fact("LPs past due on approved calls", lps.size), money("Still due from those LPs (verified payments only)", lps.sum { |lp| lp[:due] }.round(2).to_f),
             @sheet.fact("Approved calls past due with money still due", scope.distinct.count(:capital_call_id)),
             @sheet.fact("Days the oldest is past due", lps.map { |lp| late_days(lp[:oldest]) }.max, unit: "days")]
    lps.first(named_limit).each do |lp|
      facts << money("#{lp[:name]}: still due", lp[:due].round(2).to_f)
      facts << @sheet.fact("#{lp[:name]}: days past the due date", late_days(lp[:oldest]), unit: "days")
    end
    @sheet.flag("high", SECTIONS[2], "#{lps.size} #{'LP'.pluralize(lps.size)} #{lps.size == 1 ? 'is' : 'are'} past the due date on approved calls and still " \
                                     "#{lps.size == 1 ? 'owes' : 'owe'} money. Named, largest first: #{lps.first(named_limit).pluck(:name).join(', ')}#{others(lps)}.", facts,
                kind: "issue", who: "investor", key: "lp_past_due", actions: [["Open remittances", "/capital_remittances"]])
  end

  # Paid in full on the fund's records but not yet verified: not a default, so lower and separate
  def verification_flag(scope)
    lps = per_lp(scope, LP_DUE_SQL)
    return if lps.empty?

    @unverified_lps = lps
    facts = [@sheet.fact("LPs whose payment is under verification", lps.size),
             money("Under verification", lps.sum { |lp| lp[:due] }.round(2).to_f)]
    @sheet.flag("low", SECTIONS[2], "#{lps.size} #{'LP'.pluralize(lps.size)} past the due date #{lps.size == 1 ? 'has' : 'have'} paid in full but the payment is not yet verified. " \
                                    "This is not a default.", facts, kind: "issue", key: "lp_unverified", actions: [["Open remittances", "/capital_remittances"]])
  end

  # A call nobody approved is housekeeping, not money at risk. Imported and manual calls are exempt from approval
  def unapproved_flag
    scope = Pundit.policy_scope(@user, ::CapitalCall).where(fund_id: @fund.id, approved: false, manual_generation: false, import_upload_id: nil)
                  .where(due_date: ...@today)
    total = scope.count
    return if total.zero?

    ids_rows = scope.order(:due_date).limit(named_limit).pluck(:id, :name, :due_date)
    @unapproved_calls = { rows: ids_rows, total: total }
    rows = ids_rows.map { |_id, name, due| [name, due] }
    facts = [@sheet.fact("Calls past their due date and not approved", total)]
    rows.each { |name, due| facts << @sheet.fact("#{name}: days past the due date", late_days(due), unit: "days") }
    named = rows.map(&:first).join(", ")
    @sheet.flag("medium", SECTIONS[2], "#{total} #{'call'.pluralize(total)} passed the due date without being approved. " \
                                       "Named, the longest first (#{rows.size} of #{total}): #{named}.", facts,
                key: "calls_unapproved", actions: [["Open capital calls", "/capital_calls"]])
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
    return empty_portfolio(count_fact) if total.zero?

    if rows.size < total
      return @sheet.flag("low", SECTIONS[3], "Only #{rows.size} of #{total} positions were read, so no holding totals are given.",
                         [@sheet.fact("Positions read for this review", rows.size), count_fact], kind: "data", key: "holdings_partial_read")
    end
    holding_facts(rows, count_fact)
  end

  # A feeder holds units of its master, not companies: say where the exposure is
  def empty_portfolio(count_fact)
    return @sheet.flag("low", SECTIONS[3], "The fund holds no positions yet.", [count_fact], kind: "info", key: "no_positions") unless @fund.master_fund_id

    master = Pundit.policy_scope(@user, ::Fund).find_by(id: @fund.master_fund_id)&.name || "its master fund"
    @sheet.flag("low", SECTIONS[3], "This feeder fund's exposure is through #{master}, which holds the companies. Look at #{master} for the positions.",
                [count_fact, @sheet.fact("Master fund holding the positions", master, unit: "text")], kind: "info", key: "feeder_positions")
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
    @holdings_view = { cost: held.sum(&:cost), fmv: held.sum(&:fmv) }
    below_cost_flag(held.select { |h| h.fmv.positive? && h.fmv < h.cost }, held_fact, cost_fact, fmv_fact, gain_fact)
    written_flag(written, written_fact, count_fact)
    zero_value_flag(held.select { |h| h.fmv.zero? && h.cost.positive? }, held_fact)
  end

  # Each position held below its cost, named with the shortfall (a net total lets winners hide losers); a position at zero is flagged on its own below
  def below_cost_flag(below, held_fact, cost_fact, fmv_fact, gain_fact)
    return if below.empty?

    below = below.sort_by { |h| h.fmv - h.cost }
    facts = [@sheet.fact("Positions held below cost", below.size), held_fact, cost_fact, fmv_fact, gain_fact]
    facts += below.first(named_limit).map { |h| money("#{h.company}: below cost by", (h.cost - h.fmv).round(2).to_f) }
    @sheet.flag("medium", SECTIONS[3], "#{below.size} #{'position'.pluralize(below.size)} still held below cost. " \
                                       "Named, the largest shortfall first: #{below.first(named_limit).map(&:company).join(', ')}#{others(below)}.", facts, key: "positions_below_cost", who: "company",
                                                                                                                                                            actions: [["Open the portfolio", "/portfolio_investments"]])
  end

  def written_flag(written, written_fact, count_fact)
    return if written.empty?

    facts = [written_fact, count_fact, money("Invested in the written-off positions", written.sum(&:invested).round(2).to_f)]
    facts += written.first(named_limit).map { |h| money("#{h.company}: invested (written off)", h.invested.round(2).to_f) }
    @sheet.flag("medium", SECTIONS[3], "#{written.size} #{'position'.pluralize(written.size)} written off. " \
                                       "Named: #{written.first(named_limit).map(&:company).join(', ')}#{others(written)}.", facts, key: "positions_written_off", who: "company",
                                                                                                                                   actions: [["Open the portfolio", "/portfolio_investments"]])
  end

  def zero_value_flag(zero, held_fact)
    return if zero.empty?

    facts = [@sheet.fact("Positions held at zero fair market value", zero.size), held_fact]
    facts += zero.first(named_limit).map { |h| money("#{h.company}: cost (held at zero value)", h.cost.round(2).to_f) }
    @sheet.flag("medium", SECTIONS[3], "#{zero.size} #{'position'.pluralize(zero.size)} still held at zero fair market value. " \
                                       "Named: #{zero.first(named_limit).map(&:company).join(', ')}#{others(zero)}.", facts, key: "positions_zero_value", who: "company",
                                                                                                                             actions: [["Open valuations", "/valuations"]])
  end

  # ---- Deadlines ---------------------------------------------------------------------------------------------------------------------------

  # From a year back (or the fund's start, if later) to the end of the upcoming window: the tool's own default begins 30 days ago and would
  # lose a duty missed two months back. Capital calls are left out in the query (they are under Calls and collections), not after the cap
  def deadline_flags
    from = [@fund.start_date, @today - 365].compact.max
    rows = read("list_fund_deadlines", fund_ids: [@fund.id], limit: DEADLINE_LIMIT,
                                       query: { date_gteq: from.iso8601, date_lteq: (@today + setting(:upcoming_days)).iso8601, kind_not_eq: "capital_call" })
    return unread(SECTIONS[4], "The fund's deadlines") unless rows.is_a?(Array)

    rows = rows.select { |d| d["date"] }
    if rows.size >= DEADLINE_LIMIT
      @sheet.flag("low", SECTIONS[4], "Only the first #{DEADLINE_LIMIT} deadlines were read, so the lists below may be incomplete.",
                  [@sheet.fact("Deadlines read for this review", rows.size)], kind: "data", key: "deadlines_capped")
    end
    overdue = rows.select { |d| d["state"] == "overdue" }.sort_by { |d| d["date"] }
    soon = rows.select { |d| d["state"] != "overdue" && date_of(d["date"]) >= @today }.sort_by { |d| d["date"] }
    @deadline_rows = { overdue: overdue, soon: soon }
    deadline_flag(overdue, "overdue", "high", "#{overdue.size} #{overdue.size == 1 ? 'deadline is' : 'deadlines are'} overdue and not done")
    deadline_flag(soon, "due soon", "low", "#{soon.size} #{soon.size == 1 ? 'deadline falls' : 'deadlines fall'} due in the next #{setting(:upcoming_days)} days")
  end

  def deadline_flag(list, what, severity, lead)
    return if list.empty?

    facts = [@sheet.fact("Deadlines #{what}", list.size)]
    facts << @sheet.fact("Days looked ahead for deadlines", setting(:upcoming_days), unit: "days") if what == "due soon"
    list.first(named_limit).each do |d|
      # The title as a text fact too: a date fact's label numbers ("Call 4") are not read, a text fact's value is
      facts << @sheet.fact("Deadline: #{d['title']}", d["title"], unit: "text")
      facts << @sheet.fact("#{d['title']}: date", d["date"], unit: "date")
      facts << @sheet.fact("#{d['title']}: days overdue", (@today - date_of(d["date"])).to_i, unit: "days") if what == "overdue"
    end
    @sheet.flag(severity, SECTIONS[4], "#{lead}. Named (#{[list.size, named_limit].min} of #{list.size}): #{list.first(named_limit).pluck('title').join('; ')}.", facts,
                kind: what == "overdue" ? "issue" : "info", key: "deadlines_#{what.tr(' ', '_')}", actions: fund_actions)
  end
end
