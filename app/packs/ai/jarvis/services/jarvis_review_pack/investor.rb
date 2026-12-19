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
  SECTIONS = ["Commitments", "Late payments", "Notices", "Distributions", "KYC and onboarding", "Folio currency and balances"].freeze
  # Same as CapitalRemittance#set_status: a balance within 10 of zero is settled
  TOLERANCE = 10
  NAMED = 6
  LIST_LIMIT = 500
  COMMITMENT_LIMIT = 200
  # How many folios get their own explain_commitment_balance read (one tool call each)
  EXPLAINED = 5
  KYC_WARNING_DAYS = 60
  KYC_LIMIT = 50
  READ_ERROR = "The investor's remittances could not be read, so nothing about late payments or notices was checked."

  Row = Struct.new(:id, :call_id, :call, :fund, :currency, :due_date, :approved, :call_amount, :collected, :due, :status, :verified, :notified,
                   :payment_date, keyword_init: true)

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
      @sheet.flag("medium", SECTIONS[0], "#{@investor.investor_name} has no commitments in any fund you can see.", [@sheet.fact("Commitments of this investor", 0)])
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
    JarvisReviewPack::Pack.new(kind: "investor", id: @investor.id, subject: "investor #{@investor.investor_name}", as_of: @today,
                               sections: SECTIONS, facts: @sheet.facts, flags: @sheet.ordered_flags)
  end

  private

  def step(label) = @on_step&.call(label)

  # ---- Reading --------------------------------------------------------------------------------------------------------------------

  # @return [Hash, Array, nil] the tool's JSON; nil when it refused or failed
  def read(name, **args)
    parsed = JSON.parse(@tools.fetch(name).execute(**args).to_s)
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
    @commitments = scope.includes(:fund).order(committed_amount_cents: :desc).limit(COMMITMENT_LIMIT).to_a
    @by_id = @commitments.index_by(&:id)
    @by_fund_folio = @commitments.index_by { |c| [c.fund.name, c.folio_id] }
  end

  def commitment_names(list) = list.first(NAMED).map { |c| "#{c.fund.name} (folio #{c.folio_id})" }.join(", ")

  def fact_value(id) = @sheet.facts.find { |fact| fact[:id] == id }[:value]

  # ---- Commitments ----------------------------------------------------------------------------------------------------------------

  # Totals per fund currency, never across: one set of facts for each currency the investor holds
  def position_flags
    fund_count = @commitments.map(&:fund_id).uniq.size
    ids = [@sheet.fact("Commitments of this investor", @commitments.size), @sheet.fact("Funds the investor is committed to", fund_count)]
    if @commitments.size < @commitment_total
      @sheet.flag("low", SECTIONS[0], "Only #{@commitments.size} of #{@commitment_total} commitments were read; every figure covers those #{@commitments.size}.",
                  [@sheet.fact("Commitments read for this review", @commitments.size), @sheet.fact("Commitments of this investor in all", @commitment_total)])
    end
    @commitments.group_by { |c| c.fund.currency }.each { |currency, list| ids += position_facts(currency, list) }
    currencies = @commitments.map { |c| c.fund.currency }.uniq
    text = "#{@commitments.size} #{'commitment'.pluralize(@commitments.size)} in #{fund_count} #{'fund'.pluralize(fund_count)}. " \
           "Committed, called, collected (verified payments only), uncalled and distributed amounts are given for each fund currency separately"
    text << (currencies.size > 1 ? ": #{currencies.join(', ')}. They are never added across currencies." : ".")
    @sheet.flag("low", SECTIONS[0], text, ids)
    overcalled_flag
  end

  def position_facts(currency, list)
    sum = ->(field) { cents(list.sum { |c| c.public_send(field).to_d }) }
    committed = sum.call(:committed_amount_cents)
    called = sum.call(:call_amount_cents)
    [@sheet.fact("Committed (#{currency})", committed, unit: "currency", currency: currency),
     @sheet.fact("Called (#{currency})", called, unit: "currency", currency: currency),
     @sheet.fact("Collected, verified payments only (#{currency})", sum.call(:collected_amount_cents), unit: "currency", currency: currency),
     @sheet.fact("Uncalled (#{currency})", [committed - called, 0].max.round(2), unit: "currency", currency: currency),
     @sheet.fact("Distributed (#{currency})", sum.call(:distribution_amount_cents), unit: "currency", currency: currency)]
  end

  # Called beyond the commitment: the record disagrees with itself
  def overcalled_flag
    over = @commitments.select { |c| c.call_amount_cents > c.committed_amount_cents }
    return if over.empty?

    @sheet.flag("medium", SECTIONS[0], "#{over.size} #{'folio'.pluralize(over.size)} #{over.size == 1 ? 'has' : 'have'} been called for more than the commitment. Named: #{commitment_names(over)}.",
                [@sheet.fact("Folios called for more than committed", over.size)])
  end

  # ---- Late payments and notices --------------------------------------------------------------------------------------------------

  def payment_flags
    rows, total = read_rows
    unless rows
      @sheet.flag("high", SECTIONS[1], READ_ERROR, [@sheet.fact("Remittances read", 0)])
      return
    end
    count = @sheet.fact("Remittances of this investor", total)
    if rows.size < total
      @sheet.flag("low", SECTIONS[1], "Only #{rows.size} of #{total} remittances were read; every figure below covers those #{rows.size}.",
                  [@sheet.fact("Remittances read for this review", rows.size), count])
    end
    late = rows.select { |r| late?(r) }
    late_flags(late, count)
    repeated_flag(late, rows)
    unverified_flag(rows)
    notice_flags(rows, count)
  end

  def read_rows
    ids = @commitments.map(&:id)
    counted = read("list_capital_remittances", query: { capital_commitment_id_in: ids }, aggregate: "count")
    listed = read("list_capital_remittances", query: { capital_commitment_id_in: ids }, sort: "remittance_date asc", limit: LIST_LIMIT)
    return nil unless listed.is_a?(Array) && counted.is_a?(Hash)

    calls = Pundit.policy_scope(@user, ::CapitalCall).where(id: listed.pluck("capital_call_id").compact.uniq).select(:id, :due_date, :approved).index_by(&:id)
    [listed.filter_map { |row| row_from(row, calls) }, counted["count"].to_i]
  end

  def row_from(row, calls)
    commitment = @by_id[row["capital_commitment_id"]]
    return nil unless commitment

    call = calls[row["capital_call_id"]]
    Row.new(id: row["id"], call_id: row["capital_call_id"], call: row["capital_call"].to_s, fund: commitment.fund.name, currency: commitment.fund.currency,
            due_date: call&.due_date, approved: call&.approved == true, call_amount: amount(row["call_amount"]), collected: amount(row["collected_amount"]),
            due: amount(row["due_amount"]), status: row["status"].to_s, verified: row["verified"] == true, notified: row["notification_sent"] == true,
            payment_date: row["payment_date"])
  end

  # A balance still owed on a call whose due date has passed
  def late?(row) = row.due_date && row.due_date < @today && row.due > TOLERANCE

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
    shown = late.sort_by { |r| -days_late(r) }.first(NAMED)
    shown.each do |r|
      facts << @sheet.fact("#{label(r)}: days late", days_late(r), unit: "days")
      facts << @sheet.fact("#{label(r)}: still owed", r.due.to_f, unit: "currency", currency: r.currency)
    end
    text << " Named: #{shown.map { |r| label(r) }.join(', ')}"
    text << " and #{late.size - shown.size} others" if late.size > shown.size
    text << "."
    @sheet.flag("high", SECTIONS[1], text, facts)
  end

  # Late again and again: calls still owed past due plus settled calls paid after their due date
  def repeated_flag(late, rows)
    paid_late = rows.select { |r| !late?(r) && r.due_date && r.due <= TOLERANCE && r.payment_date.present? && Date.parse(r.payment_date.to_s) > r.due_date }
    owed_calls = late.map(&:call_id).uniq.size
    paid_calls = paid_late.map(&:call_id).uniq.size
    return if owed_calls + paid_calls < 2

    facts = [@sheet.fact("Calls this investor is late on", owed_calls + paid_calls), @sheet.fact("Calls still owed past the due date", owed_calls),
             @sheet.fact("Calls paid after the due date", paid_calls)]
    named = (late + paid_late).first(NAMED)
    # Each named call is a fact, so the digits in its name ("Call 5") are backed by a fact the finding cites
    named.each do |r|
      facts << if late.include?(r)
                 @sheet.fact("#{label(r)}: days still owed past the due date", days_late(r), unit: "days")
               else
                 @sheet.fact("#{label(r)}: days paid after the due date", (Date.parse(r.payment_date.to_s) - r.due_date).to_i, unit: "days")
               end
    end
    @sheet.flag("high", SECTIONS[1], "This investor is late on #{owed_calls + paid_calls} calls: #{owed_calls} still owed past the due date and #{paid_calls} paid after the due date. " \
                                     "Named: #{named.map { |r| label(r) }.join(', ')}.", facts)
  end

  # Money recorded but the fund team has not verified it: status stays Pending and the collected total leaves it out
  def unverified_flag(rows)
    recorded = rows.select { |r| r.collected.positive? && !r.verified }
    return if recorded.empty?

    facts = [@sheet.fact("Remittances with payments recorded but not verified", recorded.size)]
    recorded.group_by(&:currency).each do |currency, list|
      facts << @sheet.fact("Recorded but not verified (#{currency})", list.sum(&:collected).to_f, unit: "currency", currency: currency)
    end
    shown = recorded.first(NAMED)
    shown.each { |r| facts << call_fact(r) }
    @sheet.flag("medium", SECTIONS[1], "Payments are recorded but not verified on #{recorded.size} #{'remittance'.pluralize(recorded.size)}; they stay Pending and are left out of " \
                                       "collected until verified. Named: #{shown.map { |r| label(r) }.join(', ')}#{" and #{recorded.size - shown.size} others" if recorded.size > shown.size}.", facts)
  end

  # Call notices that never went out on approved calls; sharper when the call is past due and the investor still owes
  def notice_flags(rows, count)
    unsent = rows.select { |r| r.approved && !r.notified }
    return if unsent.empty?

    owing = unsent.count { |r| late?(r) }
    facts = [@sheet.fact("Remittances whose call notice has not been sent (approved calls)", unsent.size), count]
    facts << @sheet.fact("Of those, past the due date with a balance owed", owing) if owing.positive?
    shown = unsent.first(NAMED)
    shown.each { |r| facts << call_fact(r) }
    text = "The call notice has not been sent on #{unsent.size} of #{fact_value(count)} remittances although the call is approved. Named: #{shown.map { |r| label(r) }.join(', ')}"
    text << " and #{unsent.size - shown.size} others" if unsent.size > shown.size
    text << "."
    @sheet.flag(owing.positive? ? "high" : "medium", SECTIONS[2], text, facts)
  end

  # ---- Distributions --------------------------------------------------------------------------------------------------------------

  def distribution_flags
    ids = @commitments.map(&:id)
    counted = read("list_capital_distribution_payments", fund_ids: @commitments.map(&:fund_id).uniq, query: { capital_commitment_id_in: ids }, aggregate: "count")
    listed = read("list_capital_distribution_payments", fund_ids: @commitments.map(&:fund_id).uniq, query: { capital_commitment_id_in: ids }, sort: "created_at asc", limit: LIST_LIMIT)
    unless listed.is_a?(Array) && counted.is_a?(Hash)
      @sheet.flag("medium", SECTIONS[3], "The investor's distribution payments could not be read, so nothing about distributions was checked.", [@sheet.fact("Distribution payments read", 0)])
      return
    end
    total = counted["count"].to_i
    count = @sheet.fact("Distribution payments to this investor", total)
    if listed.size < total
      @sheet.flag("low", SECTIONS[3], "Only #{listed.size} of #{total} distribution payments were read; every figure below covers those #{listed.size}.",
                  [@sheet.fact("Distribution payments read for this review", listed.size), count])
    end
    return if listed.empty?

    pending, paid = listed.partition { |p| p["completed"] != true }
    paid_flag(paid, count)
    pending_flag(pending, count)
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
    @sheet.flag("low", SECTIONS[3], "#{paid.size} #{'distribution payment'.pluralize(paid.size)} to this investor #{paid.size == 1 ? 'is' : 'are'} completed; the net amounts are given per currency.", facts)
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
    @sheet.flag(past.any? ? "high" : "medium", SECTIONS[3], text, facts)
  end

  # ---- KYC and onboarding ---------------------------------------------------------------------------------------------------------

  # Status and dates only: PAN, bank and address columns are never selected
  def kyc_flags
    kycs = Pundit.policy_scope(@user, ::InvestorKyc).where(investor_id: @investor.id)
                 .select(:id, :full_name, :kyc_type, :verified, :expiry_date, :docs_completed, :submission_status).order(:id).limit(KYC_LIMIT).to_a
    missing = @commitments.select { |c| c.investor_kyc_id.nil? }
    if missing.any?
      @sheet.flag("medium", SECTIONS[4], "#{missing.size} of #{@commitments.size} #{'folio'.pluralize(@commitments.size)} #{missing.size == 1 ? 'has' : 'have'} no KYC linked. Named: #{commitment_names(missing)}.",
                  [@sheet.fact("Folios with no KYC linked", missing.size), @sheet.fact("Folios of this investor", @commitments.size)])
    end
    return if kycs.empty?

    base = [@sheet.fact("KYCs of this investor", kycs.size)]
    expired_flag(kycs.select { |k| k.expiry_date && k.expiry_date < @today }, base)
    expiring_flag(kycs.select { |k| k.expiry_date && k.expiry_date >= @today && k.expiry_date <= @today + KYC_WARNING_DAYS }, base)
    unverified_kyc_flag(kycs.reject(&:verified), base)
  end

  def kyc_name(kyc) = kyc.full_name.presence || "KYC #{kyc.id}"

  def kyc_names(list) = list.first(NAMED).map { |k| kyc_name(k) }.join(", ")

  def expired_flag(expired, base)
    return if expired.empty?

    oldest = expired.min_by(&:expiry_date)
    days = (@today - oldest.expiry_date).to_i
    facts = base + [@sheet.fact("KYCs expired", expired.size), @sheet.fact("Oldest KYC expiry date", oldest.expiry_date.iso8601, unit: "date"),
                    @sheet.fact("Days since the oldest KYC expiry", days, unit: "days")]
    @sheet.flag("high", SECTIONS[4], "#{expired.size} #{'KYC'.pluralize(expired.size)} #{expired.size == 1 ? 'has' : 'have'} expired; the oldest expired #{days} days ago. Named: #{kyc_names(expired)}.", facts)
  end

  def expiring_flag(soon, base)
    return if soon.empty?

    next_up = soon.min_by(&:expiry_date)
    days = (next_up.expiry_date - @today).to_i
    facts = base + [@sheet.fact("KYC expiry warning window", KYC_WARNING_DAYS, unit: "days"), @sheet.fact("KYCs expiring within the warning window", soon.size), @sheet.fact("Next KYC expiry date", next_up.expiry_date.iso8601, unit: "date"),
                    @sheet.fact("Days until the next KYC expiry", days, unit: "days")]
    @sheet.flag("medium", SECTIONS[4], "#{soon.size} #{'KYC'.pluralize(soon.size)} #{soon.size == 1 ? 'expires' : 'expire'} within #{KYC_WARNING_DAYS} days; the next in #{days} days. Named: #{kyc_names(soon)}.", facts)
  end

  def unverified_kyc_flag(unverified, base)
    return if unverified.empty?

    @sheet.flag("medium", SECTIONS[4], "#{unverified.size} #{'KYC'.pluralize(unverified.size)} not verified yet. Named: #{kyc_names(unverified)}.",
                base + [@sheet.fact("KYCs not verified", unverified.size)])
  end

  def onboarding_flags
    pending = @commitments.reject(&:onboarding_completed)
    return if pending.empty?

    @sheet.flag("medium", SECTIONS[4], "Onboarding is not complete for #{pending.size} of #{@commitments.size} #{'folio'.pluralize(@commitments.size)}. Named: #{commitment_names(pending)}.",
                [@sheet.fact("Folios with onboarding incomplete", pending.size), @sheet.fact("Folios of this investor", @commitments.size)])
  end

  # ---- Folio currency and balances ------------------------------------------------------------------------------------------------

  # CapitalCommitment amounts are in the fund's currency; a folio in another currency has its own folio_* figures
  def currency_flags
    foreign = @commitments.select { |c| c.folio_currency.present? && c.folio_currency != c.fund.currency }
    return if foreign.empty?

    facts = [@sheet.fact("Folios held in a different currency from their fund", foreign.size)]
    foreign.first(NAMED).each do |c|
      facts << @sheet.fact("#{c.fund.name} (folio #{c.folio_id}): committed in the folio currency", cents(c.folio_committed_amount_cents), unit: "currency", currency: c.folio_currency)
      facts << @sheet.fact("#{c.fund.name} (folio #{c.folio_id}): committed in the fund currency", cents(c.committed_amount_cents), unit: "currency", currency: c.fund.currency)
    end
    @sheet.flag("low", SECTIONS[5], "#{foreign.size} #{'folio'.pluralize(foreign.size)} #{foreign.size == 1 ? 'is' : 'are'} held in a different currency from the fund; " \
                                    "this review quotes the fund's currency and never adds across currencies. Named: #{commitment_names(foreign)}.", facts)
  end

  # The folio's stored totals against what its remittances add up to (explain_commitment_balance). Only the largest folios are read,
  # one tool call each.
  def balance_flags
    return unless @tools["explain_commitment_balance"]

    checked = @commitments.first(EXPLAINED)
    differing = checked.select do |commitment|
      balance = read("explain_commitment_balance", capital_commitment_id: commitment.id)
      balance.is_a?(Hash) && balance["matches_commitment_record"] == false
    end
    return if differing.empty?

    @sheet.flag("medium", SECTIONS[5], "#{differing.size} of #{checked.size} checked #{'folio'.pluralize(checked.size)} #{differing.size == 1 ? 'has' : 'have'} stored called or collected totals " \
                                       "that differ from what the remittances add up to. Named: #{commitment_names(differing)}.",
                [@sheet.fact("Folios checked against their remittances", checked.size), @sheet.fact("Folios whose stored totals differ from their remittances", differing.size)])
  end
end
