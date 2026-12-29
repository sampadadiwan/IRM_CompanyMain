# ⑦ The Period close screen of a fund's loans: the period to close with its checklist and figures, the popups that submit,
# approve and reopen it, past closes, and the loan report. Figures are LoanCloseBuilder's until a period is sent for
# approval, and the saved ones after that. Access is LoanPeriodClosePolicy; whether a step is still possible is
# LoanCloseApprover, which answers in words.
# Worked examples H63–H66, H71, E55–E57, X38, X39 — openspec/changes/debt-fund-management/business-rules.md#6-period-close-and-the-books--phase-5
class LoanPeriodClosesController < ApplicationController
  include LoanContext

  # step => [the policy's question, what to say when done]
  STEPS = { "approve" => [:approve?, "%s is closed. Generate the fund's ratios again to include its loan interest."],
            "reject" => [:approve?, "%s was sent back."],
            "withdraw" => [:prepare?, "%s is back in Draft."],
            "reopen" => [:reopen?, "Reopening %s was sent for approval."],
            "approve_reopen" => [:approve?, "%s is open again."],
            "reject_reopen" => [:approve?, "%s stays closed."] }.freeze
  PAST = 12

  before_action :set_fund, except: %i[review decide]
  before_action :set_close, only: %i[review decide]
  after_action :verify_authorized

  def index
    authorize blank_close, :index?
    load_period
    load_figures if @period
    @past = LoanPeriodClose.where(fund_id: @fund.id, status: %w[closed reopen_requested reopened]).includes(:closed_by).order(period_to: :desc, id: :desc).limit(PAST).to_a
    @past_totals = LoanPeriodFigure.where(loan_period_close_id: @past.map(&:id)).group(:loan_period_close_id).sum(:receivable_fund_cents)
    loan_breadcrumbs("Period close")
  end

  # The popup that sends a close for approval
  def new
    authorize blank_close, :prepare?
    load_period
    raise ActiveRecord::RecordNotFound if @period.nil?

    @built = LoanCloseBuilder.call(@fund, from: @period.first, to: @period.last, values: typed_values)
  end

  def create
    authorize blank_close, :prepare?
    load_period
    raise ActiveRecord::RecordNotFound if @period.nil?

    result = LoanCloseApprover.submit(@fund, @period, user: current_user)
    return redirect_to(period_path(@period.last), notice: "#{result.close.label} was sent for approval.") if result.ok?

    refuse("loan_close_submit", "submit", { fund: @fund, period: @period, built: LoanCloseBuilder.call(@fund, from: @period.first, to: @period.last, values: typed_values),
                                            errors: result.errors }, result.error)
  end

  # The popup for loans without a value in the period
  def values
    authorize blank_close, :prepare?
    load_period
    raise ActiveRecord::RecordNotFound if @period.nil?

    @rows = value_rows
  end

  def save_values
    authorize blank_close, :prepare?
    load_period
    raise ActiveRecord::RecordNotFound if @period.nil?

    # An empty box takes a typed value away; empty is not zero
    sent = params.fetch(:values, {})
    sent = sent.respond_to?(:to_unsafe_h) ? sent.to_unsafe_h : {}
    sent = sent.to_h { |id, text| [id.to_i, LoanTerms.number(text)&.*(100)&.round] }
    # Only loans of this fund that this user may see
    sent = sent.slice(*policy_scope(Loan).where(fund_id: @fund.id, id: sent.keys).reorder(nil).pluck(:id))
    result = LoanCloseApprover.save_values(@fund, @period, sent)
    return redirect_to(period_path(@period.last), notice: "Values saved. They count once the close is approved.") if result.ok?

    refuse("loan_close_values", "values_form", { fund: @fund, period: @period, rows: value_rows, errors: result.errors }, result.error)
  end

  # The report's popup, or the file itself
  def report
    authorize blank_close, :index?
    respond_to do |format|
      format.html
      format.xlsx do
        @report = LoanReport.new(@fund, user: current_user, from: LoanTerms.date(params[:from]), to: LoanTerms.date(params[:to]), by: params[:by])
        response.headers["Content-Disposition"] = "attachment; filename=loan_report_#{@report.to.iso8601}.xlsx"
      end
    end
  end

  def review; end

  def decide
    note = params[:note]
    result = case @step
             when "approve" then LoanCloseApprover.approve(@close, user: current_user)
             when "withdraw" then LoanCloseApprover.withdraw(@close)
             when "approve_reopen" then LoanCloseApprover.approve_reopen(@close, user: current_user)
             when "reject" then LoanCloseApprover.reject(@close, user: current_user, reason: note)
             when "reject_reopen" then LoanCloseApprover.reject_reopen(@close, user: current_user, reason: note)
             else LoanCloseApprover.request_reopen(@close, user: current_user, reason: note)
             end
    return redirect_to(period_path(@close.period_to), notice: format(STEPS.fetch(@step).last, @close.label)) if result.ok?

    # As it is now: someone else may have decided it
    refuse("loan_close_review", "review", { close: LoanPeriodClose.find(@close.id), step: @step, note:, errors: result.errors }, result.error)
  end

  private

  def blank_close = LoanPeriodClose.new(fund: @fund, entity_id: @fund.entity_id)

  def set_close
    @close = policy_scope(LoanPeriodClose).find(params[:id])
    @fund = @close.fund
    @step = params[:step].presence_in(STEPS.keys) || raise(ActiveRecord::RecordNotFound)
    authorize @close, STEPS.fetch(@step).first
  end

  # The one asked for, or the next to close. When the next one hasn't begun, the one just closed
  def load_period
    @setting = LoanSetting.for(@fund)
    @last = LoanPeriodClose.latest(@fund.id)
    asked = LoanTerms.date(params[:period_to])
    @close = LoanPeriodClose.where(fund_id: @fund.id).find_by(id: params[:close_id]) if params[:close_id].present?
    @close ||= LoanPeriodClose.live.where(fund_id: @fund.id).find_by(period_to: asked) if asked
    return @period = @close.period_from..@close.period_to if @close

    @first_choices = @last ? [] : LoanPeriods.first_choices(@fund, setting: @setting)
    @period = (LoanPeriods.ending(asked, setting: @setting, last: @last) if asked) || LoanPeriods.next(@fund, setting: @setting, last: @last)
    @period = @last.period_from..@last.period_to if @last && @period.first > Time.zone.today
    @close = LoanPeriodClose.live.where(fund_id: @fund.id).find_by(period_to: @period.last)
  end

  # Saved figures once it was sent; before that, worked out now
  def load_figures
    if @close && !@close.draft?
      @figures = @close.loan_period_figures.includes(:loan).sort_by { |figure| [figure.loan.borrower_name, figure.loan_id] }
      @figures.each { |figure| figure.loan.association(:fund).target = @fund }
      records = LoanRecords.new(@fund, @figures.map(&:loan))
      @cash = @figures.to_h { |figure| [figure.loan_id, records.cash(figure.loan, @period.first, @period.last)] }
    else
      @built = LoanCloseBuilder.call(@fund, from: @period.first, to: @period.last, values: typed_values)
      @figures = @built.rows.map { |row| LoanPeriodFigure.new(loan: row.loan, **row.attributes) }
      @cash = @built.rows.to_h { |row| [row.loan.id, LoanRecords::Cash.new(due: row.due, received: row.received_of_due)] }
    end
    @totals = close_totals
    @interest = LoanInterestDistribution.new(@fund, user: current_user).offer
  end

  # In the fund's currency, at the rate of the period's last day
  def close_totals
    in_fund = ->(figure, cents) { (cents.to_d * (figure.exchange_rate || 0)).round }
    keys = %i[fell_due accrued accrued_before income discount unpaid receivable value]
    totals = keys.index_with { |key| @figures.sum(0.to_d) { |figure| in_fund.call(figure, figure[:"#{key}_cents"]) } }
    # As the fund's value counts it
    totals[:receivable] = @figures.sum(0.to_d, &:receivable_fund_cents)
    %i[due received].each { |key| totals[key] = @figures.sum(0.to_d) { |figure| in_fund.call(figure, @cash.fetch(figure.loan_id).public_send(key)) } }
    totals
  end

  def typed_values
    return {} if @close.nil?

    @close.loan_period_figures.where(value_typed: true).pluck(:loan_id, :value_cents).to_h
  end

  # Loans still owed that have no price dated in the period, or a typed one
  def value_rows
    LoanCloseBuilder.call(@fund, from: @period.first, to: @period.last, values: typed_values).rows.select { |row| row.outstanding.positive? && (row.value.nil? || row.value_typed) }
  end

  def period_path(date) = fund_loan_period_closes_path(@fund, period_to: date.iso8601)

  # The popup drawn again with the reasons
  def refuse(id, partial, locals, message)
    respond_to do |format|
      format.turbo_stream { render turbo_stream: turbo_stream.replace(id, partial: "loan_period_closes/#{partial}", locals:), status: :unprocessable_content }
      format.html { redirect_to fund_loan_period_closes_path(@fund), alert: message }
    end
  end
end
