# frozen_string_literal: true

# The pack for "review this capital call" (reviews design §3.4, phase 1). Reads, as the user and by the call's id:
#
#   diagnose_capital_call            where the call is, what it waits for, the firm's approval rules that fire (its own findings become flags)
#   list_capital_remittances         every investor's part of the call (up to 500, "N of M" is a fact when more exist)
#   explain_remittance_amount        why an investor's amount differs from the others' share (only for the few that differ)
#   explain_remittance_fees          the fee lines of the few remittances whose fees look off
#
# Everything the writer will say is computed here. Two points the design insists on:
#   - a remittance stays "Pending" until the fund team verifies it, whatever money arrived. "Paid but not verified" (money recorded,
#     collected_amount > 0, verified false) and "not paid" (collected_amount 0) are therefore separate flags, never one "overdue" count.
#   - the list tools cap at 500 rows: the pack reads the true count (aggregate) and says "N of M" when it read fewer. It never truncates
#     silently, and it never totals a list it only partly read.
# The ::CapitalCall model is written with the leading colons: inside this namespace a bare CapitalCall would be this class.
class JarvisReviewPack::CapitalCall # rubocop:disable Style/ClassAndModuleChildren
  include JarvisReviewPack::Configurable

  SECTIONS = ["Where the call stands", "Payments", "Notices", "Amounts and fees"].freeze
  # Same as CapitalRemittance#set_status: a balance within 10 of zero is settled
  TOLERANCE = 10
  # Investors named in one flag; the rest are counted ("and 4 others") with the count as its own fact
  # Now setting(:names_per_line), from the firm's review template; the default is in config/jarvis_review_settings.yml
  LIST_LIMIT = 500
  # How many remittances get their own explain_* read (one tool call each)
  EXPLAINED = 3
  # A fee share this far (relative) from the typical one is an outlier
  # Now setting(:fee_outlier_percent), from the firm's review template; the default is in config/jarvis_review_settings.yml
  # explain_remittance_amount's modes (CallReview::AmountExplanation) in words a fund manager reads
  MODE_WORDS = { "breakdown" => "Worked out by the call", "not_adjusted" => "As the call basis gives it",
                 "uploaded" => "Taken from the uploaded file", "stored_only" => "Stored before the working was kept" }.freeze
  DIAGNOSIS_SEVERITY = { "problem" => "medium", "check" => "medium" }.freeze
  READ_ERROR = "The call's investor remittances could not be read, so nothing about payments or notices was checked."

  Row = Struct.new(:id, :investor, :call_amount, :collected, :due, :fees, :percentage, :verified, :notified, :status, :symbol, keyword_init: true)

  # @return [::CapitalCall, nil] the call, only when the user's scope and policy both let them see it (one of another firm reads as missing)
  def self.find(user, id)
    number = Integer(id.to_s, exception: false)
    call = number && Pundit.policy_scope(user, ::CapitalCall).find_by(id: number)
    call if call && Pundit.policy(user, call).show?
  end

  # @return [String, nil]
  def self.subject_for(user, id)
    call = find(user, id)
    call && "capital call #{call.name} of #{call.fund.name}"
  end

  def initialize(user:, id:, on_step: nil, options: {})
    @user = user
    @id = id
    @on_step = on_step
    @today = Time.zone.today
    @sheet = JarvisReviewPack::Sheet.new(@today)
  end

  # @return [JarvisReviewPack::Pack, nil] nil when the user cannot see the call or the reading tools are not offered to them
  def build
    @call = self.class.find(@user, @id)
    return nil unless @call

    @tools = McpToolBridge.tools_for(user: @user, entity: @user.entity).index_by(&:name)
    # An investor-role user is not offered the review tools: for them the call reads as missing, as every other lookup does
    return nil unless @tools["diagnose_capital_call"] && @tools["list_capital_remittances"]

    @currency = @call.fund.currency
    stand_facts
    step("Reading where the call stands")
    diagnosis_flags(read("diagnose_capital_call", capital_call_id: @call.id))
    step("Reading each investor's remittance")
    rows, total = read_rows
    if rows
      step("Checking payments and notices")
      payment_flags(rows, total)
      notice_flags(rows, total)
      step("Checking amounts and fees")
      share_flags(rows)
      fee_flags(rows)
    else
      @sheet.flag("high", "Payments", READ_ERROR, [@sheet.fact("Remittances read", 0)], kind: "data", key: "read_error", actions: [open_call])
    end
    build_layout(rows, total)
    JarvisReviewPack::Pack.new(kind: "capital_call", id: @call.id, subject: "capital call #{@call.name} of #{@call.fund.name}", as_of: @today,
                               sections: SECTIONS, facts: @sheet.facts, flags: @sheet.ordered_flags, layout: @sheet.layout.to_h)
  end

  private

  def step(label) = @on_step&.call(label)

  # The buttons on the flags: the call itself, and its investors' remittances (the screen where payments are recorded and verified)
  def open_call = ["Open the call", "/capital_calls/#{@call.id}"]

  def open_remittances = ["Open the remittances", "/capital_remittances?capital_call_id=#{@call.id}"]

  # ---- Reading ------------------------------------------------------------------------------------------------------------------

  # @return [Hash, Array, nil] the tool's JSON; nil when it refused or failed (the pack then says what it could not read)
  def read(name, **args)
    parsed = JSON.parse(McpToolBridge.split_cut(@tools.fetch(name).execute(**args).to_s).first)
    parsed.is_a?(Hash) && parsed["error"] ? nil : parsed
  rescue JSON::ParserError, KeyError
    nil
  end

  # @return [Array(Array<Row>, Integer), nil] the rows read and how many remittances the call has
  def read_rows
    counted = read("list_capital_remittances", query: { capital_call_id_eq: @call.id }, aggregate: "count")
    listed = read("list_capital_remittances", query: { capital_call_id_eq: @call.id }, sort: "investor_name asc", limit: LIST_LIMIT)
    return nil unless listed.is_a?(Array) && counted.is_a?(Hash)

    [listed.map { |row| row_from(row) }, counted["count"].to_i]
  end

  def row_from(row)
    due = row["due_amount"].to_s
    Row.new(id: row["id"], investor: row["investor"].to_s, call_amount: amount(row["call_amount"]), collected: amount(row["collected_amount"]),
            due: amount(due), fees: amount(row.dig("fees", "capital")) + amount(row.dig("fees", "other")), percentage: row["percentage"].to_s.to_d,
            verified: row["verified"] == true, notified: row["notification_sent"] == true, status: row["status"].to_s, symbol: due.gsub(/[\d.,\-\s]/, ""))
  end

  # "₹1,500,000.00" or "-$5.00" -> a number in major units
  def amount(text) = text.to_s.gsub(/[^\d.-]/, "").then { |digits| digits.match?(/\d/) ? digits.to_d : 0.to_d }

  # ---- Layout -------------------------------------------------------------------------------------------------------------------
  # What the card shows beside the findings (owner asked for it on Dec 19, 2026): a verdict, key numbers and the investors who still owe.
  # All of it comes from what was already read above, formatted by JarvisReviewFormat; a failed read leaves just the verdict.

  def build_layout(rows, total)
    layout = @sheet.layout
    verdict, tone = verdict_for(rows)
    layout.verdict(verdict, tone: tone)
    layout_tiles(layout, rows, total)
    layout_unpaid_table(layout, rows) if rows
  end

  def money(value) = JarvisReviewFormat.money(value, @currency)

  def verdict_for(rows)
    return ["The call's remittances could not be read, so payments were not checked.", "warn"] unless rows
    return ["The call is not approved and its due date has passed #{days_past_due} days ago.", "bad"] if past_due? && !@call.approved
    return ["The call is not approved yet, so no notice can go out.", "warn"] unless @call.approved

    unpaid = rows.count { |r| r.due > TOLERANCE }
    return ["Every investor has paid and been verified.", "good"] if unpaid.zero? && rows.all?(&:verified)

    tone = past_due? ? "bad" : "warn"
    ["#{unpaid} of #{rows.size} investors still owe money#{" and the due date passed #{days_past_due} days ago" if past_due?}.", tone]
  end

  def layout_tiles(layout, rows, total)
    called = cents(@call.call_amount_cents)
    collected = cents(@call.collected_amount_cents)
    layout.tile("Called", money(called))
    layout.tile("Collected", money(collected), sub: ("#{JarvisReviewFormat.percent(collected / called * 100)} of called" if called.positive?))
    layout.tile("Outstanding", money([called - collected, 0].max), tone: (collected < called ? "warn" : "good"))
    layout.tile("Due date", JarvisReviewFormat.date(@call.due_date), sub: due_sub, tone: (past_due? ? "bad" : "neutral")) if @call.due_date
    layout.tile("Investors paid", "#{rows.count { |r| r.due <= TOLERANCE }} of #{total}") if rows
  end

  def due_sub
    days = (@call.due_date - @today).to_i
    days.negative? ? "#{-days} days overdue" : "in #{days} days"
  end

  # Investors who owe money, the biggest balance first; the comment says why, so the reader knows what to do for each
  def layout_unpaid_table(layout, rows)
    owing = rows.select { |r| r.due > TOLERANCE }.sort_by { |r| -r.due }
    return if owing.empty?

    table_rows = owing.first(JarvisReviewLayout::ROWS).map do |r|
      { cells: [r.investor, money(r.due), money(r.collected), remittance_comment(r)], link: "/capital_remittances/#{r.id}", tone: (past_due? ? "bad" : nil) }.compact
    end
    layout.table("Investors not paid", ["Investor", { label: "Due", num: true }, { label: "Collected", num: true }, "Comment"], table_rows, total: owing.size)
  end

  def remittance_comment(row)
    return "Paid, not verified" if row.collected.positive? && !row.verified
    return "Paid less than called" if row.collected.positive?
    return "Notice not sent" if !row.notified && @call.approved
    return "Overdue #{days_past_due} days" if past_due?

    "Not paid yet"
  end

  # ---- Facts and flags: where the call stands -------------------------------------------------------------------------------------

  def stand_facts
    @called = @sheet.fact("Amount called", cents(@call.call_amount_cents), unit: "currency", currency: @currency)
    @collected = @sheet.fact("Collected so far (verified payments only)", cents(@call.collected_amount_cents), unit: "currency", currency: @currency)
    @approved = @sheet.fact("Call approved", @call.approved ? "Yes" : "No", unit: "text")
    @due = @sheet.fact("Due date", @call.due_date&.iso8601, unit: "date") if @call.due_date
  end

  def cents(value) = (value.to_d / 100).round(2).to_f

  def past_due? = @call.due_date.present? && @call.due_date < @today

  def days_past_due = (@today - @call.due_date).to_i

  # The tool's own findings, in the tool's own words: a problem is what holds the call up now, a note is background. Only an approval rule that
  # blocks the call is "high"; the step the call is waiting on is "medium" (a call early in its steps is not an emergency).
  def diagnosis_flags(diagnosis)
    return unless diagnosis.is_a?(Hash)

    if (step = diagnosis["current_step"]).present?
      fact = @sheet.fact("Step the call is waiting on", clip([step["name"], step["message"]].compact.join(": "), 200), unit: "text")
      @sheet.flag("medium", SECTIONS[0], "The call is waiting on its step \"#{step['name']}\": #{step['message']}", [fact, @approved],
                  key: "waiting_step", actions: [open_call])
    end
    Array(diagnosis["findings"]).each do |finding|
      # The collected-amount note is covered, with the investors, by the paid-but-not-verified flag
      next if finding["about"] == "Collected amount" || finding["about"] == diagnosis.dig("current_step", "name")

      severity = finding["blocks_approval"] ? "high" : DIAGNOSIS_SEVERITY.fetch(finding["severity"].to_s, "low")
      about = plain_about(finding["about"])
      fact = @sheet.fact("Check: #{about}".truncate(80), clip(finding["message"], 400), unit: "text")
      @sheet.flag(severity, SECTIONS[0], clip("#{about}: #{finding['message']}", 460), [fact],
                  key: "check_#{about.parameterize(separator: '_')}", actions: [open_call])
    end
    due_flags
  end

  # The tool names an approval rule by its key ("Approval rule: capital_call_notices_not_generated"); the message beside it already says
  # what the rule found, so the key is dropped rather than shown to a fund manager (owner review, Dec 19, 2026)
  # Cuts a tool's text at the last sentence that fits, else at a word, and says it was cut: "...before appro..." read as a broken
  # sentence in the first real review (owner review, Dec 19, 2026)
  def clip(text, limit)
    text = text.to_s.squish
    return text if text.length <= limit

    head = text[0, limit - 1]
    sentence = head[/\A.*[.!?](?=\s)/m]
    sentence && sentence.length > limit / 2 ? sentence : "#{head[/\A.*(?=\s)/m] || head}…"
  end

  def plain_about(about)
    about.to_s.sub(/:\s*[a-z0-9]+(?:_[a-z0-9]+)+\z/, "")
  end

  def due_flags
    return unless @due

    if past_due? && !@call.approved
      days = @sheet.fact("Days past the due date", days_past_due, unit: "days")
      @sheet.flag("high", SECTIONS[0], "The due date has passed (#{days_past_due} days ago) and the call is not approved.", [@due, days, @approved],
                  key: "overdue_not_approved", actions: [open_call])
    end
  end

  # ---- Payments ---------------------------------------------------------------------------------------------------------------------

  def payment_flags(rows, total)
    count = @sheet.fact("Remittances in this call", total)
    seen = @sheet.fact("Remittances read for this review", rows.size)
    @sheet.flag("low", SECTIONS[1], "Only #{rows.size} of #{total} remittances were read; every figure below covers those #{rows.size}.", [seen, count], kind: "info", key: "partial_read") if rows.size < total
    return @sheet.flag("medium", SECTIONS[1], "No remittances exist for this call yet, so no investor has been asked to pay.", [count], kind: "data", key: "no_remittances", actions: [open_call]) if total.zero?

    @rows = rows
    @count = count
    same_currency = rows.map(&:symbol).uniq.size <= 1
    unpaid_flag(rows, total, same_currency)
    unverified_flag(rows, same_currency)
    shortfall_flags(rows, same_currency)
    @sheet.fact("Investors fully paid and verified", rows.count { |r| r.verified && r.due.abs <= TOLERANCE })
    overdue_status_flag(rows)
  end

  # Not paid: nothing recorded at all. A payment recorded but unverified is the next flag, not this one.
  def unpaid_flag(rows, total, same_currency)
    unpaid = rows.select { |r| r.collected.zero? && r.call_amount.positive? }
    return if unpaid.empty?

    facts = [@sheet.fact("Investors who have paid nothing", unpaid.size), @count]
    facts << @sheet.fact("Still due from those who have paid nothing", unpaid.sum(&:due).to_f, unit: "currency", currency: @currency) if same_currency
    facts += [@due, @sheet.fact("Days past the due date", days_past_due, unit: "days")] if past_due?
    text = "#{unpaid.size} of #{total} investors have paid nothing"
    text << (if past_due?
               ", and the due date passed #{days_past_due} days ago."
             else
               (@due ? "; the call is not yet due." : ".")
             end)
    facts += named(unpaid.sort_by { |r| -r.due }, text, "still due", same_currency, &:due)
    @sheet.flag(past_due? ? "high" : "low", SECTIONS[1], text, facts, who: "investor", key: "unpaid", actions: [open_remittances])
  end

  # Paid but not verified: money is recorded against the remittance, the fund team has not verified it, so its status is still Pending
  def unverified_flag(rows, same_currency)
    recorded = rows.select { |r| r.collected.positive? && !r.verified }
    return if recorded.empty?

    facts = [@sheet.fact("Investors with payments recorded but not verified", recorded.size)]
    facts << @sheet.fact("Recorded but not verified", recorded.sum(&:collected).to_f, unit: "currency", currency: @currency) if same_currency
    text = "Payments are recorded but not verified for #{people(recorded.size)}. Their status stays Pending until verified."
    facts += named(recorded.sort_by { |r| -r.collected }, text, "recorded, not verified", same_currency, &:collected)
    @sheet.flag("medium", SECTIONS[1], text, facts, key: "unverified_payments", actions: [open_remittances])
  end

  # Paid, but less than called
  def shortfall_flags(rows, same_currency)
    short = rows.select { |r| r.collected.positive? && r.due > TOLERANCE }
    over = rows.select { |r| r.due < -TOLERANCE }
    if short.any?
      facts = [@sheet.fact("Investors who have paid less than called", short.size)]
      text = "#{people(short.size)} #{short.size == 1 ? 'has' : 'have'} paid something but less than called."
      facts += named(short.sort_by { |r| -r.due }, text, "short", same_currency, &:due)
      @sheet.flag("medium", SECTIONS[1], text, facts, who: "investor", key: "paid_less", actions: [open_remittances])
    end
    return if over.empty?

    facts = [@sheet.fact("Investors who have paid more than called", over.size)]
    text = "#{people(over.size)} #{over.size == 1 ? 'has' : 'have'} paid more than called."
    facts += named(over.sort_by(&:due), text, "overpaid by", same_currency) { |r| -r.due }
    @sheet.flag("medium", SECTIONS[1], text, facts, kind: "data", key: "overpaid", actions: [open_remittances])
  end

  # The status word as the app shows it; a remittance is only ever "Overdue" once verified
  def overdue_status_flag(rows)
    overdue = rows.count { |r| r.status == "Overdue" }
    return if overdue.zero?

    @sheet.flag("medium", SECTIONS[1], "#{overdue} remittances carry the status Overdue (verified and past the due date).",
                [@sheet.fact("Remittances with the status Overdue", overdue), @count], who: "investor", key: "overdue_status", actions: [open_remittances])
  end

  def people(count) = "#{count} #{'investor'.pluralize(count)}"

  # Adds each of the first NAMED investors' amounts as facts, and appends their names (and "and N others") to the flag's text
  # @return [Array<String>] fact ids
  def named(list, text, what, same_currency)
    shown = list.first(named_limit)
    ids = same_currency ? shown.map { |r| @sheet.fact("#{r.investor}: #{what}", yield(r).to_f, unit: "currency", currency: @currency) } : []
    text << " Named: #{shown.map(&:investor).join(', ')}"
    if list.size > shown.size
      ids << @sheet.fact("Others not named (#{what})", list.size - shown.size)
      text << " and #{list.size - shown.size} others"
    end
    text << "."
    ids
  end

  # ---- Notices ----------------------------------------------------------------------------------------------------------------------

  def notice_flags(rows, total)
    unsent = rows.reject(&:notified)
    return if unsent.empty?

    facts = [@sheet.fact("Investors whose call notice has not been sent", unsent.size), @count, @approved]
    text = "The call notice has not been sent to #{unsent.size} of #{total} investors"
    text << (@call.approved ? "." : ", and the call is not approved, so no notice can go out yet.")
    # Names only when they tell the reader something: a few investors missed on an approved call. When nobody has been sent one (or
    # the call is not approved, so nobody can be), the list just repeats the "paid nothing" names (owner review, Dec 19, 2026)
    if @call.approved && unsent.size < total
      text << " Named: #{unsent.first(named_limit).map(&:investor).join(', ')}"
      text << " and #{unsent.size - named_limit} others" if unsent.size > named_limit
      text << "."
    end
    facts << @due if @due
    # Investors who have not been told, after the due date, are the sharpest notice problem
    severity = if past_due? && @call.approved
                 "high"
               else
                 (@call.approved ? "medium" : "low")
               end
    @sheet.flag(severity, SECTIONS[2], text, facts, key: "notices_unsent", actions: [open_call, open_remittances])
  end

  # ---- Amounts and fees -----------------------------------------------------------------------------------------------------------

  # An investor called a different percentage from most: the commitment share differs. Meaningless for an uploaded call (each amount
  # is whatever the sheet said) and for a handful of rows.
  def share_flags(rows)
    return if @call.call_basis == "Upload" || rows.size < 3

    counts = rows.map { |r| r.percentage.round(4) }.tally
    typical, seen = counts.max_by { |_value, count| count }
    return if seen * 2 < rows.size

    odd = rows.reject { |r| r.percentage.round(4) == typical }
    return if odd.empty?

    facts = [@sheet.fact("Percentage most investors are called", typical.to_f, unit: "percent"), @sheet.fact("Investors called a different percentage", odd.size)]
    odd.first(named_limit).each { |r| facts << @sheet.fact("#{r.investor}: percentage called", r.percentage.to_f, unit: "percent") }
    facts += explanations(odd.first(EXPLAINED))
    @sheet.flag("medium", SECTIONS[3], "#{odd.size} of #{rows.size} investors are called a different percentage from the #{typical.to_f}% most are called. " \
                                       "Named: #{odd.first(named_limit).map(&:investor).join(', ')}#{" and #{odd.size - named_limit} others" if odd.size > named_limit}.", facts,
                kind: "data", key: "share_differs", actions: [open_remittances])
  end

  # Why those few differ, in the app's own words (explain_remittance_amount): its mode and its lines as one text fact each
  def explanations(rows)
    rows.filter_map do |row|
      explained = read("explain_remittance_amount", capital_remittance_id: row.id)
      next unless explained.is_a?(Hash)

      lines = Array(explained["lines"]).map { |line| line["label"] }.first(4).join("; ")
      # The tool's mode is a key (stored_only, not_adjusted); the reader gets what it means, never the key (owner review, Dec 19, 2026)
      text = [MODE_WORDS[explained["mode"].to_s], lines.presence].compact.join(": ")
      @sheet.fact("#{row.investor}: why the amount is what it is", clip(text, 300), unit: "text")
    end
  end

  # Fees: some remittances carry fees and some do not, or one carries a fee share far from the typical one
  def fee_flags(rows)
    charged = rows.select { |r| r.fees.positive? && r.call_amount.positive? }
    return if charged.empty?

    if charged.size < rows.size
      @sheet.flag("low", SECTIONS[3], "#{charged.size} of #{rows.size} remittances carry fees and the others carry none.",
                  [@sheet.fact("Remittances that carry fees", charged.size), @sheet.fact("Remittances read for this review", rows.size)],
                  kind: "data", key: "fees_some", actions: [open_remittances])
    end
    return if charged.size < 3

    shares = charged.index_with { |r| (r.fees / r.call_amount * 100).round(2) }
    typical = shares.values.sort[shares.size / 2]
    odd = shares.select { |_r, share| typical.positive? && ((share - typical).abs / typical) > (setting(:fee_outlier_percent) / 100.0) }
    return if odd.empty?

    facts = [@sheet.fact("Typical fee as a share of the amount called", typical.to_f, unit: "percent")]
    odd.first(named_limit).each { |r, share| facts << @sheet.fact("#{r.investor}: fee as a share of the amount called", share.to_f, unit: "percent") }
    facts += fee_lines(odd.keys.first(EXPLAINED))
    @sheet.flag("medium", SECTIONS[3], "#{odd.size} remittances have a fee share far from the typical #{typical.to_f}% of the amount called. " \
                                       "Named: #{odd.keys.first(named_limit).map(&:investor).join(', ')}.", facts,
                kind: "data", key: "fee_outlier", actions: [open_remittances])
  end

  def fee_lines(rows)
    rows.filter_map do |row|
      fees = read("explain_remittance_fees", capital_remittance_id: row.id)
      next unless fees.is_a?(Hash)

      count = Array(fees.dig("capital_fees", "lines")).size + Array(fees.dig("other_fees", "lines")).size
      @sheet.fact("#{row.investor}: fee lines", "#{count} fee lines, total #{fees['total_fees']}", unit: "text")
    end
  end
end
