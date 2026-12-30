# ④ Works out what a US SPV owes and by when, from the first sale date, the sales by state and the state rules. Safe to
# repeat: rows are matched on (kind, state, sequence), and a row with proof is never touched.
# Worked examples H1, H3, H4, H7, H8, E4–E6, E9–E11, E14–E16, E27, E29 — openspec/changes/us-spv-filings/business-rules.md
class SpvFilingSync
  # One row as it should be
  Wanted = Struct.new(:triggered_on, :due_on, :rule_id, :due_assumed, :status, :reason, keyword_init: true)

  # @return [Array<Integer>] ids of the rows created
  def self.call(fund)
    # Only a US SPV of a firm with the feature on (E12)
    return [] unless SpvFilingAccess.active_us_spvs(fund.entity_id).exists?(id: fund.id)

    new(fund).call
  end

  def initialize(fund)
    @fund = fund
    @today = Time.zone.today
    @created = []
  end

  def call
    # The button and the nightly run may overlap
    @fund.with_lock do
      @offering = SpvFirstSale.propose(@fund)
      @proposal_moved = @offering.saved_change_to_proposed_document_id?
      @rows = SpvFiling.where(fund_id: @fund.id).index_by { |row| [row.kind, row.state, row.sequence] }
      @offering.clock_date ? generate : remove_provisional
    end
    # Emails only once everything is saved
    notify
    @created.map(&:id)
  end

  private

  def generate
    @rules = UsStateFilingRule.usable_by(@fund.entity_id).to_a
    @first_in_state = first_sale_by_state
    @wanted = {}
    want_form_d
    want_state_notices
    want_follow_ups unless @offering.closed_on

    @wanted.each { |key, wanted| apply(key, wanted) }
    retire
  end

  # E27, and a proposal whose investor was removed: no date, so nothing is owed yet. Really deleted, as the unique key
  # would otherwise block the row when a date returns
  def remove_provisional
    @rows.each_value { |row| row.really_destroy! if row.open? && row.provisional }
  end

  # { "CA" => day of the first sale there }. Only US sales with a known state; the others are shown as a warning (E7, E8)
  def first_sale_by_state
    SpvSales.call(@fund, @offering.clock_date).select { |sale| sale.country_code == "US" && sale.us_state_code }
            .group_by(&:us_state_code).transform_values { |sales| sales.map(&:sold_on).min }
  end

  def want_form_d
    sold_on = @offering.clock_date
    # H3 — 15 days, moved off weekends and holidays (E5, E6)
    @wanted[["form_d", "", 1]] = Wanted.new(triggered_on: sold_on, due_on: UsBusinessDay.roll(sold_on + 15), status: "open")
  end

  def want_state_notices
    @first_in_state.each do |state, sold_on|
      rule = rule_for(state)
      # E14 — kept as a row, so the reader sees the state was looked at
      @wanted[["state_notice", state, 1]] =
        if rule&.required == false
          Wanted.new(triggered_on: sold_on, rule_id: rule.id, status: "not_required",
                     reason: "#{UsStateFilingRule.state_name(state)} asks for no notice")
        else
          # E15, E29 — no rule, or one that doesn't say whether a notice is needed: filed for, and labelled as assumed
          Wanted.new(triggered_on: sold_on, due_on: UsBusinessDay.roll(sold_on + (rule&.days_after_sale || UsStateFilingRule::DEFAULT_DAYS)),
                     rule_id: rule&.id, due_assumed: rule.nil? || rule.required.nil?, status: "open")
        end
    end
  end

  # What a filing leads to while the offering is open: a yearly amendment (H7), or a state's renewal (H8)
  def want_follow_ups
    want_next("form_d", "form_d_amendment", "", 12)
    @rows.keys.select { |kind, _, _| kind == "state_notice" }.each do |_, state, _|
      rule = rule_for(state)
      want_next("state_notice", "state_renewal", state, rule.renewal_months, rule.id) if rule&.renewal_months
    end
  end

  # The row that follows the last filed one, dated from that filing. Not moved off a weekend: later would be a risk (D5)
  def want_next(first_kind, next_kind, state, months, rule_id = nil)
    last_filed = @rows[[first_kind, state, 1]]
    return unless last_filed&.proven?

    sequence = 1
    while (row = @rows[[next_kind, state, sequence]])&.proven?
      last_filed = row
      sequence += 1
    end
    @wanted[[next_kind, state, sequence]] =
      Wanted.new(triggered_on: last_filed.filed_on, due_on: last_filed.filed_on.advance(months:), rule_id:, status: "open")
  end

  def apply(key, wanted)
    kind, state, sequence = key
    row = @rows[key] || SpvFiling.new(entity_id: @fund.entity_id, fund: @fund, kind:, state:, sequence:)
    # E10, E16 — filed rows keep their dates and proof; a person's "not required" is never reopened
    return if row.proven? || row.not_required_manual

    row.assign_attributes(triggered_on: wanted.triggered_on, due_on: wanted.due_on, rule_id: wanted.rule_id,
                          due_assumed: wanted.due_assumed || false, provisional: @fund.first_sale_date.nil?,
                          status: wanted.status, not_required_reason: wanted.reason)
    # A new date is reminded about again
    row.assign_attributes(reminded_on: nil, overdue_notified_on: nil) if row.due_on_changed?
    @created << row if row.new_record?
    row.save! if row.changed?
  end

  # Open rows nothing asks for any more
  def retire
    @rows.each do |key, row|
      next if @wanted.key?(key) || !row.open?

      row.update!(status: "not_required", not_required_reason: retire_reason(row))
    end
  end

  def retire_reason(row)
    # E9
    return "No sales in this state any more" if row.kind == "state_notice"

    # E11
    @offering.closed_on ? "The offering is closed" : "No longer needed"
  end

  def rule_for(state)
    UsStateFilingRule.pick(@rules, @fund.entity_id, state, @today)
  end

  def notify
    if @proposal_moved && @offering.proposed_document_id
      # H1 or E2
      @fund.first_sale_date ? SpvFilingNotices.earlier_signature(@offering) : SpvFilingNotices.confirm_first_sale(@offering)
    end
    news = @created.select { |row| row.open? && !row.provisional }
    SpvFilingNotices.new_filings(@fund, news) if news.any?
  end
end
