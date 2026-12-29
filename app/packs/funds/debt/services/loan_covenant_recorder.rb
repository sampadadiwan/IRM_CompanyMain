# ⑤ Records the result of one covenant test, or corrects one. A person always saves it; the limit in force on the test
# date decides the result. A correction adds a row and keeps the old one. A breach never changes the loan's status by
# itself: LoanCreditSuggester may suggest Watch.
# Worked examples H47, H48, H50–H53, E43–E46, E50, X34 — openspec/changes/debt-fund-management/business-rules.md#5-credit-covenants-and-ratios--phase-4
class LoanCovenantRecorder
  # Kind of covenant => what a person can answer
  ANSWERS = { "figure" => %w[figure untestable], "document" => %w[accepted broken], "confirmation" => %w[kept broken untestable] }.freeze
  FREQUENCY_MONTHS = { "monthly" => 1, "quarterly" => 3, "half_yearly" => 6, "yearly" => 12 }.freeze
  # Nobody has an answer yet: never a pass, and still to be recorded
  GAPS = %w[missing untestable].freeze

  Result = Struct.new(:test, :errors, keyword_init: true) do
    def ok? = errors.empty?
    def error = errors.to_sentence
  end
  # What saving would record; nil result while something is still to be filled in
  Outcome = Struct.new(:result, :value, :limit, :warning, :room, :fix_by, :next_on, keyword_init: true)

  class << self
    # attrs: test_on, answer, value, fix_by, note, document_id, kpi_report_id, and replaces (id of the result the form showed)
    def call(covenant, attrs, user:) = new(covenant, user, attrs).call

    # For the popup, as it is filled in. Saves nothing
    def preview(covenant, attrs, user:) = new(covenant, user, attrs).outcome

    # The test after `on`, or nil for a promise tested once. Counted from the first test: one on a month's last day stays
    # on the last day (31/03, 30/06), and one on the 30th comes back to the 30th after February
    def next_test_after(covenant, on)
      months = FREQUENCY_MONTHS[covenant.frequency]
      return if months.nil?

      first = covenant.loan_covenant_tests.minimum(:test_on) || on
      last_day = (on >> months).end_of_month
      first == first.end_of_month ? last_day : last_day.change(day: [first.day, last_day.day].min)
    end

    # The loan's own documents this user can open, newest first: the evidence to choose from, and to check a sent id against
    def evidence(loan, user)
      visible = {}
      loan.documents.not_templates.includes(:folder, :owner).order(id: :desc).limit(50).select do |document|
        policy = DocumentPolicy.new(user, document)
        # One loan owns them all, so whether the user can see it is asked once
        policy.owner_visibility = visible
        policy.show?
      end
    end

    # The dates a result can be recorded for: the next test, and earlier ones still without an answer
    def open_dates(covenant)
      gaps = covenant.loan_covenant_tests.where(current: true, result: GAPS).order(:test_on).pluck(:test_on)
      [*gaps, (covenant.next_test_on if ready?(covenant))].compact
    end

    # H52: a document can be accepted early. A figure or a promise can't be known before its date
    def ready?(covenant) = covenant.next_test_on.present? && (covenant.kind == "document" || covenant.next_test_on <= Time.zone.today)

    # The result is saved already: a suggestion that fails is reported, and the morning job tries again
    def suggest(loan)
      # Never under the loan's lock, a caller's transaction included: LoanCreditDecider locks a decision before its loan,
      # so the two could wait for each other
      ActiveRecord.after_all_transactions_commit do
        LoanCreditSuggester.call(loan.reload, on: Time.zone.today)
      rescue StandardError => e
        ErrorReport.notify(e, source: "LoanCovenantRecorder", entity_id: loan.entity_id, loan_id: loan.id)
      end
    end
  end

  def initialize(covenant, user, attrs)
    @covenant = covenant
    @loan = covenant.loan
    @user = user
    @attrs = attrs.to_h.symbolize_keys
    @on = LoanTerms.date(@attrs[:test_on])
    @value = LoanTerms.number(@attrs[:value].to_s.strip) if answer == "figure"
    @note = @attrs[:note].to_s.strip
    @errors = []
  end

  def call
    test = replaced = nil
    @loan.with_lock do
      # Read again under the loan's lock, which every change to its covenants takes
      @covenant.reload
      replaced = @covenant.loan_covenant_tests.find_by(test_on: @on, current: true) if @on
      # A double click finds the first one's result
      next test = replaced if replaced && repeated?(replaced)

      check(replaced)
      raise ActiveRecord::Rollback if @errors.any?

      test = record(replaced)
    end
    # Withdrawing a waiver and suggesting a status lock a decision first, so both wait until the loan's lock is gone
    ActiveRecord.after_all_transactions_commit { follow_up(test, replaced) } if @errors.empty? && test != replaced
    Result.new(test:, errors: @errors)
  rescue ActiveRecord::RecordInvalid => e
    Result.new(errors: e.record.errors.full_messages)
  rescue ActiveRecord::RecordNotUnique
    Result.new(errors: ["Someone has just recorded a result for this date. Close this and look again"])
  end

  def outcome
    result, level = judged
    fix_by = result == "breach" ? LoanTerms.date(@attrs[:fix_by]) : nil
    next_on = @on && @on == @covenant.next_test_on ? self.class.next_test_after(@covenant, @on) : @covenant.next_test_on
    Outcome.new(result:, value: @value, limit: level&.limit, warning: level&.warning, room: level&.room, fix_by:, next_on:)
  end

  private

  def answer = @attrs[:answer].to_s

  # [result, the comparison]; both nil while the figure or the answer is missing
  def judged
    case answer
    when "figure"
      return if @value.nil? || @on.nil?

      verdict = LoanCovenantLimit.on(@covenant, @on).judge(@value)
      [verdict.result, verdict]
    when "accepted", "kept" then ["pass", nil]
    when "broken" then ["breach", nil]
    when "untestable" then ["untestable", nil]
    end
  end

  def check(replaced)
    return @errors << "This loan is closed" if @loan.status == "closed"
    return @errors << "Testing of this covenant stopped on #{I18n.l(@covenant.ended_on)}" if @covenant.ended_on
    return @errors << "Choose the test date" if @on.nil?
    return unless date_ok?(replaced)
    return @errors << "Choose an answer" unless answer.in?(ANSWERS.fetch(@covenant.kind))

    check_value if answer == "figure"
    check_evidence
    check_fix_by if @errors.empty? && judged.first == "breach"
    check_note(replaced)
  end

  def date_ok?(replaced)
    # Two people, or an old popup: never write over a result this person hasn't seen
    if replaced&.id != @attrs[:replaces].presence&.to_i
      @errors << "Someone has recorded a result for #{I18n.l(@on)} since you opened this. Close it and look again"
    elsif replaced.nil? && @on != @covenant.next_test_on
      @errors << "#{I18n.l(@on)} isn't a test date of this covenant"
    elsif replaced.nil? && @on > Time.zone.today && answer != "accepted"
      @errors << "The test date, #{I18n.l(@on)}, hasn't come yet"
    end
    @errors.empty?
  end

  def check_value
    return @errors << "Enter the figure. If there isn't one, choose Can't be tested" if @value.nil?
    return @errors << "The figure can have #{LoanCovenantLimit::DECIMALS} decimals at most" if @value != @value.round(LoanCovenantLimit::DECIMALS)
    return unless @value.negative? && @covenant.compare == "at_most" && @covenant.unit == "x" && @note.empty?

    # Debt over a loss is a minus, which looks like a pass and is the opposite
    @errors << "The figure is below zero. If earnings are negative, choose Can't be tested; if the borrower has more cash than debt, say so in the note"
  end

  def check_evidence
    # Looked up among the loan's documents this user can open, whatever id was sent
    if @attrs[:document_id].present?
      @document = self.class.evidence(@loan, @user).find { |document| document.id == @attrs[:document_id].to_i }
      @errors << "Choose a document of this loan" if @document.nil?
    elsif answer == "accepted" then @errors << "Choose the document you accept"
    elsif answer == "kept" && @note.empty? then @errors << "Choose the document that shows it, or say in the note how you know"
    end
  end

  # H48
  def check_fix_by
    @fix_by = LoanTerms.date(@attrs[:fix_by])
    if @fix_by.nil? then @errors << "This is a breach. Enter the date the borrower must fix it by"
    elsif @fix_by < @on then @errors << "The date to fix it by can't be before the test date"
    end
  end

  def check_note(replaced)
    @errors << "Keep the note under 500 characters" if @note.length > 500
    return if @note.present?

    # X34
    if answer == "untestable" then @errors << "Say in the note why it can't be tested"
    # E45. Filling in a result nobody had recorded isn't a correction (E50)
    elsif replaced && replaced.result != "missing" then @errors << "Say in the note why the result is changing"
    end
  end

  def repeated?(test)
    result, = judged
    @attrs[:replaces].blank? && test.user_id == @user.id && test.result == result && test.value == @value && test.note.to_s == @note && test.created_at > 1.minute.ago
  end

  def record(replaced)
    result, verdict = judged
    # Empty, not false: the unique index lets any number of replaced results share a date only when they are empty
    replaced&.update_columns(current: nil, updated_at: Time.current)
    test = @covenant.loan_covenant_tests.create!(
      entity_id: @covenant.entity_id, user: @user, test_on: @on, current: true, result:, value: @value, limit_used: verdict&.limit, warning_used: verdict&.warning,
      fix_by: @fix_by, note: @note.presence, document: @document, kpi_report: used_report
    )
    # H52: a year from the date promised, not from the day it was accepted
    @covenant.update!(next_test_on: self.class.next_test_after(@covenant, @on)) if @on == @covenant.next_test_on
    log(test, replaced)
    test
  end

  # H51: named only when the report is one this user can see and the figure saved is the one it shows
  def used_report
    return if @attrs[:kpi_report_id].blank? || @value.nil?

    figure = LoanKpiFigure.for(@covenant, test_on: @on, user: @user)
    figure.report if figure&.value == @value && figure.report&.id == @attrs[:kpi_report_id].to_i
  end

  # On the loan's own History, in words
  def log(test, replaced)
    what = replaced && replaced.result != "missing" ? "Covenant result corrected" : "Covenant result recorded"
    @loan.audits.create!(action: "update", audited_changes: { what => [replaced && describe(replaced), describe(test)] }, comment: what)
  end

  def describe(test)
    figure = " (#{LoanCovenantLimit.text(test.value, @covenant.unit, @loan.currency)} against #{LoanCovenantLimit.text(test.limit_used, @covenant.unit, @loan.currency)})" if test.value
    label = LoanCovenantList::RESULTS.fetch(test.result).downcase
    ["#{@covenant.name}, #{I18n.l(test.test_on)}: #{label}#{figure}", test.note].compact.join(". ")
  end

  def follow_up(test, replaced)
    withdraw_waiver(replaced) if replaced
    self.class.suggest(@loan)
    # The same breach with another figure isn't news
    LoanCreditNotifier.covenant_breached(test, by: @user) if test.result == "breach" && replaced&.result != "breach"
  rescue StandardError => e
    # The result is saved: a notice that fails must not look like a failed save
    ErrorReport.notify(e, source: "LoanCovenantRecorder", entity_id: @loan.entity_id, loan_covenant_test_id: test.id)
  end

  # S17: a request about a result that no longer counts. After the save, as the decider locks the decision before the
  # loan; if this fails, LoanCreditEffects::Waiver still refuses to approve it
  def withdraw_waiver(replaced)
    LoanCreditDecision.where(kind: "waiver", status: "requested", loan_covenant_test_id: replaced.id).find_each do |decision|
      LoanCreditDecider.withdraw(decision, user: @user, note: "The covenant result was corrected")
    end
  end
end
