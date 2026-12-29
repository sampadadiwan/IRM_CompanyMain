# frozen_string_literal: true

# "What is on my desk today?": every capital call and distribution that is not finished, what each waits for, for how long, and the money in it
# (list_call_and_distribution_work).
#
# The step a call or distribution is on is the one its journey has stored (WorkflowInstance#current_step_data): the step bar's own answer, read and
# not worked out again. DistributionReview::WorkList says what a distribution still needs. A call without a journey (an import, a dealing date's
# settlement) is listed only while money is owed or waiting to be verified, or it is not approved, and is named by that fact.
class OpenFundWork
  include FundMoneyReading

  KINDS = %w[calls distributions].freeze
  SETTLEMENT_NOTE = "Made by a dealing date, which has its own steps"
  # The steps a call has when no journey tells us which one it is on
  APPROVE = "Approve call"
  COLLECT = "Collect payments"
  VERIFY = "Verify remittances"
  CALL_COLUMNS = %i[id fund_id name due_date approved created_at].freeze
  # [owed, overdue, received and not verified] by call, each a SUM in SQL
  Sums = Struct.new(:owed, :unverified, :owing_count, :unverified_count)

  def initialize(user:, fund_id: nil, kind: nil)
    @user = user
    @fund_id = fund_id
    @kind = kind.presence
  end

  # @return [Array<Hash>, Hash] rows, or { error: }
  def call
    check_funds
    rows = (@kind == "distributions" ? [] : call_rows) + (@kind == "calls" ? [] : distribution_rows)
    # Money overdue first, the longest first; then whatever has the nearest date
    rows = rows.sort_by { |row| [-row[:days_overdue].to_i, row[:date] || Date.new(9999), row[:name].to_s] }
    # The work list reads the newest distributions only: when it stopped there, how many there are in all cannot be said
    @distributions_cut ? CutList.new(rows.first(MAX_ROWS), total_count: nil) : cut(rows)
  rescue Refused => e
    { error: e.message }
  end

  private

  # ---- Calls -------------------------------------------------------------------------------------------------------------------------------

  def call_rows
    open_calls.filter_map do |id, fund_id, name, due_date, approved, created_at|
      sums = sums_by_call.fetch(id, Sums.new(0, 0, 0, 0))
      step, message, since = call_step(id, approved, sums, created_at)
      next unless step

      overdue = approved && due_date && due_date < today && sums.owing_count.positive?
      { kind: "call", name:, fund: funds[fund_id].name, date: due_date, approved:, waiting_for: step, detail: message,
        waiting_since: since&.to_date, days_waiting: since && (today - since.to_date).to_i,
        still_to_collect: (amount_or_nil(sums.owed, fund_id) if approved), overdue: (amount(sums.owed, fund_id) if overdue), days_overdue: ((today - due_date).to_i if overdue),
        investors_owing: sums.owing_count, received_not_verified: amount_or_nil(sums.unverified, fund_id), to_pay_out: nil,
        amount_not_approved: (amount_or_nil(sums.owed, fund_id) unless approved), payments_not_completed: nil,
        note: (SETTLEMENT_NOTE if settlement_call_ids.include?(id)), view_link: "/capital_calls/#{id}" }
    end
  end

  # The calls that may still need something: a journey not finished, not approved, or money owed or not verified
  def open_calls
    calls = visible(::CapitalCall).where(fund_id: funds.keys)
    calls.where(approved: [false, nil]).or(calls.where(id: sums_by_call.keys)).or(calls.where(id: journeys("CapitalCall").keys))
         .unscope(:order).pluck(*CALL_COLUMNS)
  end

  # call id => what is owed and what waits to be verified, one grouped query. Only calls with either
  def sums_by_call
    @sums_by_call ||= begin
      owed = "CASE WHEN (#{::CapitalRemittance::OUTSTANDING_CENTS_SQL}) > #{::CapitalRemittance::LATE_ALLOWANCE_CENTS} THEN (#{::CapitalRemittance::OUTSTANDING_CENTS_SQL}) ELSE 0 END"
      waiting = ::CapitalRemittance::UNVERIFIED_COLLECTED_CENTS_SQL
      sums = visible(::CapitalRemittance).where(fund_id: funds.keys).unscope(:order).group(:capital_call_id).having("SUM(#{owed}) > 0 OR SUM(#{waiting}) > 0")
      sums.pluck(:capital_call_id, Arel.sql("SUM(#{owed})"), Arel.sql("SUM(#{waiting})"), Arel.sql("SUM(CASE WHEN (#{owed}) > 0 THEN 1 ELSE 0 END)"),
                 Arel.sql("SUM(CASE WHEN (#{waiting}) > 0 THEN 1 ELSE 0 END)")).to_h { |id, *rest| [id, Sums.new(rest[0].to_d, rest[1].to_d, rest[2].to_i, rest[3].to_i)] }
    end
  end

  # The step its journey is on; without one, the first of the facts that is not done
  # @return [Array(String, String, Time), nil] step, message, since when
  def call_step(id, approved, sums, created_at)
    journey = journeys("CapitalCall")[id]
    return step_of(journey) if journey
    return [APPROVE, "The call is not approved yet", created_at] unless approved
    return [COLLECT, "#{sums.owing_count} still to pay", nil] if sums.owing_count.positive?

    [VERIFY, "#{sums.unverified_count} received and not verified", nil] if sums.unverified_count.positive? && finished_journeys.exclude?(id)
  end

  # ---- Distributions -----------------------------------------------------------------------------------------------------------------------

  def distribution_rows
    # Its own limit of 50 keeps the newest, which would drop the longest overdue
    list = DistributionReview::WorkList.new(@user, fund_id: @fund_id, limit: MAX_ROWS).call
    found = list[:rows]
    @distributions_cut = list[:limited]
    dates = ::CapitalDistribution.where(id: found.pluck(:id)).unscope(:order).pluck(:id, :fund_id, :distribution_date, :approved, :income_cents, :cost_of_investment_cents).to_h { |id, *rest| [id, rest] }
    found.map do |row|
      fund_id, date, approved, income, face_value = dates.fetch(row[:id])
      step, message, since = step_of(journeys("CapitalDistribution")[row[:id]])
      late = approved && row[:payments_not_completed].positive? && date && date < today
      # Before its payments exist the money is only on the distribution itself
      planned = row[:payments].zero? ? income.to_d + face_value.to_d : 0
      money_out = planned.positive? ? amount(planned, fund_id) : (row[:not_completed_amount] if row[:payments_not_completed].positive?)
      { kind: "distribution", name: row[:distribution], fund: row[:fund], date:, approved:, waiting_for: row[:waiting_for], detail: [step, message].compact.join(": ").presence,
        waiting_since: since&.to_date, days_waiting: since && (today - since.to_date).to_i, still_to_collect: nil, overdue: nil,
        days_overdue: ((today - date).to_i if late), investors_owing: nil, received_not_verified: nil,
        to_pay_out: (money_out if approved), amount_not_approved: (money_out unless approved),
        payments_not_completed: row[:payments_not_completed],
        note: distribution_note(row), view_link: row[:view_link] }
    end
  end

  def distribution_note(row)
    parts = []
    parts << "No payments created yet: the amount is the distribution's own, before any deduction" if row[:payments].zero?
    parts << "#{row[:completed_not_emailed]} paid and not emailed" if row[:completed_not_emailed].positive?
    parts.join(". ").presence
  end

  # ---- Journeys ----------------------------------------------------------------------------------------------------------------------------

  # record id => its journey while it is running
  def journeys(type)
    @journeys ||= {}
    # Only the running ones are loaded: each carries its whole template
    @journeys[type] ||= ::WorkflowInstance.where(id: latest_journeys(type).values.select { |_, status| status == "active" }.map(&:first)).unscope(:order).index_by(&:workflowable_id)
  end

  def finished_journeys = @finished_journeys ||= latest_journeys("CapitalCall").reject { |_, (_, status)| status == "active" }.keys.to_set

  # record id => [journey id, status]: the newest that was not put away, as the record's own page picks it (CallReview::Diagnosis). One query a type
  def latest_journeys(type)
    @latest_journeys ||= {}
    @latest_journeys[type] ||= ::WorkflowInstance.where(workflowable_type: type, workflowable_id: visible(type.constantize).where(fund_id: funds.keys).unscope(:order).select(:id), evaluated: true)
                                                 .where.not(status: :archived).unscope(:order).order(:created_at).pluck(:workflowable_id, :id, :status)
                                                 .to_h { |record_id, id, status| [record_id, [id, status]] }
  end

  def step_of(journey)
    return unless journey

    result = journey.step_result(journey.current_step_position).to_h
    name = result["name"] || journey.current_step_data.to_h.with_indifferent_access[:name]
    # A step not looked at since the record was made has no result yet: it has waited since then
    [name, result["message"], journey.current_step_since || journey.created_at]
  end
end
