# ③ Record receipt, use money on account, and reverse a receipt. The popup's form loads into loan_receipt_frame from the
# loan page, Overview or Dues, and shows how the money will be split before it is saved.
# Worked examples H18, H19, H21–H23, H25, E22, E23, E25–E28, X22, X25 — openspec/changes/debt-fund-management/business-rules.md#2-dues-receipts-and-overdue--phase-2
# H57 — business-rules.md#5-credit-covenants-and-ratios--phase-4
class LoanReceiptsController < ApplicationController
  include LoanContext

  # Where the popup was opened => the partial that updates that screen in place
  RETURN_TO = { "overview" => "loan_overviews", "dues" => "loan_dues" }.freeze
  PERMITTED = [:received_on, :cash, :tax, :apply, :reference, :excess_use, :treat_as, :client_token, { due_ids: [] }].freeze

  before_action :load_loan, except: :reverse
  after_action :verify_authorized

  def new
    @sent = prefilled
    load_payments
  end

  # The split so far, for the popup. Saves nothing
  def preview
    @sent = sent
    render partial: "loan_receipts/preview", locals: { loan: @loan, sent: @sent, result: LoanReceiptPoster.preview(@loan, attrs) }
  end

  def create
    @sent = sent
    result = LoanReceiptPoster.call(@loan, attrs, user: current_user)
    return saved if result.ok?

    respond_to do |format|
      format.turbo_stream do
        # The split and the reasons, worked out again on what is saved now
        load_payments
        render turbo_stream: turbo_stream.replace("loan_receipt_form", partial: "loan_receipts/form", locals: { loan: @loan, sent: @sent, payments: @payments, result: }),
               status: :unprocessable_content
      end
      format.html { redirect_to loan_path(@loan), alert: result.error }
    end
  end

  # H23
  def reverse
    @receipt = policy_scope(LoanReceipt).find(params[:id])
    # A second click finds it reversed already; the service says so
    authorize @receipt, :create?
    result = LoanReceiptPoster.reverse(@receipt, user: current_user, reason: params[:reversal_reason])
    return redirect_to(loan_path(@receipt.loan), notice: "Receipt reversed.") if result.ok?

    respond_to do |format|
      format.turbo_stream do
        render turbo_stream: turbo_stream.replace("reverse_form_#{@receipt.id}", partial: "loan_receipts/reverse_form", locals: { receipt: @receipt, errors: result.errors, reason: params[:reversal_reason] }),
               status: :unprocessable_content
      end
      format.html { redirect_to loan_path(@receipt.loan), alert: result.error }
    end
  end

  private

  def load_loan
    @loan = policy_scope(Loan).find(params[:loan_id])
    @fund = @loan.fund
    @return_to = params[:return_to].presence_in(RETURN_TO.keys)
    authorize LoanReceipt.new(loan: @loan), :create?
  end

  def sent = params.require(:loan_receipt).permit(PERMITTED).to_h.symbolize_keys

  # Form text → what LoanReceiptPoster takes. `apply` is there only when money on account is being used
  def attrs
    amounts = @sent.key?(:apply) ? { apply_cents: LoanTerms.cents(@sent[:apply]) } : { cash_cents: LoanTerms.cents(@sent[:cash]), tax_cents: LoanTerms.cents(@sent[:tax]) }
    { received_on: LoanTerms.date(@sent[:received_on]), reference: @sent[:reference], excess_use: @sent[:excess_use], treat_as: @sent[:treat_as], due_ids: @sent[:due_ids],
      client_token: @sent[:client_token].to_s.first(36).presence || SecureRandom.uuid, **amounts }
  end

  # What is late, or else the next payment; with due_id, that payment
  def prefilled
    today = Time.zone.today
    # H57: nothing is owed after a write-off, so only what came in is asked for
    return { received_on: today.iso8601, client_token: SecureRandom.uuid, treat_as: "recovery" } if LoanReceiptPoster.recovers?(@loan)

    owed = unpaid
    asked = owed.select { |d| d.id == params[:due_id].to_i }
    due = asked.presence || owed.select { |d| d.due_on <= today }.presence || owed.select { |d| d.due_on == owed.first.due_on }
    # Days away, so it is settled only if it is ticked (G1); a payment asked for by name is ticked too
    ticked = asked.any? || due.any? { |d| d.due_on > today + LoanReceiptMatcher::EARLY_DAYS } ? due.map(&:id) : []
    amount = due.sum(0.to_d, &:unpaid_cents)
    base = { received_on: today.iso8601, client_token: SecureRandom.uuid, due_ids: ticked, excess_use: "on_account" }
    return base.merge(cash: major(amount)) unless params[:use] == "on_account" && @loan.on_account_cents.positive?

    base.merge(apply: major([amount, @loan.on_account_cents].min))
  end

  def major(cents) = cents.positive? ? (cents / 100).to_s("F").delete_suffix(".0") : nil

  def unpaid = @unpaid ||= @loan.loan_dues.where(state: %w[open part]).select { |d| d.unpaid_cents.positive? }

  # To tick from: everything late, the next few, and whatever is ticked already
  def load_payments
    late, later = unpaid.partition { |d| d.due_on <= Time.zone.today }
    ticked = Array(@sent[:due_ids]).map(&:to_i)
    @payments = late + later.each_with_index.select { |d, i| i < 4 || ticked.include?(d.id) }.map(&:first)
  end

  # On the screen it was opened from, only the parts that changed are redrawn; the loan page is drawn again
  def saved
    folder = RETURN_TO[@return_to]
    message = if @sent.key?(:apply) then "Money on account used."
              else @sent[:treat_as] == "recovery" ? "Recovery recorded." : "Receipt recorded."
              end
    if folder && request.format.turbo_stream? && lookup_context.exists?("after_receipt", [folder], true)
      flash.now[:notice] = message
      @after_receipt = "#{folder}/after_receipt"
      render :create
    else
      redirect_to({ "overview" => fund_loan_overview_path(@fund), "dues" => fund_loan_dues_path(@fund) }.fetch(@return_to, loan_path(@loan)), notice: message)
    end
  end
end
