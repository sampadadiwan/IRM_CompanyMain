# frozen_string_literal: true

# The pack for "review this investor (LP)" (reviews design §3.8, rule ids LP-*). One investor, across every fund the user can see:
#
#   commitments   committed, called, collected, uncalled, distributed per fund currency (the investor's folios, as the user's Pundit scope shows them)
#   remittances   list_capital_remittances for those folios: who is late and by how many days, repeated lateness, notices not sent
#   payments      list_capital_distribution_payments for those folios: paid versus pending
#   KYC           status and expiry of the KYCs of the investor (status and dates only, never PAN, bank or address)
#   balance       explain_commitment_balance for the largest folios: the stored totals against the remittances' sums
#
# Three traps, all handled here:
#   - money is never added across currencies: every total is per fund currency, and a folio held in a different currency from its fund is
#     flagged on its own (CapitalCommitment amounts are in the FUND's currency, the folio_* columns in the folio's)
#   - "late" is a balance still owed on a call whose due date has passed, whatever the remittance's status word says: a remittance is only
#     "Overdue" once verified, so unpaid or paid-but-unverified ones are late and still "Pending"
#   - a list the pack read only in part is never totalled: "N of M" is a fact and a flag
# The ::CapitalCall model is written with leading colons: inside this namespace a bare CapitalCall would be the call review's builder.
class JarvisReviewPack::Investor # rubocop:disable Style/ClassAndModuleChildren
  include JarvisReviewPack::Configurable

  SECTIONS = ["Commitments", "Late payments", "Notices", "Distributions", "KYC and onboarding", "Folio currency and balances"].freeze
  # Same as CapitalRemittance#set_status: a balance within 10 of zero is settled
  TOLERANCE = 10
  # Now setting(:names_per_line), from the firm's review template; the default is in config/jarvis_review_settings.yml
  LIST_LIMIT = 500
  COMMITMENT_LIMIT = 1000
  # How many folios get their own explain_commitment_balance read (one tool call each)
  EXPLAINED = 5
  # Now setting(:kyc_warning_days), from the firm's review template; the default is in config/jarvis_review_settings.yml
  KYC_LIMIT = 50
  # A call whose notice never went out matters while it is open or this recent (days past its due date)
  # Now setting(:notice_recent_days), from the firm's review template; the default is in config/jarvis_review_settings.yml
  READ_ERROR = "The investor's remittances could not be read, so nothing about late payments or notices was checked."

  Row = Struct.new(:id, :call_id, :call, :fund, :currency, :due_date, :approved, :call_amount, :collected, :due, :status, :verified, :notified,
                   :payment_date, :exempt, :folio_due, :commitment_id, keyword_init: true)

  # @return [::Investor, nil] only when the user's scope and policy both let them see the investor (another firm's reads as missing)
  def self.find(user, id)
    number = Integer(id.to_s, exception: false)
    investor = number && Pundit.policy_scope(user, ::Investor).find_by(id: number)
    investor if investor && Pundit.policy(user, investor).show?
  end

  # @return [String, nil]
  def self.subject_for(user, id)
    investor = find(user, id)
    investor && "investor #{investor.investor_name}"
  end

  def initialize(user:, id:, on_step: nil)
    @user = user
    @id = id
    @on_step = on_step
    @today = Time.zone.today
    @sheet = JarvisReviewPack::Sheet.new(@today)
  end

  # @return [JarvisReviewPack::Pack, nil] nil when the user cannot see the investor or the reading tools are not offered to them
  def build
    @investor = self.class.find(@user, @id)
    return nil unless @investor

    @tools = McpToolBridge.tools_for(user: @user, entity: @user.entity).index_by(&:name)
    return nil unless @tools["list_capital_remittances"] && @tools["list_capital_distribution_payments"]

    step("Reading the investor's commitments")
    read_commitments
    if @commitments.empty?
      @sheet.flag("medium", SECTIONS[0], "#{@investor.investor_name} has no commitments in any fund you can see.", [@sheet.fact("Commitments of this investor", 0)],
                  kind: "data", actions: [investor_action], key: "no_commitments")
    else
      position_flags
      step("Reading each remittance")
      payment_flags
      step("Reading distributions")
      distribution_flags
      step("Checking KYC and onboarding")
      kyc_flags
      onboarding_flags
      step("Checking folio currency and balances")
      currency_flags
      balance_flags
    end
    build_layout
    JarvisReviewPack::Pack.new(kind: "investor", id: @investor.id, subject: "investor #{@investor.investor_name}", as_of: @today,
                               sections: SECTIONS, facts: @sheet.facts, flags: @sheet.ordered_flags, layout: @sheet.layout.to_h)
  end

  private

  def step(label) = @on_step&.call(label)

  # ---- Buttons on the findings: only paths that exist in config/routes -------------------------------------------------------------

  def investor_action = ["Open investor", "/investors/#{@investor.id}"]

  # The first folio's page; a finding about several folios points at the biggest one and names the rest in its text
  def commitment_action(list) = list.empty? ? nil : ["Open commitment", "/capital_commitments/#{list.first.id}"]

  def remittance_action(rows) = rows.empty? ? nil : ["Open remittance", "/capital_remittances/#{rows.first.id}"]

  def kyc_action(kycs) = kycs.empty? ? nil : ["Open KYC", "/investor_kycs/#{kycs.first.id}"]

  # ---- The layout: verdict, tiles and tables the card draws --------------------------------------------------------------------------
  # Why: the owner wants the numbers and the late calls at a glance, formatted in Ruby (never by the model). Money is shown in ONE
  # currency (the one with the most committed) because amounts are never added across currencies; a second currency is said in a tile's note.

  def build_layout
    layout = @sheet.layout
    return layout.verdict("The investor's commitments, calls and payments could not all be read.", tone: "warn") if @commitments.to_a.empty? || @remittance_rows.nil?

    layout_verdict(layout)
    layout_tiles(layout)
    commitments_table(layout)
    open_calls_table(layout)
  end

  # The currency with the biggest commitment: the one the tiles are in
  def main_currency
    @main_currency ||= @commitments.group_by { |c| c.fund.currency }.max_by { |_, list| list.sum(&:committed_amount_cents) }.first
  end

  def main_folios = @commitments.select { |c| c.fund.currency == main_currency }

  def other_currencies = @commitments.map { |c| c.fund.currency }.uniq - [main_currency]

  def sum_major(list, &) = list.sum { |c| yield(c).to_d } / 100

  # Money still owed on calls past their due date, in the main currency
  def overdue_total = @owing_rows.to_a.select { |r| r.currency == main_currency }.sum(&:due)

  def layout_verdict(layout)
    late = @owing_rows.to_a
    if late.any?
      worst = late.map { |r| days_late(r) }.max
      layout.verdict("#{JarvisReviewFormat.money(overdue_total, main_currency)} is overdue on #{late.size} #{'call'.pluralize(late.size)}, the oldest #{worst} days late.", tone: "bad")
    elsif @no_kyc || @kycs.to_a.any? { |k| !k.verified || (k.expiry_date && k.expiry_date < @today) }
      layout.verdict("Nothing is overdue, but the KYC needs attention before the next call.", tone: "warn")
    else
      layout.verdict("In good standing: nothing overdue across #{@commitments.size} #{'commitment'.pluralize(@commitments.size)}.", tone: "good")
    end
  end

  def layout_tiles(layout)
    folios = main_folios
    committed = sum_major(folios, &:committed_amount_cents)
    called = folios.sum { |c| called_with_fees(c) }
    paid = folios.sum { |c| paid_on_approved(c) }
    distributed = folios.sum { |c| @net_paid[c.id].to_d } / 100
    cur = main_currency
    layout.tile("Committed", JarvisReviewFormat.money(committed, cur), sub: other_currencies.any? ? "also #{other_currencies.join(', ')}" : "#{@commitments.size} #{'folio'.pluralize(@commitments.size)}")
    layout.tile("Called", JarvisReviewFormat.money(called, cur), sub: "approved calls, with fees")
    layout.tile("Paid", JarvisReviewFormat.money(paid, cur), sub: paid_sub(paid, called), tone: (paid - called).abs <= TOLERANCE ? "good" : "warn")
    layout.tile("Outstanding", JarvisReviewFormat.money(overdue_total, cur), sub: overdue_total.positive? ? "past due" : "nothing overdue", tone: overdue_total.positive? ? "bad" : "good")
    layout.tile("Distributed", JarvisReviewFormat.money(distributed, cur), sub: "net, completed")
    layout.tile("KYC", kyc_tile_text[0], tone: kyc_tile_text[1])
  end

  # @return [Array(String, String)] the KYC tile's words and tone, from the KYCs the folios link to
  def kyc_tile_text
    kycs = @kycs.to_a
    return ["None linked", "bad"] if kycs.empty?
    return %w[Expired bad] if kycs.any? { |k| k.expiry_date && k.expiry_date < @today }
    return ["Not verified", "warn"] unless kycs.all?(&:verified)

    kycs.all?(&:docs_completed) ? %w[Verified good] : ["Docs missing", "warn"]
  end

  def commitments_table(layout)
    rows = @commitments.map { |c| commitment_row(c) }
    layout.table("Commitments", [{ label: "Fund" }, { label: "Committed", num: true }, { label: "Called", num: true }, { label: "Paid", num: true }, { label: "Comment" }],
                 rows, total: @commitment_total)
  end

  def commitment_row(commitment)
    cur = commitment.fund.currency
    called = called_with_fees(commitment)
    paid = paid_on_approved(commitment)
    note = commitment_note(commitment, called, paid)
    { cells: [commitment.fund.name, JarvisReviewFormat.money(commitment.committed_amount_cents.to_d / 100, cur), JarvisReviewFormat.money(called, cur),
              JarvisReviewFormat.money(paid, cur), note], link: "/capital_commitments/#{commitment.id}", tone: note.present? ? "warn" : nil }.compact
  end

  def commitment_note(commitment, called, paid)
    notes = []
    notes << "Onboarding not complete" unless commitment.onboarding_completed
    notes << "No KYC linked" if commitment.investor_kyc_id.nil?
    notes << "#{JarvisReviewFormat.money(called - paid, commitment.fund.currency)} called, not paid" if called - paid > TOLERANCE
    notes.join("; ")
  end

  # Paid above called is not good news (a refund owed or cash not allocated), so it says so rather than showing a percentage over 100
  def paid_sub(paid, called)
    return nil unless called.positive?
    return "#{JarvisReviewFormat.money(paid - called, main_currency)} more than called" if paid - called > TOLERANCE

    "#{JarvisReviewFormat.percent(paid / called * 100)} of called"
  end

  # Called and paid on approved calls only, fees included on both sides, in major units
  def called_with_fees(commitment) = (@approved_calls[:call][commitment.id].to_d + @approved_calls[:fee][commitment.id].to_d) / 100

  def paid_on_approved(commitment) = @approved_calls[:paid][commitment.id].to_d / 100

  # Calls past their due date with a balance owed, longest wait first; the comment says how late
  def open_calls_table(layout)
    late = @owing_rows.to_a.sort_by { |r| -days_late(r) }
    return if late.empty?

    rows = late.map do |r|
      { cells: [r.call, JarvisReviewFormat.money(owed(r), r.currency), JarvisReviewFormat.date(r.due_date), "Overdue #{days_late(r)} days"], link: "/capital_remittances/#{r.id}", tone: "bad" }
    end
    layout.table("Open calls", [{ label: "Call" }, { label: "Due", num: true }, { label: "Due date" }, { label: "Comment" }], rows, total: late.size)
  end

  # ---- Reading --------------------------------------------------------------------------------------------------------------------

  # @return [Hash, Array, nil] the tool's JSON; nil when it refused or failed
  def read(name, **args)
    parsed = JSON.parse(McpToolBridge.split_cut(@tools.fetch(name).execute(**args).to_s).first)
    parsed.is_a?(Hash) && parsed["error"] ? nil : parsed
  rescue JSON::ParserError, KeyError
    nil
  end

  # "₹1,500,000.00" or "-$5.00" -> a number in major units
  def amount(text) = text.to_s.gsub(/[^\d.-]/, "").then { |digits| digits.match?(/\d/) ? digits.to_d : 0.to_d }

  def cents(value) = (value.to_d / 100).round(2).to_f

  # The investor's folios as the user's Pundit scope shows them
  def read_commitments
    scope = Pundit.policy_scope(@user, ::CapitalCommitment).where(investor_id: @investor.id)
    @commitment_total = scope.count
    # Largest first WITHIN each fund currency (paise and cents are never ranked against each other); the folios the balance check reads
    # are then taken round-robin across currencies
    loaded = scope.includes(:fund).order(committed_amount_cents: :desc).limit(COMMITMENT_LIMIT).to_a
    @commitments = loaded.group_by { |c| c.fund.currency }.values.flatten(1)
    @by_id = @commitments.index_by(&:id)
    @by_fund_folio = @commitments.index_by { |c| [c.fund.name, c.folio_id] }
    @approved_calls = approved_call_sums
    @net_paid = net_paid_sums
  end

  # Called and fees on APPROVED calls only, in SQL: the commitment's own call_amount_cents counter also counts remittances of draft calls
  def approved_call_sums
    base = CapitalRemittance.joins(:capital_call).where(capital_commitment_id: @commitments.map(&:id), capital_calls: { approved: true })
    # paid: collected on the same approved calls, so the layout's Called and Paid tiles count the same calls (owner review, Dec 19, 2026:
    # the commitment's collected counter also holds draft calls' payments and fees, and read as "paid more than called")
    { call: base.group(:capital_commitment_id).sum(:call_amount_cents), fee: base.group(:capital_commitment_id).sum(:other_fee_cents),
      paid: base.group(:capital_commitment_id).sum(:collected_amount_cents) }
  end

  # Net of completed payments, in SQL (the commitment's distribution_amount_cents counter is GROSS and counts pending payments too)
  def net_paid_sums
    CapitalDistributionPayment.where(capital_commitment_id: @commitments.map(&:id), completed: true).group(:capital_commitment_id).sum(:net_payable_cents)
  end

  # One folio per currency at a time, so a USD folio is balance-checked as well as the largest INR ones
  def explained_folios
    @commitments.group_by { |c| c.fund.currency }.values.then { |lists| lists.first.zip(*lists.drop(1)).flatten.compact }.first(EXPLAINED)
  end

  def commitment_names(list) = list.first(named_limit).map { |c| "#{c.fund.name} (folio #{c.folio_id})" }.join(", ")

  def fact_value(id) = @sheet.facts.find { |fact| fact[:id] == id }[:value]

  # ---- Commitments ----------------------------------------------------------------------------------------------------------------

  # Totals per fund currency, never across: one set of facts for each currency the investor holds
  def position_flags
    fund_count = @commitments.map(&:fund_id).uniq.size
    ids = [@sheet.fact("Commitments of this investor", @commitments.size), @sheet.fact("Funds the investor is committed to", fund_count)]
    if @commitments.size < @commitment_total
      @sheet.flag("low", SECTIONS[0], "Only #{@commitments.size} of #{@commitment_total} commitments were read; every figure covers those #{@commitments.size}.",
                  [@sheet.fact("Commitments read for this review", @commitments.size), @sheet.fact("Commitments of this investor in all", @commitment_total)],
                  kind: "data", key: "commitments_partly_read")
    end
    @commitments.group_by { |c| c.fund.currency }.each { |currency, list| ids += position_facts(currency, list) }
    currencies = @commitments.map { |c| c.fund.currency }.uniq
    text = "#{@commitments.size} #{'commitment'.pluralize(@commitments.size)} in #{fund_count} #{'fund'.pluralize(fund_count)}. " \
           "Committed, called (approved calls only, fees left out), collected (verified payments, fee payments included, so called minus collected is not what is owed), uncalled and distributed (net, completed payments) amounts are given for each fund currency separately"
    text << (currencies.size > 1 ? ": #{currencies.join(', ')}. They are never added across currencies." : ".")
    @sheet.flag("low", SECTIONS[0], text, ids, kind: "info", key: "position_summary")
    overcalled_flag
  end

  def position_facts(currency, list)
    sum = ->(field) { cents(list.sum { |c| c.public_send(field).to_d }) }
    committed = sum.call(:committed_amount_cents)
    called = cents(list.sum { |c| @approved_calls[:call][c.id].to_d })
    fees = cents(list.sum { |c| @approved_calls[:fee][c.id].to_d })
    [@sheet.fact("Committed (#{currency})", committed, unit: "currency", currency: currency),
     @sheet.fact("Called, approved calls only, excluding fees (#{currency})", called, unit: "currency", currency: currency),
     @sheet.fact("Other fees on approved calls (#{currency})", fees, unit: "currency", currency: currency),
     @sheet.fact("Collected, verified payments only, including fee payments (#{currency})", sum.call(:collected_amount_cents), unit: "currency", currency: currency),
     @sheet.fact("Uncalled, from approved calls (#{currency})", [committed - called, 0].max.round(2), unit: "currency", currency: currency),
     @sheet.fact("Distributed, net of completed payments (#{currency})", cents(list.sum { |c| @net_paid[c.id].to_d }), unit: "currency", currency: currency),
     @sheet.fact("Gross allocated in distributions, including pending payments (#{currency})", sum.call(:distribution_amount_cents), unit: "currency", currency: currency)]
  end

  # Called beyond the commitment: the record disagrees with itself
  def overcalled_flag
    over = @commitments.select { |c| @approved_calls[:call][c.id].to_d > c.committed_amount_cents + (TOLERANCE * 100) }
    return if over.empty?

    @sheet.flag("medium", SECTIONS[0], "#{over.size} #{'folio'.pluralize(over.size)} #{over.size == 1 ? 'has' : 'have'} been called for more than the commitment on approved calls. Named: #{commitment_names(over)}.",
                [@sheet.fact("Folios called for more than committed", over.size)],
                kind: "data", actions: [commitment_action(over)].compact, key: "overcalled")
  end

  # ---- Late payments and notices --------------------------------------------------------------------------------------------------

  def payment_flags
    rows, total = read_rows
    unless rows
      @sheet.flag("high", SECTIONS[1], READ_ERROR, [@sheet.fact("Remittances read", 0)], kind: "data", key: "remittances_unread")
      return
    end
    count = @sheet.fact("Remittances of this investor", total)
    if rows.size < total
      @sheet.flag("medium", SECTIONS[1], "Only the newest #{rows.size} of #{total} remittances were read; every figure below covers those #{rows.size}.",
                  [@sheet.fact("Remittances read for this review", rows.size), count], kind: "data", key: "remittances_partly_read")
    end
    late = rows.select { |r| late?(r) }
    @remittance_rows = rows
    @owing_rows = late
    overpaid_flag(rows)
    late_flags(late, count)
    repeated_flag(late, rows)
    unverified_flag(rows)
    notice_flags(rows, count)
  end

  def read_rows
    ids = @commitments.map(&:id)
    counted = read("list_capital_remittances", query: { capital_commitment_id_in: ids }, aggregate: "count")
    listed = read("list_capital_remittances", query: { capital_commitment_id_in: ids }, sort: "remittance_date desc", limit: LIST_LIMIT)
    return nil unless listed.is_a?(Array) && counted.is_a?(Hash)

    calls = Pundit.policy_scope(@user, ::CapitalCall).where(id: listed.pluck("capital_call_id").compact.uniq).select(:id, :due_date, :approved, :manual_generation).index_by(&:id)
    rows = listed.filter_map { |row| row_from(row, calls) }
    folio_dues(rows)
    [rows, counted["count"].to_i]
  end

  def row_from(row, calls)
    commitment = @by_id[row["capital_commitment_id"]]
    return nil unless commitment

    call = calls[row["capital_call_id"]]
    Row.new(id: row["id"], commitment_id: commitment.id, call_id: row["capital_call_id"], call: row["capital_call"].to_s, fund: commitment.fund.name, currency: commitment.fund.currency,
            due_date: call&.due_date, approved: call&.approved == true, call_amount: amount(row["call_amount"]), collected: amount(row["collected_amount"]),
            due: amount(row["due_amount"]), status: row["status"].to_s, verified: row["verified"] == true, notified: row["notification_sent"] == true,
            payment_date: row["payment_date"], exempt: call&.manual_generation == true)
  end

  # A folio held in another currency settles in ITS currency (CapitalRemittance#set_status uses folio_due_amount), so the 10 tolerance is
  # applied there for those rows
  def folio_dues(rows)
    foreign = rows.select { |r| foreign_folio?(r) }
    return if foreign.empty?

    sums = CapitalRemittance.where(id: foreign.map(&:id)).pluck(:id, :folio_call_amount_cents, :folio_other_fee_cents, :folio_collected_amount_cents)
    dues = sums.to_h { |id, call, fee, paid| [id, cents(call.to_d + fee.to_d - paid.to_d)] }
    foreign.each { |r| r.folio_due = dues[r.id] }
  end

  def foreign_folio?(row)
    commitment = @by_id[row.commitment_id]
    commitment&.folio_currency.present? && commitment.folio_currency != commitment.fund.currency
  end

  # The balance used for "owing": the folio-currency one where the folio is held in another currency
  def owed(row) = row.folio_due || row.due

  # A balance still owed on a call whose due date has passed
  # Only an approved call whose notice went out can make the LP late; a draft call or an unsent notice is the fund's own housekeeping
  def late?(row) = past_due_owing?(row) && row.approved && (row.notified || row.exempt)

  def past_due_owing?(row) = row.due_date && row.due_date < @today && owed(row) > TOLERANCE

  def days_late(row) = (@today - row.due_date).to_i

  # A named call's distance from its due date, as a days fact: the call's own number ("Call 5") is then a figure a cited fact backs
  def call_fact(row)
    return @sheet.fact("#{label(row)}: days past the due date", (@today - row.due_date).to_i, unit: "days") if row.due_date && row.due_date < @today

    @sheet.fact("#{label(row)}: days until the due date", row.due_date ? (row.due_date - @today).to_i : 0, unit: "days")
  end

  def label(row) = "#{row.call} of #{row.fund}"

  def late_flags(late, count)
    return if late.empty?

    facts = [@sheet.fact("Remittances past their due date with a balance owed", late.size), count]
    late.group_by(&:currency).each do |currency, list|
      facts << @sheet.fact("Owed past the due date (#{currency})", list.sum(&:due).to_f, unit: "currency", currency: currency)
    end
    worst = late.max_by { |r| days_late(r) }
    facts << @sheet.fact("Longest wait past a due date", days_late(worst), unit: "days")
    overdue = late.count { |r| r.status == "Overdue" }
    facts << @sheet.fact("Of those, remittances with the status Overdue", overdue) if overdue.positive?
    text = "#{late.size} of #{fact_value(count)} remittances are past their due date with a balance owed; the longest is #{days_late(worst)} days late " \
           "(#{label(worst)}). A remittance shows Overdue only once verified, so the others still read Pending."
    shown = late.sort_by { |r| -days_late(r) }.first(named_limit)
    shown.each do |r|
      facts << @sheet.fact("#{label(r)}: days late", days_late(r), unit: "days")
      facts << @sheet.fact("#{label(r)}: still owed", r.due.to_f, unit: "currency", currency: r.currency)
    end
    text << " Named: #{shown.map { |r| label(r) }.join(', ')}"
    text << " and #{late.size - shown.size} others" if late.size > shown.size
    text << "."
    @sheet.flag("high", SECTIONS[1], text, facts, who: "investor", actions: [remittance_action(shown)].compact, key: "late_payment")
  end

  # Late again and again: calls still owed past due plus settled calls paid after their due date
  def repeated_flag(late, rows)
    paid_late = rows.select { |r| !late?(r) && r.due_date && owed(r) <= TOLERANCE && r.approved && r.payment_date.present? && Date.parse(r.payment_date.to_s) > r.due_date }
    owed_calls = late.map(&:call_id).uniq.size
    paid_calls = paid_late.map(&:call_id).uniq.size
    return if owed_calls + paid_calls < 2

    facts = [@sheet.fact("Calls this investor is late on", owed_calls + paid_calls), @sheet.fact("Calls still owed past the due date", owed_calls),
             @sheet.fact("Calls paid after the due date", paid_calls)]
    named = (late + paid_late).first(named_limit)
    # Each named call is a fact, so the digits in its name ("Call 5") are backed by a fact the finding cites
    named.each do |r|
      facts << if late.include?(r)
                 @sheet.fact("#{label(r)}: days still owed past the due date", days_late(r), unit: "days")
               else
                 @sheet.fact("#{label(r)}: days paid after the due date", (Date.parse(r.payment_date.to_s) - r.due_date).to_i, unit: "days")
               end
    end
    @sheet.flag("high", SECTIONS[1], "This investor is late on #{owed_calls + paid_calls} calls: #{owed_calls} still owed past the due date and #{paid_calls} paid after the due date. " \
                                     "Named: #{named.map { |r| label(r) }.join(', ')}.", facts,
                who: "investor", actions: [remittance_action(named)].compact, key: "repeated_late")
  end

  # Paid above what was called: a refund is owed or cash is unallocated
  def overpaid_flag(rows)
    over = rows.select { |r| owed(r) < -TOLERANCE }
    return if over.empty?

    facts = [@sheet.fact("Remittances paid above what was called", over.size)]
    over.group_by(&:currency).each do |currency, list|
      facts << @sheet.fact("Overpaid (#{currency})", -list.sum { |r| r.due.to_f }, unit: "currency", currency: currency)
    end
    shown = over.first(named_limit)
    @sheet.flag("medium", SECTIONS[1], "#{over.size} #{'remittance'.pluralize(over.size)} #{over.size == 1 ? 'is' : 'are'} overpaid, so a refund is owed or cash is unallocated. Named: #{shown.map { |r| label(r) }.join(', ')}.", facts,
                kind: "data", actions: [remittance_action(shown)].compact, key: "overpaid")
  end

  # Money recorded but the fund team has not verified it: status stays Pending and the collected total leaves it out
  def unverified_flag(rows)
    recorded = rows.select { |r| r.collected.positive? && !r.verified }
    return if recorded.empty?

    facts = [@sheet.fact("Remittances with payments recorded but not verified", recorded.size)]
    recorded.group_by(&:currency).each do |currency, list|
      facts << @sheet.fact("Recorded but not verified (#{currency})", list.sum(&:collected).to_f, unit: "currency", currency: currency)
    end
    shown = recorded.first(named_limit)
    shown.each { |r| facts << call_fact(r) }
    @sheet.flag("medium", SECTIONS[1], "Payments are recorded but not verified on #{recorded.size} #{'remittance'.pluralize(recorded.size)}; they stay Pending and are left out of " \
                                       "collected until verified. Named: #{shown.map { |r| label(r) }.join(', ')}#{" and #{recorded.size - shown.size} others" if recorded.size > shown.size}.", facts,
                kind: "data", actions: [remittance_action(shown)].compact, key: "unverified_payments")
  end

  # Call notices that never went out on approved calls; sharper when the call is past due and the investor still owes
  def notice_flags(rows, count)
    # Imported or manually generated calls send no notice; old settled calls are history, not an open gap
    unsent = rows.select do |r|
      r.approved && !r.notified && !r.exempt && (past_due_owing?(r) || (r.due_date && r.due_date >= @today - setting(:notice_recent_days)))
    end
    return if unsent.empty?

    owing = unsent.count { |r| past_due_owing?(r) }
    facts = [@sheet.fact("Remittances whose call notice has not been sent (approved calls)", unsent.size), count]
    facts << @sheet.fact("Of those, past the due date with a balance owed", owing) if owing.positive?
    facts << @sheet.fact("Days a due date counts as recent for an unsent notice", setting(:notice_recent_days), unit: "days")
    shown = unsent.first(named_limit)
    shown.each { |r| facts << call_fact(r) }
    text = "The call notice has not been sent on #{unsent.size} of #{fact_value(count)} remittances although the call is approved (open, or due within the last #{setting(:notice_recent_days)} days)#{'; the investor cannot be called late on those' if owing.positive?}. Named: #{shown.map { |r| label(r) }.join(', ')}"
    text << " and #{unsent.size - shown.size} others" if unsent.size > shown.size
    text << "."
    @sheet.flag(owing.positive? ? "high" : "medium", SECTIONS[2], text, facts, actions: [remittance_action(shown)].compact, key: "notice_not_sent")
  end

  # ---- Distributions --------------------------------------------------------------------------------------------------------------

  def distribution_flags
    ids = @commitments.map(&:id)
    counted = read("list_capital_distribution_payments", fund_ids: @commitments.map(&:fund_id).uniq, query: { capital_commitment_id_in: ids }, aggregate: "count")
    listed = read("list_capital_distribution_payments", fund_ids: @commitments.map(&:fund_id).uniq, query: { capital_commitment_id_in: ids }, sort: "created_at asc", limit: LIST_LIMIT)
    unless listed.is_a?(Array) && counted.is_a?(Hash)
      @sheet.flag("medium", SECTIONS[3], "The investor's distribution payments could not be read, so nothing about distributions was checked.", [@sheet.fact("Distribution payments read", 0)], kind: "data", key: "distributions_unread")
      return
    end
    total = counted["count"].to_i
    count = @sheet.fact("Distribution payments to this investor", total)
    if listed.size < total
      @sheet.flag("low", SECTIONS[3], "Only #{listed.size} of #{total} distribution payments were read; every figure below covers those #{listed.size}.",
                  [@sheet.fact("Distribution payments read for this review", listed.size), count], kind: "data", key: "distributions_partly_read")
    end
    return if listed.empty?

    pending, paid = listed.partition { |p| p["completed"] != true }
    approved_ids = Pundit.policy_scope(@user, ::CapitalDistribution).where(id: pending.pluck("capital_distribution_id").compact.uniq, approved: true).pluck(:id)
    pending_approved, drafts = pending.partition { |p| approved_ids.include?(p["capital_distribution_id"]) }
    paid_flag(paid, count)
    pending_flag(pending_approved, count)
    draft_pending_flag(drafts)
    netting_flag(pending_approved)
  end

  # Payments under a distribution that was never approved: housekeeping, not money the investor is waiting for
  def draft_pending_flag(drafts)
    return if drafts.empty?

    @sheet.flag("low", SECTIONS[3], "#{drafts.size} #{'payment'.pluralize(drafts.size)} to this investor #{drafts.size == 1 ? 'sits' : 'sit'} under a distribution that is not approved yet, so #{drafts.size == 1 ? 'it is' : 'they are'} not counted as pending.",
                [@sheet.fact("Payments under distributions not yet approved", drafts.size)], kind: "data", key: "draft_distribution_payments")
  end

  # A payment waiting for an investor who still owes on a call that is past due: the fund may net or hold it
  def netting_flag(pending)
    owing = @owing_rows.to_a
    return if pending.empty? || owing.empty?

    @sheet.flag("medium", SECTIONS[3], "#{pending.size} approved distribution #{'payment'.pluralize(pending.size)} #{pending.size == 1 ? 'is' : 'are'} pending while the investor still owes on #{owing.size} past-due #{'remittance'.pluralize(owing.size)}; the two may need to be looked at together.",
                [@sheet.fact("Approved distribution payments pending, while calls are past due", pending.size), @sheet.fact("Past-due remittances still owed, while distributions are pending", owing.size)],
                key: "netting", actions: [investor_action])
  end

  def currency_of(payment) = @by_fund_folio[[payment["fund_name"], payment["folio_id"]]]&.fund&.currency

  def net_facts(label, payments)
    payments.group_by { |p| currency_of(p) }.filter_map do |currency, list|
      @sheet.fact("#{label} (#{currency})", list.sum { |p| amount(p["net_payable"]) }.to_f, unit: "currency", currency: currency) if currency
    end
  end

  def paid_flag(paid, count)
    return if paid.empty?

    facts = [@sheet.fact("Distribution payments completed", paid.size), count] + net_facts("Distributions paid, net", paid)
    @sheet.flag("low", SECTIONS[3], "#{paid.size} #{'distribution payment'.pluralize(paid.size)} to this investor #{paid.size == 1 ? 'is' : 'are'} completed; the net amounts are given per currency.", facts, kind: "good", key: "distributions_paid")
  end

  def pending_flag(pending, count)
    return if pending.empty?

    facts = [@sheet.fact("Distribution payments pending", pending.size), count] + net_facts("Distributions pending, net", pending)
    past = pending.select { |p| p["payment_date"].present? && Date.parse(p["payment_date"].to_s) < @today }
    facts << @sheet.fact("Pending payments already past their payment date", past.size) if past.any?
    unsent = pending.count { |p| p["notification_sent"] != true }
    facts << @sheet.fact("Pending payments whose notice has not been sent", unsent) if unsent.positive?
    text = "#{pending.size} of #{fact_value(count)} distribution payments are pending (not completed)"
    text << "; #{past.size} #{past.size == 1 ? 'is' : 'are'} already past the payment date" if past.any?
    text << ". #{unsent} #{unsent == 1 ? 'has' : 'have'} no notice sent" if unsent.positive?
    text << "."
    @sheet.flag(past.any? ? "high" : "medium", SECTIONS[3], text, facts, actions: [investor_action], key: "distributions_pending")
  end

  # ---- KYC and onboarding ---------------------------------------------------------------------------------------------------------

  # Status and dates only: PAN, bank and address columns are never selected
  def kyc_flags
    # Only the KYCs the folios are linked to: an expired KYC a newer one replaced is no longer anyone's KYC
    all_kycs = Pundit.policy_scope(@user, ::InvestorKyc).where(investor_id: @investor.id)
    linked = all_kycs.where(id: @commitments.filter_map(&:investor_kyc_id).uniq)
    linked_total = @linked_total = linked.count
    @kyc_total = linked_total
    kycs = linked
           .select(:id, :full_name, :kyc_type, :verified, :expiry_date, :docs_completed, :submission_status).order(:id).limit(KYC_LIMIT).to_a
    missing = @commitments.select { |c| c.investor_kyc_id.nil? }
    if missing.any?
      @sheet.flag("medium", SECTIONS[4], "#{missing.size} of #{@commitments.size} #{'folio'.pluralize(@commitments.size)} #{missing.size == 1 ? 'has' : 'have'} no KYC linked. Named: #{commitment_names(missing)}.",
                  [@sheet.fact("Folios with no KYC linked", missing.size), @sheet.fact("Folios of this investor", @commitments.size)],
                  kind: "data", who: "investor", actions: [commitment_action(missing)].compact, key: "no_kyc_linked")
    end
    @kycs = kycs
    @no_kyc = missing.any?
    return if kycs.empty?

    base = [@sheet.fact("KYCs linked to folios", linked_total), @sheet.fact("KYCs of this investor in all", all_kycs.count)]
    @sheet.flag("low", SECTIONS[4], "Only #{kycs.size} of #{linked_total} linked KYCs were read.", [@sheet.fact("Linked KYCs read", kycs.size), base.first], kind: "data", key: "kyc_partly_read") if kycs.size < linked_total
    expired_flag(kycs.select { |k| k.expiry_date && k.expiry_date < @today }, base)
    expiring_flag(kycs.select { |k| k.expiry_date && k.expiry_date >= @today && k.expiry_date <= @today + setting(:kyc_warning_days) }, base)
    unverified_kyc_flag(kycs.reject(&:verified), base)
  end

  def kyc_name(kyc) = kyc.full_name.presence || "KYC #{kyc.id}"

  def kyc_names(list) = list.first(named_limit).map { |k| kyc_name(k) }.join(", ")

  def expired_flag(expired, base)
    return if expired.empty?

    oldest = expired.min_by(&:expiry_date)
    days = (@today - oldest.expiry_date).to_i
    facts = base + [@sheet.fact("KYCs expired", expired.size), @sheet.fact("Oldest KYC expiry date", oldest.expiry_date.iso8601, unit: "date"),
                    @sheet.fact("Days since the oldest KYC expiry", days, unit: "days")]
    @sheet.flag("high", SECTIONS[4], "#{expired.size} of #{@linked_total} linked #{'KYC'.pluralize(expired.size)} #{expired.size == 1 ? 'has' : 'have'} expired; the oldest expired #{days} days ago. Named: #{kyc_names(expired)}.", facts, who: "investor", actions: [kyc_action(expired)].compact, key: "kyc_expired")
  end

  def expiring_flag(soon, base)
    return if soon.empty?

    next_up = soon.min_by(&:expiry_date)
    days = (next_up.expiry_date - @today).to_i
    facts = base + [@sheet.fact("KYC expiry warning window", setting(:kyc_warning_days), unit: "days"), @sheet.fact("KYCs expiring within the warning window", soon.size), @sheet.fact("Next KYC expiry date", next_up.expiry_date.iso8601, unit: "date"),
                    @sheet.fact("Days until the next KYC expiry", days, unit: "days")]
    @sheet.flag("medium", SECTIONS[4], "#{soon.size} of #{@linked_total} linked #{'KYC'.pluralize(soon.size)} #{soon.size == 1 ? 'expires' : 'expire'} within #{setting(:kyc_warning_days)} days; the next in #{days} days. Named: #{kyc_names(soon)}.", facts, who: "investor", actions: [kyc_action(soon)].compact, key: "kyc_expiring")
  end

  def unverified_kyc_flag(unverified, base)
    return if unverified.empty?

    @sheet.flag("medium", SECTIONS[4], "#{unverified.size} of #{@linked_total} linked #{'KYC'.pluralize(unverified.size)} not verified yet. Named: #{kyc_names(unverified)}.",
                base + [@sheet.fact("KYCs not verified", unverified.size)], actions: [kyc_action(unverified)].compact, key: "kyc_unverified")
  end

  def onboarding_flags
    pending = @commitments.reject(&:onboarding_completed)
    return if pending.empty?

    @sheet.flag("medium", SECTIONS[4], "Onboarding is not complete for #{pending.size} of #{@commitments.size} #{'folio'.pluralize(@commitments.size)}. Named: #{commitment_names(pending)}.",
                [@sheet.fact("Folios with onboarding incomplete", pending.size), @sheet.fact("Folios of this investor", @commitments.size)],
                actions: [commitment_action(pending)].compact, key: "onboarding_incomplete")
  end

  # ---- Folio currency and balances ------------------------------------------------------------------------------------------------

  # CapitalCommitment amounts are in the fund's currency; a folio in another currency has its own folio_* figures
  def currency_flags
    foreign = @commitments.select { |c| c.folio_currency.present? && c.folio_currency != c.fund.currency }
    return if foreign.empty?

    facts = [@sheet.fact("Folios held in a different currency from their fund", foreign.size)]
    foreign.first(named_limit).each do |c|
      facts << @sheet.fact("#{c.fund.name} (folio #{c.folio_id}): committed in the folio currency", cents(c.folio_committed_amount_cents), unit: "currency", currency: c.folio_currency)
      facts << @sheet.fact("#{c.fund.name} (folio #{c.folio_id}): committed in the fund currency", cents(c.committed_amount_cents), unit: "currency", currency: c.fund.currency)
    end
    @sheet.flag("low", SECTIONS[5], "#{foreign.size} #{'folio'.pluralize(foreign.size)} #{foreign.size == 1 ? 'is' : 'are'} held in a different currency from the fund; " \
                                    "this review quotes the fund's currency and never adds across currencies. Named: #{commitment_names(foreign)}.", facts,
                kind: "info", key: "folio_currency")
  end

  # The folio's stored totals against what its remittances add up to (explain_commitment_balance). Only the largest folios are read,
  # one tool call each.
  def balance_flags
    return unless @tools["explain_commitment_balance"]

    checked = explained_folios
    differing = checked.select do |commitment|
      balance = read("explain_commitment_balance", capital_commitment_id: commitment.id)
      balance.is_a?(Hash) && balance["matches_commitment_record"] == false
    end
    return if differing.empty?

    @sheet.flag("medium", SECTIONS[5], "#{differing.size} of #{checked.size} checked #{'folio'.pluralize(checked.size)} #{differing.size == 1 ? 'has' : 'have'} stored called or collected totals " \
                                       "that differ from what the remittances add up to. Named: #{commitment_names(differing)}.",
                [@sheet.fact("Folios checked against their remittances", checked.size), @sheet.fact("Folios whose stored totals differ from their remittances", differing.size)],
                kind: "data", actions: [commitment_action(differing)].compact, key: "balance_mismatch")
  end
end
