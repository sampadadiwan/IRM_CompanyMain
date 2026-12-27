# frozen_string_literal: true

# A new capital call for a percentage of commitment, as the New Capital Call form saves one. The amounts on the card come from the same
# allocation the call itself uses (CapitalCallAllocation), and the call is compared with them once its remittances exist.
# Other bases, call fees and leaving investors out stay on the form.
class JarvisCreateCapitalCall < JarvisAction
  KEY = "create_capital_call"
  LABEL = "Create a capital call"
  ABOUT = "raises a call for a percentage of commitment. It is not approved and nobody is emailed. For an amount, a fee or leaving an investor out, name the New Capital Call form."
  FIELDS = [
    Field.new(name: "fund_id", type: "id", label: "Fund", about: "the fund's id from a lookup", required: true),
    Field.new(name: "percentage", type: "number", label: "Percentage called", about: "percent of commitment, a plain number such as 10", required: true),
    Field.new(name: "due_date", type: "date", label: "Due date", about: "when investors must pay, YYYY-MM-DD. Ask, never assume one", required: true),
    Field.new(name: "call_date", type: "date", label: "Call date", about: "YYYY-MM-DD, only if the user said so. Otherwise it is today"),
    Field.new(name: "name", type: "line", label: "Name", about: "only if the user gave one. Otherwise it is the next number, such as Call 4"),
    Field.new(name: "fund_close", type: "line", label: "Fund close", about: "only to call one close, by its name. Otherwise every close is called"),
    Field.new(name: "notices", type: "list", label: "Email investors a call notice", about: "yes or no. Say no only if the user wants no notices", in: %w[yes no])
  ].freeze
  def self.creates = "CapitalCall"

  def problem
    fund_problem || values_problem || errors_of(call) || amounts_problem
  end

  def preview
    { "icon" => "cash", "tone" => "blue", "title" => "Create #{call.name} on #{fund.name}",
      "desc" => "#{total}: #{percentage}% of commitment from #{count_of(payers.size, 'folio')}, due #{day(call.due_date)}, dated #{day(call.call_date)}.",
      "notes" => notes, "split" => plan.top(50).map { |row| ["#{row.investor_name} (#{row.folio_id})", money(row.final_cents, fund.currency)] },
      "expect" => { "folios" => payers.size, "cents" => plan.called_cents.round.to_s },
      "sources" => sources }
  end

  def apply
    result = CapitalCallCreate.call(capital_call: call)
    raise Failed, "#{result[:errors].presence || call.errors.full_messages.to_sentence}." unless result.success?

    call
  end

  # CapitalCallJob stores the call's totals last, after every remittance
  def waiting_for(record, shown = {})
    return if record.allocation_summary.present?

    "The amounts of #{record.capital_remittances.count} of #{shown.dig('expect', 'folios')} folios are worked out."
  end

  # E2, D4 — what was really called, against the card
  def difference(record, shown = {})
    expected = shown["expect"].to_h
    folios, cents = record.capital_remittances.pick(Arel.sql("COUNT(*)"), Arel.sql("COALESCE(SUM(call_amount_cents), 0)"))
    # Each folio's amount is rounded to a cent
    return if folios == expected["folios"].to_i && (cents.to_d - expected["cents"].to_d).abs <= folios

    "#{record.name} is for #{money(cents, record.fund.currency)} from #{count_of(folios, 'folio')}, not #{money(expected['cents'], record.fund.currency)} from #{expected['folios']}."
  end

  # E1 — who pays what, and the name it was given
  def figures = { "name" => call.name, "rows" => payers.map { |row| "#{row.commitment_id}:#{row.final_cents.round}" }.sort }

  # The same request twice is a mishearing
  def subject = "Fund:#{inputs['fund_id']}"

  def draft_record = call

  private

  def fund = defined?(@fund) ? @fund : (@fund = find_record("fund_id", Fund))

  def percentage = inputs["percentage"]

  def total = money(plan.called_cents, fund.currency)

  def fund_problem
    return "That fund was not found, or you can't open it." unless fund
    return "#{fund} is a snapshot. Calls are raised on the live fund." if fund.snapshot
    return "#{fund.name} is open-ended: money comes in through its dealing dates, not capital calls." if fund.evergreen?

    "You can't create capital calls in #{fund.name}." unless policy_allows?(CapitalCall.new(fund:, entity_id: fund.entity_id), :create?)
  end

  def values_problem
    if (step = commitment_step)
      return "Its amounts depend on the commitment step #{step} makes. Raise the call in a second plan, once that commitment is saved."
    end
    return "The percentage must be more than 0 and at most 100." unless percentage.to_d.positive? && percentage.to_d <= 100
    return "The due date is before the call date." if call.due_date < call.call_date

    "#{fund.name} has no close called #{inputs['fund_close']}. It has: #{closes.to_sentence}." if inputs["fund_close"] && close.nil?
  end

  def amounts_problem
    return plan if plan.is_a?(String)

    "Nobody in #{fund.name} would be called for anything: it has no commitments left to call." if payers.empty? || !plan.called_cents.positive?
  end

  # Shares worked out before a commitment of the same plan exists would be wrong
  def commitment_step = earlier_change("create_commitment") { |action| action.inputs["fund_id"] == inputs["fund_id"] }

  def closes = @closes ||= fund.capital_commitments.unscope(:order).where.not(fund_close: [nil, ""]).distinct.pluck(:fund_close)

  def close = closes.find { |known| known.casecmp?(inputs["fund_close"].to_s) }

  # The attributes the form sends, every close ticked as it ticks them
  def call
    @call ||= begin
      called = inputs["fund_close"] ? [close].compact : closes.presence || ["All"]
      CapitalCall.new(fund:, entity_id: fund.entity_id, name: inputs["name"] || next_name, call_basis: "Percentage of Commitment",
                      percentage_called: percentage, close_percentages: called.index_with(percentage), fund_closes: called,
                      call_date: inputs["call_date"] || Time.zone.today, due_date: inputs["due_date"], send_call_notice_flag: notices?,
                      # So the firm's required custom fields are checked
                      form_type: FormType.where(entity_id: fund.entity_id, name: "CapitalCall").last)
    end
  end

  # One after the highest numbered call: "Call 3" gives "Call 4"
  def next_name
    last = CapitalCall.where(fund_id: fund.id).pluck(:name).filter_map { |name| name[/\ACall (\d+)\z/i, 1]&.to_i }.max
    "Call #{last.to_i + 1}"
  end

  def notices? = inputs["notices"] != "no"

  # @return [CapitalCallAllocationPlan, String] or why the amounts can't be worked out
  def plan
    # Reading an exchange rate can store a derived one: nothing is kept (as CallReview::Preview)
    @plan ||= trial { CapitalCallAllocation.call(call) }
  rescue FxRateResolver::MissingRate => e
    @plan = e.message
  end

  # The folios that get a remittance: the same rule as CapitalCall#participating_commitments
  def payers = plan.participants

  def notes
    capped = plan.rows.select(&:capped?).map(&:investor_name).uniq
    # H11 — what would quietly leave an investor out later, in the call review's own words
    later = notices? ? Array(CallReview::Preview.new(user, fund, percentage:, fund_closes: call.fund_closes, call_date: call.call_date.iso8601).call[:warnings]).pluck(:message).map { |text| "#{text}." } : []
    ["It is not approved, and nobody is emailed. Investors who can see the fund see their draft amount, as for any new call.",
     ("#{names(capped)} can pay less than #{percentage}%: that is all they have left to call." if capped.any?),
     ("Investors will not be emailed a notice for this call." unless notices?),
     ("Unit prices are not set. Add them on the call's page before units are allotted." if fund.capital_commitments.where.not(unit_type: [nil, ""]).exists?),
     "Once it is approved, investors are emailed when their payment is recorded.", *later].compact
  end

  def sources
    [source("#{percentage}%", HEARD), source("due #{day(call.due_date)}", HEARD), source(fund.name, LOOKED_UP),
     source("name #{call.name}", inputs["name"] ? HEARD : "the next number"),
     source("call date", inputs["call_date"] ? HEARD : "today"), source("closes", inputs["fund_close"] ? HEARD : "all of them")]
  end
end
