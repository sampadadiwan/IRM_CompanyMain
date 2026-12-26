# ⑤ Adds a covenant, changes one, and stops testing it. Once a result exists, what it was tested against can't change:
# a new limit is added with the date it starts, so old results keep the limit they were judged by (S7).
# Worked examples H47–H53, E43 — openspec/changes/debt-fund-management/business-rules.md#5-credit-covenants-and-ratios--phase-4
class LoanCovenantEditor
  KINDS = { "figure" => "A figure to stay within", "document" => "A document to send by a date", "confirmation" => "A promise to confirm" }.freeze
  FREQUENCIES = { "monthly" => "Every month", "quarterly" => "Every 3 months", "half_yearly" => "Every 6 months", "yearly" => "Every year", "once" => "Once" }.freeze
  FIELDS = %i[name plain_words kind compare unit limit_value warning_value frequency next_test_on cure_days kpi_name kpi_period].freeze
  # What a recorded result was judged by
  LOCKED = %i[kind compare unit limit_value warning_value frequency next_test_on].freeze
  LOCKED_MESSAGE = "Results are already recorded, so the first limit, the unit and the dates can't change. Add a new limit with the date it starts".freeze
  FIGURE_ONLY = %i[compare unit limit_value warning_value kpi_name kpi_period].freeze
  KPI_FIELDS = %i[kpi_name kpi_period].freeze

  Result = Struct.new(:covenant, :errors, keyword_init: true) do
    def ok? = errors.empty?
    def error = errors.to_sentence
  end

  # sent: the form's text, with limit_steps as rows of { from, limit, warning }
  def self.save(covenant, sent, user:) = new(covenant, user).save(sent.to_h.symbolize_keys)

  def self.finish(covenant, user:, reason:) = new(covenant, user).finish(reason.to_s.strip)

  # A saved covenant as the text its form shows
  def self.form_values(covenant)
    values = FIELDS.index_with { |field| form_text(covenant.public_send(field)) }
    values.merge(limit_steps: LoanCovenantLimit.steps(covenant).map { |s| s.transform_values { |v| form_text(v) } })
  end

  def self.form_text(value)
    case value
    when BigDecimal then value.to_s("F").delete_suffix(".0")
    when Date then value.iso8601
    else value&.to_s
    end
  end

  # The last date with any result, or nil
  def self.tested_to(covenant) = covenant.persisted? ? covenant.loan_covenant_tests.maximum(:test_on) : nil

  def initialize(covenant, user)
    @covenant = covenant
    @loan = covenant.loan
    @user = user
    @errors = []
  end

  def save(sent)
    @loan.with_lock do
      # Read again under the lock: a result may have been recorded since the form was opened
      @covenant.reload if @covenant.persisted?
      @tested_to = self.class.tested_to(@covenant)
      before = @covenant.persisted? ? describe : nil
      check_open
      assign(sent) if @errors.empty?
      check if @errors.empty?
      raise ActiveRecord::Rollback if @errors.any?

      @covenant.user ||= @user
      @covenant.save!
      log(before ? "Covenant changed" : "Covenant added", before, describe)
    end
    Result.new(covenant: @covenant, errors: @errors)
  rescue ActiveRecord::RecordInvalid => e
    Result.new(covenant: @covenant, errors: e.record.errors.full_messages)
  end

  # No more tests; the results stay
  def finish(reason)
    @loan.with_lock do
      @covenant.reload
      @errors << "Testing of this covenant has already stopped" if @covenant.ended_on
      @errors << "Say why it is no longer tested" if reason.empty?
      @errors << "Keep the reason under 500 characters" if reason.length > 500
      raise ActiveRecord::Rollback if @errors.any?

      @covenant.update!(ended_on: Time.zone.today)
      log("Covenant stopped", describe, reason)
    end
    # A suggestion this covenant caused may have nothing left to stand on
    LoanCovenantRecorder.suggest(@loan) if @errors.empty?
    Result.new(covenant: @covenant, errors: @errors)
  rescue ActiveRecord::RecordInvalid => e
    Result.new(covenant: @covenant, errors: e.record.errors.full_messages)
  end

  private

  def check_open
    @errors << "This loan is closed" if @loan.status == "closed"
    @errors << "Testing of this covenant stopped on #{I18n.l(@covenant.ended_on)}" if @covenant.ended_on
  end

  # Only what the form sent changes. The KPI fields aren't offered to people who can't see KPIs
  def assign(sent)
    fields = sent.slice(*FIELDS)
    fields = fields.except(*KPI_FIELDS) unless @user.enable_kpis
    values = fields.to_h { |field, text| [field, convert(field, text)] }
    return if @errors.any?

    # Refused, not ignored: whoever sent it expects it to have changed
    return @errors << LOCKED_MESSAGE if @tested_to && LOCKED.any? { |field| values.key?(field) && values[field] != @covenant.public_send(field) }

    @covenant.assign_attributes(values)
    return @covenant.assign_attributes(FIGURE_ONLY.index_with(nil).merge(limit_steps: nil)) unless figure?

    assign_steps(sent[:limit_steps])
  end

  def convert(field, text)
    text = text.to_s.strip.presence
    case field
    when :limit_value then number(text, "The limit")
    when :warning_value then number(text, "The warning level")
    when :next_test_on then LoanTerms.date(text)
    when :cure_days then days(text)
    else text
    end
  end

  def number(text, label)
    return if text.nil?

    value = LoanTerms.number(text)
    if value.nil? then @errors << "#{label} isn't a number: #{text.truncate(20)}"
    elsif value != value.round(LoanCovenantLimit::DECIMALS) then @errors << "#{label} can have #{LoanCovenantLimit::DECIMALS} decimals at most"
    end
    value
  end

  def days(text)
    return if text.nil?
    return text.to_i if text.match?(/\A\d{1,3}\z/) && text.to_i <= 365

    @errors << "Days to fix a breach must be a whole number up to 365"
    nil
  end

  # Rows arrive as { "0" => { from, limit, warning } }; an empty row is one the user didn't need
  def assign_steps(rows)
    rows = rows.respond_to?(:values) ? rows.values : Array(rows)
    steps = rows.map { |row| row.to_h.symbolize_keys }.reject { |row| row.values_at(:from, :limit, :warning).all?(&:blank?) }.map do |row|
      { from: LoanTerms.date(row[:from]), limit: number(row[:limit].to_s.strip.presence, "A new limit"), warning: number(row[:warning].to_s.strip.presence, "A new warning level") }
    end
    return if @errors.any?
    return @errors << "Enter the date and the limit of each change" if steps.any? { |s| s[:from].nil? || s[:limit].nil? }
    return @errors << "Two changes of the limit start on the same date" if steps.pluck(:from).uniq.size < steps.size

    steps = steps.sort_by { |s| s[:from] }
    check_past_steps(steps)
    @covenant.limit_steps = steps.map { |s| { "from" => s[:from].iso8601, "limit" => s[:limit].to_s("F"), "warning" => s[:warning]&.to_s("F") } }.presence
  end

  # S7: the limits recorded results were judged by stay as they were
  def check_past_steps(steps)
    return if @tested_to.nil?

    past = ->(list) { list.select { |s| s[:from] <= @tested_to } }
    @errors << "Results up to #{I18n.l(@tested_to)} are recorded, so a new limit must start after that" if past.call(steps) != past.call(LoanCovenantLimit.steps(@covenant))
  end

  def check
    @errors << "Give the covenant a name" if @covenant.name.blank?
    @errors << "Keep the name under 100 characters" if @covenant.name.to_s.length > 100
    @errors << "Keep the explanation under 250 characters" if @covenant.plain_words.to_s.length > 250
    @errors << "Choose what kind of promise it is" unless KINDS.key?(@covenant.kind)
    @errors << "Choose how often it is tested" unless FREQUENCIES.key?(@covenant.frequency)
    check_first_test unless @tested_to
    check_figure if figure?
  end

  def check_first_test
    on = @covenant.next_test_on
    if on.nil? then @errors << "Enter the first test date"
    # Every date before today without a result is listed as missing, so a typing slip could list dozens
    elsif on < 1.year.ago.to_date then @errors << "The first test date can't be more than a year ago"
    end
  end

  def check_figure
    @errors << "Choose at most or at least" unless LoanCovenantLimit::COMPARES.key?(@covenant.compare)
    @errors << "Choose what the figure is measured in" unless LoanCovenantLimit::UNITS.key?(@covenant.unit)
    return @errors << "Enter the limit" if @covenant.limit_value.nil?
    return if @errors.any?

    levels = [{ limit: @covenant.limit_value, warning: @covenant.warning_value }, *LoanCovenantLimit.steps(@covenant)]
    return if levels.all? { |level| warns_in_time?(level) }

    @errors << "The warning level must come before the limit: #{@covenant.compare == 'at_most' ? 'below' : 'above'} it"
  end

  def warns_in_time?(level)
    return true if level[:warning].nil?

    @covenant.compare == "at_most" ? level[:warning] < level[:limit] : level[:warning] > level[:limit]
  end

  def figure? = @covenant.kind == "figure"

  # For the loan's History
  def describe
    text = ->(value) { LoanCovenantLimit.text(value, @covenant.unit, @loan.currency) }
    limit = "#{LoanCovenantLimit::COMPARES[@covenant.compare].downcase} #{text.call(@covenant.limit_value)}" if figure?
    warning = "warns at #{text.call(@covenant.warning_value)}" if figure? && @covenant.warning_value
    steps = LoanCovenantLimit.steps(@covenant).map { |s| "#{text.call(s[:limit])} from #{I18n.l(s[:from])}#{" (warns at #{text.call(s[:warning])})" if s[:warning]}" } if figure?
    test = "next test #{I18n.l(@covenant.next_test_on)}" if @covenant.next_test_on
    [@covenant.name, limit, warning, *steps, FREQUENCIES[@covenant.frequency]&.downcase, test].compact.join(", ")
  end

  def log(what, before, after) = @loan.audits.create!(action: "update", audited_changes: { what => [before, after] }, comment: what)
end
