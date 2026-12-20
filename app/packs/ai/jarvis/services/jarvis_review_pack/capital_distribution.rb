# frozen_string_literal: true

# The pack for "review this capital distribution" (reviews design §3.4, distribution half; business rules DIST-* in the design file).
# Reads, as the user and by the distribution's id:
#
#   diagnose_capital_distribution       the step it waits on, approval, the warnings (its own findings become flags)
#   list_capital_distribution_payments  every investor's payment (up to 500; "N of M" is a fact when more exist)
#   explain_distribution_payment        why the few payments that differ from their pro-rata share are what they are
#   why_no_distribution_payment         why a commitment has no payment row (only for the first few)
#   why_no_units_redeemed               for completed payments, whether units were redeemed (only for the first few)
#
# Rules that shape it:
#   - gross is before tax, expenses and reinvestment; net is what the investor receives. They are never added together; the
#     distribution's carry and fee are shown beside them, not subtracted from them here.
#   - totals are only worked out over payments actually read: a capped list says "N of M" and nothing is totalled or reconciled over it.
#   - the investors with no payment row are the fund's commitments (in the user's scope) whose folio is not among the payments, except
#     commitments added after the distribution was made (the generator can only pay what existed), and never for an evergreen settlement.
# The ::CapitalDistribution model is written with the leading colons: inside this namespace a bare name would be this class.
class JarvisReviewPack::CapitalDistribution # rubocop:disable Style/ClassAndModuleChildren
  include JarvisReviewPack::Configurable

  SECTIONS = ["Where the distribution stands", "Amounts and totals", "Payments", "Notices and units"].freeze
  # Same idea as the capital call pack: a balance within 10 of zero is rounding
  TOLERANCE = 10
  # Now setting(:names_per_line), from the firm's review template; the default is in config/jarvis_review_settings.yml
  LIST_LIMIT = 500
  EXPLAINED = 3
  # Completed payments whose units are looked at (one tool call each)
  UNITS_CHECKED = 10
  # A payment's gross this far (relative) from the distribution's gross times its percentage is "different from its share"
  SHARE_SPREAD = 0.005
  DIAGNOSIS_SEVERITY = { "problem" => "medium", "check" => "medium" }.freeze
  NO_UNIT_TYPES = "The fund has no unit types"
  READ_ERROR = "The distribution's investor payments could not be read, so nothing about payments or notices was checked."

  Row = Struct.new(:id, :investor, :folio, :gross, :net, :percentage, :completed, :notified, :income, :fvr, keyword_init: true)

  # @return [::CapitalDistribution, nil] only when the user's scope and policy both let them see it (one of another firm reads as missing)
  def self.find(user, id)
    number = Integer(id.to_s, exception: false)
    dist = number && Pundit.policy_scope(user, ::CapitalDistribution).find_by(id: number)
    dist if dist && Pundit.policy(user, dist).show?
  end

  # @return [String, nil]
  def self.subject_for(user, id)
    dist = find(user, id)
    dist && "capital distribution #{dist.title} of #{dist.fund.name}"
  end

  def initialize(user:, id:, on_step: nil)
    @user = user
    @id = id
    @on_step = on_step
    @today = Time.zone.today
    @sheet = JarvisReviewPack::Sheet.new(@today)
  end

  # @return [JarvisReviewPack::Pack, nil] nil when the user cannot see the distribution or the reading tools are not offered to them
  def build
    @dist = self.class.find(@user, @id)
    return nil unless @dist

    @tools = McpToolBridge.tools_for(user: @user, entity: @user.entity).index_by(&:name)
    return nil unless @tools["diagnose_capital_distribution"] && @tools["list_capital_distribution_payments"]

    @currency = @dist.fund.currency
    stand_facts
    step("Reading where the distribution stands")
    diagnosis_flags(read("diagnose_capital_distribution", capital_distribution_id: @dist.id))
    step("Reading each investor's payment")
    rows, total = read_rows
    if rows
      step("Checking gross, net and the totals")
      amount_flags(rows, total)
      step("Checking payments and notices")
      payment_flags(rows, total)
      missing_flags(rows, total)
      share_flags(rows, total)
      notice_flags(rows, total)
      units_flags(rows)
    else
      @sheet.flag("high", SECTIONS[2], READ_ERROR, [@sheet.fact("Payments read", 0)], kind: "data", key: "read_error", actions: [open_dist])
    end
    build_layout(rows, total)
    JarvisReviewPack::Pack.new(kind: "capital_distribution", id: @dist.id, subject: "capital distribution #{@dist.title} of #{@dist.fund.name}",
                               as_of: @today, sections: SECTIONS, facts: @sheet.facts, flags: @sheet.ordered_flags, layout: @sheet.layout.to_h)
  end

  private

  def step(label) = @on_step&.call(label)

  # The buttons on the flags: the distribution itself, and its investors' payments (where a payment is marked completed)
  def open_dist = ["Open the distribution", "/capital_distributions/#{@dist.id}"]

  def open_payments = ["Open the payments", "/capital_distribution_payments?capital_distribution_id=#{@dist.id}"]

  # @return [Hash, Array, nil] the tool's JSON; nil when it refused or failed
  def read(name, **args)
    return nil unless @tools[name]

    parsed = JSON.parse(McpToolBridge.split_cut(@tools.fetch(name).execute(**args).to_s).first)
    parsed.is_a?(Hash) && parsed["error"] ? nil : parsed
  rescue JSON::ParserError, KeyError
    nil
  end

  def read_rows
    query = { capital_distribution_ids: [@dist.id] }
    counted = read("list_capital_distribution_payments", **query, aggregate: "count")
    listed = read("list_capital_distribution_payments", **query, sort: "investor_name asc", limit: LIST_LIMIT)
    return nil unless listed.is_a?(Array) && counted.is_a?(Hash)

    [listed.map { |row| row_from(row) }, counted["count"].to_i]
  end

  def row_from(row)
    Row.new(id: row["id"], investor: row["investor"].to_s, folio: row["folio_id"].to_s, gross: amount(row["gross_payable"]), net: amount(row["net_payable"]),
            percentage: row["percentage"].to_s.to_d, income: amount(row["income"]), fvr: amount(row["cost_of_investment"]), completed: row["completed"] == true, notified: row["notification_sent"] == true)
  end

  # "₹1,500,000.00" or "-$5.00" -> a number in major units
  def amount(text) = text.to_s.gsub(/[^\d.-]/, "").then { |digits| digits.match?(/\d/) ? digits.to_d : 0.to_d }

  def cents(value) = (value.to_d / 100).round(2).to_f

  def money_fact(label, value) = @sheet.fact(label, value.to_f, unit: "currency", currency: @currency)

  def people(count) = "#{count} #{'investor'.pluralize(count)}"

  # Cuts a tool's text at the last sentence that fits, else at a word, and says it was cut
  def clip(text, limit)
    text = text.to_s.squish
    return text if text.length <= limit

    head = text[0, limit - 1]
    sentence = head[/\A.*[.!?](?=\s)/m]
    sentence && sentence.length > limit / 2 ? sentence : "#{head[/\A.*(?=\s)/m] || head}…"
  end

  # ---- Layout -------------------------------------------------------------------------------------------------------------------
  # What the card shows beside the findings (owner asked for it on Dec 19, 2026): a verdict, key numbers and the payments still to be
  # marked paid. All of it comes from what was already read, formatted by JarvisReviewFormat; a failed read leaves just the verdict.

  def build_layout(rows, total)
    layout = @sheet.layout
    verdict, tone = verdict_for(rows, total)
    layout.verdict(verdict, tone: tone)
    layout_tiles(layout, rows, total)
    layout_pending_table(layout, rows) if rows
  end

  def money(value) = JarvisReviewFormat.money(value, @currency)

  def verdict_for(rows, total)
    return ["The distribution's payments could not be read, so they were not checked.", "warn"] unless rows
    return ["The distribution is not approved and its date has passed #{days_since} days ago.", "bad"] if past_date? && !@dist.approved && !@dist.manual_generation
    return ["No investor has a payment in this distribution yet.", "bad"] if total.zero?

    pending = rows.count { |r| !r.completed }
    return ["Every payment is marked completed.", "good"] if pending.zero?

    ["#{pending} of #{total} payments are not marked completed#{" and the date passed #{days_since} days ago" if past_date?}.", past_date? && @dist.approved ? "bad" : "warn"]
  end

  def layout_tiles(layout, rows, total)
    layout.tile("Gross", money(cents(@dist.gross_amount_cents)))
    layout.tile("Net to investors", money(cents(@dist.distribution_amount_cents)))
    paid = cents(@dist.completed_distribution_amount_cents)
    layout.tile("Paid out", money(paid), sub: ("#{JarvisReviewFormat.percent(paid / net_major * 100)} of net" if net_major.positive?))
    layout.tile("Distribution date", JarvisReviewFormat.date(@dist.distribution_date), sub: date_sub, tone: (past_date? && rows&.any? { |r| !r.completed } ? "bad" : "neutral")) if @dist.distribution_date
    layout.tile("Payments completed", "#{rows.count(&:completed)} of #{total}") if rows
  end

  def net_major = cents(@dist.distribution_amount_cents)

  def date_sub
    days = (@dist.distribution_date - @today).to_i
    days.negative? ? "#{-days} days ago" : "in #{days} days"
  end

  # Payments not yet marked completed, the biggest net first; the comment says what holds each one up
  def layout_pending_table(layout, rows)
    pending = rows.reject(&:completed).sort_by { |r| -r.net }
    return if pending.empty?

    table_rows = pending.first(JarvisReviewLayout::ROWS).map do |r|
      { cells: [r.investor, money(r.gross), money(r.net), payment_comment(r)], link: "/capital_distribution_payments/#{r.id}", tone: (past_date? && @dist.approved ? "bad" : nil) }.compact
    end
    layout.table("Payments not completed", ["Investor", { label: "Gross", num: true }, { label: "Net", num: true }, "Comment"], table_rows, total: pending.size)
  end

  def payment_comment(row)
    return "Net is negative" if row.net.negative?
    return "Distribution not approved" unless @dist.approved
    return "Overdue #{days_since} days" if past_date?

    "Not marked completed"
  end

  # ---- Where the distribution stands ----------------------------------------------------------------------------------------------

  def stand_facts
    @approved = @sheet.fact("Distribution approved", @dist.approved ? "Yes" : "No", unit: "text")
    @date = @sheet.fact("Distribution date", @dist.distribution_date.iso8601, unit: "date") if @dist.distribution_date
  end

  def past_date? = @dist.distribution_date.present? && @dist.distribution_date < @today

  # Something undone on an approved distribution is high once its date has passed; on one not yet approved it is only a note
  def overdue_severity
    return "low" unless @dist.approved

    past_date? ? "high" : "medium"
  end

  def days_fact = @days_fact ||= @sheet.fact("Days past the distribution date", days_since, unit: "days")

  def days_since = (@today - @dist.distribution_date).to_i

  def diagnosis_flags(diagnosis)
    return unless diagnosis.is_a?(Hash)

    if (step = diagnosis["current_step"]).present?
      fact = @sheet.fact("Step the distribution is waiting on", clip([step["name"], step["message"]].compact.join(": "), 200), unit: "text")
      @sheet.flag("medium", SECTIONS[0], "The distribution is waiting on its step \"#{step['name']}\": #{step['message']}", [fact, @approved],
                  key: "waiting_step", actions: [open_dist])
    end
    Array(diagnosis["findings"]).each do |finding|
      next if finding["about"] == diagnosis.dig("current_step", "name")

      fact = @sheet.fact("Check: #{finding['about']}".truncate(80), clip(finding["message"], 600), unit: "text")
      # Totals is payment_totals_drift: the distribution's Income / FVR / Reinvestment against its payments, a figure edited after payments were made
      severity = finding["about"] == "Totals" ? "medium" : DIAGNOSIS_SEVERITY.fetch(finding["severity"].to_s, "low")
      @sheet.flag(severity, SECTIONS[0], clip("#{finding['about']}: #{finding['message']}", finding["about"] == "Totals" ? 600 : 460), [fact],
                  kind: (finding["about"] == "Totals" ? "data" : nil), key: "check_#{finding['about'].to_s.parameterize(separator: '_')}", actions: [open_dist])
    end
    # Imported / recorded-only distributions are exempt from approval
    return unless @date && past_date? && !@dist.approved && !@dist.manual_generation

    days = days_fact
    @sheet.flag("high", SECTIONS[0], "The distribution date has passed (#{days_since} days ago) and the distribution is not approved.", [@date, days, @approved],
                key: "overdue_not_approved", actions: [open_dist])
  end

  # ---- Amounts and totals --------------------------------------------------------------------------------------------------

  def amount_flags(rows, total)
    @gross = money_fact("Gross amount of the distribution (before tax and deductions)", cents(@dist.gross_amount_cents))
    @net = money_fact("Net amount of the distribution (what investors receive)", cents(@dist.distribution_amount_cents))
    deductions = (@dist.gross_amount_cents.to_d - @dist.distribution_amount_cents.to_d) / 100
    deductions_flag(deductions)
    return if rows.size < total || rows.empty?

    reconcile("Gross", @dist.gross_amount_cents, rows.sum(&:gross), @gross)
    reconcile("Net", @dist.distribution_amount_cents, rows.sum(&:net), @net)
    negative = rows.select { |r| r.net.negative? }
    return if negative.empty?

    @sheet.flag("high", SECTIONS[1], "#{people(negative.size)} #{negative.size == 1 ? 'has' : 'have'} a negative net payable. Named: #{negative.first(named_limit).map(&:investor).join(', ')}.",
                [@sheet.fact("Investors with a negative net payable", negative.size)],
                kind: "data", key: "negative_net", actions: [open_payments])
  end

  # Gross higher than net is normal (tax, expenses, reinvestment come off); the reader is told how much and where carry and fee stand
  def deductions_flag(deductions)
    if deductions.positive?
      facts = [@gross, @net, money_fact("Taken off between gross and net (tax, expenses, reinvestment)", deductions.round(2))]
      fee = cents(@dist.fee_cents)
      facts << money_fact("Fee of the distribution", fee) if fee.positive?
      @sheet.flag("low", SECTIONS[1], "Gross is higher than net by the amount taken off between them (tax, expenses and reinvestment). Carry or fee booked as expense or tax-type fees can be inside that difference.", facts, kind: "info", key: "gross_net_gap")
    elsif deductions.negative?
      @sheet.flag("high", SECTIONS[1], "The net amount is higher than the gross amount, which cannot be right.", [@gross, @net], kind: "data", key: "net_above_gross", actions: [open_dist])
    end
  end

  # The distribution's own roll-up against its payments added up in Ruby
  def reconcile(word, stored_cents, payments_sum, stored_fact)
    stored = stored_cents.to_d / 100
    return if (stored - payments_sum).abs <= TOLERANCE

    facts = [stored_fact, money_fact("#{word} of the payments added up", payments_sum.round(2)), money_fact("#{word}: difference", (stored - payments_sum).abs.round(2))]
    @sheet.flag("low", SECTIONS[1], "App totals out of sync: the #{word.downcase} stored on the distribution differs from its payments added up (both are roll-ups of the payments, so the app's own totals need recalculating). Edits to Income, FVR or Reinvestment after payments were made are reported under Totals.", facts, kind: "data", key: "totals_out_of_sync", actions: [open_dist])
  end

  # ---- Payments ---------------------------------------------------------------------------------------------------------------------

  def payment_flags(rows, total)
    @count = @sheet.fact("Payments in this distribution", total)
    seen = @sheet.fact("Payments read for this review", rows.size)
    @sheet.flag("low", SECTIONS[2], "Only #{rows.size} of #{total} payments were read; every figure below covers those #{rows.size}.", [seen, @count], kind: "info", key: "partial_read") if rows.size < total
    if total.zero?
      return @sheet.flag(@dist.approved ? "high" : "medium", SECTIONS[2], "No payments exist for this distribution, so no investor has been assigned an amount.", [@count, @approved], kind: "data", key: "no_payments", actions: [open_dist])
    end

    @sheet.fact("Payments marked completed", rows.count(&:completed))
    pending = rows.reject(&:completed)
    return if pending.empty?

    facts = [@sheet.fact("Payments not marked completed", pending.size), @count, money_fact("Net not yet marked paid", outstanding(pending))]
    text = "#{pending.size} of #{total} payments are not marked completed."
    if @date && past_date?
      text << " The distribution date passed #{days_since} days ago."
      facts += [@date, days_fact]
    end
    text << " The distribution is not approved." unless @dist.approved
    facts += named(pending.sort_by { |r| -r.net }, text, "net not marked paid")
    @sheet.flag(overdue_severity, SECTIONS[2], text, facts, key: "payments_pending", actions: [open_payments])
  end

  # The record's own net less what is completed is exact even when the list was capped; the read rows are the fallback
  def outstanding(pending)
    exact = cents(@dist.distribution_amount_cents.to_d - @dist.completed_distribution_amount_cents.to_d)
    exact.positive? ? exact : pending.sum(&:net).round(2)
  end

  # Each of the first NAMED investors' net as a fact; the names (and "and N others") go on the flag's text
  def named(list, text, what)
    shown = list.first(named_limit)
    ids = shown.map { |r| money_fact("#{r.investor}: #{what}", r.net) }
    text << " Named: #{shown.map(&:investor).join(', ')}"
    if list.size > shown.size
      ids << @sheet.fact("Others not named (#{what})", list.size - shown.size)
      text << " and #{list.size - shown.size} others"
    end
    text << "."
    ids
  end

  # Commitments of the fund with no payment row. Not for an evergreen settlement (only redeemers are paid) or a partly read list.
  def missing_flags(rows, total)
    # An Upload or non-generated distribution often pays only some investors (a class, or the exiting ones)
    return if rows.size < total || @dist.skip_journey? || @dist.distribution_on == "Upload" || !@dist.generate_payments

    paid = rows.to_set(&:folio)
    cutoff = @dist.distribution_date || @dist.created_at.to_date
    scope = Pundit.policy_scope(@user, ::CapitalCommitment).where(fund_id: @dist.fund_id)
    # The commitment date is when it began; created_at is only when the row was entered (a back-dated commitment is still owed its share)
    commitments = scope.where("capital_commitments.commitment_date <= ? OR (capital_commitments.commitment_date IS NULL AND capital_commitments.created_at <= ?)", cutoff, @dist.created_at).pluck(:folio_id, :investor_name)
    missing = commitments.reject { |folio, _name| paid.include?(folio.to_s) }
    return if missing.empty?

    facts = [@sheet.fact("Commitments with no payment in this distribution", missing.size), @sheet.fact("Commitments that existed when it was made", commitments.size)]
    text = "#{missing.size} of #{commitments.size} commitments have no payment in this distribution. " \
           "Named: #{missing.first(named_limit).map { |folio, name| "#{name} (#{folio})" }.join(', ')}"
    text << " and #{missing.size - named_limit} others" if missing.size > named_limit
    text << "."
    facts += missing_reasons(missing.first(EXPLAINED))
    @sheet.flag(@dist.approved ? "high" : "medium", SECTIONS[2], text, facts, kind: "data", key: "missing_payments", actions: [open_dist])
  end

  def missing_reasons(missing)
    missing.filter_map do |folio, name|
      why = read("why_no_distribution_payment", capital_distribution_id: @dist.id, folio_id: folio.to_s)
      next unless why.is_a?(Hash) && why["detail"]

      @sheet.fact("#{name}: why there is no payment", clip(why["detail"], 300), unit: "text")
    end
  end

  # A payment's pro-rata parts (Income and Face value for redemption, the figures share_for sets from the percentage) against the typical
  # amount per 1% of the folios paid (the median). Gross is not tested: folio-specific fees and unit classes legitimately move it.
  def share_flags(rows, total)
    return if @dist.distribution_on == "Upload" || rows.size < total

    odd = []
    { "income" => :income, "face value for redemption" => :fvr }.each do |label, part|
      sized = rows.select { |r| r.percentage.positive? && r[part].positive? }
      next if sized.size < 3

      ratios = sized.map { |r| r[part] / r.percentage }.sort
      typical = ratios[ratios.size / 2]
      sized.each do |r|
        expected = typical * r.percentage
        odd << [r, label, r[part], expected] if (r[part] - expected).abs > [TOLERANCE, expected * SHARE_SPREAD].max
      end
    end
    return if odd.empty?

    people_odd = odd.map(&:first).uniq
    facts = [@sheet.fact("Payments that differ from their percentage share", people_odd.size), @count]
    odd.first(named_limit).each do |r, label, paid, expected|
      facts << money_fact("#{r.investor}: #{label} paid", paid)
      facts << money_fact("#{r.investor}: #{label} by percentage share", expected.round(2))
    end
    facts += explanations(people_odd.first(EXPLAINED))
    text = "#{people_odd.size} of #{total} payments differ from the investor's percentage share of the distribution's income or face value for redemption. " \
           "Named: #{people_odd.first(named_limit).map(&:investor).join(', ')}#{" and #{people_odd.size - named_limit} others" if people_odd.size > named_limit}."
    text << " #{[people_odd.size, EXPLAINED].min} of #{people_odd.size} are explained below." if people_odd.size > EXPLAINED
    @sheet.flag("medium", SECTIONS[2], text, facts, kind: "data", key: "share_differs", actions: [open_payments])
  end

  # Why those few differ, in the app's own words (explain_distribution_payment)
  def explanations(rows)
    rows.filter_map do |row|
      explained = read("explain_distribution_payment", capital_distribution_payment_id: row.id)
      next unless explained.is_a?(Hash)

      parts = [explained["how_made"], (explained["gross_vs_net"] if explained["gross_vs_net"].is_a?(String)),
               ("Figures were edited by hand after the payment was made" if explained["edited"].present?),
               ("The distribution was edited after the payment was made" if explained["distribution_changed"].present?)].compact
      @sheet.fact("#{row.investor}: why the amount is what it is", clip(parts.join(". "), 300), unit: "text")
    end
  end

  # ---- Notices and units ------------------------------------------------------------------------------------------------------------

  # A notice goes out only for a completed payment of an approved distribution that is not imported and whose folio is not skip_doc_gen,
  # and only when sending on completion is switched on. Only those are counted.
  def notice_flags(rows, _total)
    return if @dist.manual_generation

    unless @dist.send_notification_on_complete
      return @sheet.flag("low", SECTIONS[3], "Sending the notice when a payment is completed is switched off for this distribution, so no notice goes out automatically.",
                         [@sheet.fact("Send notification on completion", "Off", unit: "text")], kind: "info", key: "notice_switched_off", actions: [open_dist])
    end
    skip = skip_folios
    eligible = rows.select { |r| r.completed && skip.exclude?(r.folio) }
    unsent = eligible.reject(&:notified)
    return if unsent.empty?

    facts = [@sheet.fact("Completed payments whose notice has not been sent", unsent.size), @sheet.fact("Completed payments eligible for a notice", eligible.size), @approved]
    text = "The distribution notice has not been sent to #{unsent.size} of #{eligible.size} completed payments"
    text << (@dist.approved ? "." : ", and the distribution is not approved, so no notice can go out yet.")
    if @dist.approved && unsent.size < eligible.size
      text << " Named: #{unsent.first(named_limit).map(&:investor).join(', ')}"
      text << " and #{unsent.size - named_limit} others" if unsent.size > named_limit
      text << "."
    end
    @sheet.flag(overdue_severity, SECTIONS[3], text, facts, key: "notices_unsent", actions: [open_dist, open_payments])
  end

  # Folios of commitments marked skip_doc_gen (no notices for them)
  def skip_folios
    ids = @dist.skip_doc_gen_commitment_ids
    ids.empty? ? Set.new : CapitalCommitment.where(id: ids).pluck(:folio_id).to_set(&:to_s)
  end

  # Completed payments with no units redeemed, by the unit engine's own reasons, read for the first few completed payments
  def units_flags(rows)
    return unless @tools["why_no_units_redeemed"] && @dist.cost_of_investment_cents.to_d.positive?

    checked = rows.select(&:completed).first(UNITS_CHECKED)
    return if checked.empty?

    gaps = checked.filter_map do |row|
      result = read("why_no_units_redeemed", capital_distribution_payment_id: row.id)
      [row, Array(result["reasons"]).map(&:to_s)] if result.is_a?(Hash) && result["reasons"].present?
    end
    # A fund without unit types does not redeem units at all: that is not a gap
    gaps.reject! { |_row, why| why == [NO_UNIT_TYPES] }
    return if gaps.empty?

    facts = [@sheet.fact("Completed payments checked for units redeemed", checked.size), @sheet.fact("Of those, with no units redeemed", gaps.size)]
    gaps.first(EXPLAINED).each { |row, why| facts << @sheet.fact("#{row.investor}: why no units were redeemed", clip(why.join("; "), 300), unit: "text") }
    @sheet.flag("medium", SECTIONS[3], "#{gaps.size} of #{checked.size} completed payments checked have no units redeemed. Named: #{gaps.first(named_limit).map { |row, _| row.investor }.join(', ')}.", facts,
                kind: "data", key: "no_units", actions: [open_payments])
  end
end
