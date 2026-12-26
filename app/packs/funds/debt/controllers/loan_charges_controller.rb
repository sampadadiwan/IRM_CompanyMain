# ③ Add a charge (penal interest, revenue share, other fee) and cancel one, from the loan page.
# Worked examples H26–H28, E20, X23, X24 — openspec/changes/debt-fund-management/business-rules.md#2-dues-receipts-and-overdue--phase-2
class LoanChargesController < ApplicationController
  include LoanContext

  after_action :verify_authorized

  def new
    load_loan
    @suggestion = LoanChargeRecorder.suggest(@loan, on: Time.zone.today)
    @sent = { charge_type: @suggestion ? "penal_interest" : nil, amount: @suggestion && (@suggestion.amount_cents.to_d / 100).to_s("F"), due_on: Time.zone.today.iso8601, client_token: SecureRandom.uuid }
  end

  def create
    load_loan
    @sent = params.require(:loan_charge).permit(:charge_type, :amount, :due_on, :charge_reason, :client_token).to_h.symbolize_keys
    result = LoanChargeRecorder.call(@loan, { charge_type: @sent[:charge_type], amount_cents: LoanTerms.cents(@sent[:amount]), due_on: LoanTerms.date(@sent[:due_on]),
                                              charge_reason: @sent[:charge_reason], client_token: @sent[:client_token].to_s.first(36).presence || SecureRandom.uuid }, user: current_user)
    return redirect_to(loan_path(@loan), notice: "Charge added.") if result.ok?

    refuse("loan_charge_form", "loan_charges/form", { loan: @loan, sent: @sent, suggestion: LoanChargeRecorder.suggest(@loan, on: Time.zone.today), errors: result.errors }, result)
  end

  # H28, X24
  def cancel
    @due = LoanDue.where(kind: "charge", loan_id: policy_scope(Loan).select(:id)).find(params[:id])
    @loan = @due.loan
    authorize @loan, :record?
    result = LoanChargeRecorder.cancel(@due, user: current_user, reason: params[:cancel_reason])
    return redirect_to(loan_path(@loan), notice: "Charge cancelled.") if result.ok?

    refuse("cancel_form_#{@due.id}", "loan_charges/cancel_form", { due: @due, loan: @loan, errors: result.errors, reason: params[:cancel_reason] }, result)
  end

  private

  def load_loan
    @loan = policy_scope(Loan).find(params[:loan_id])
    @fund = @loan.fund
    authorize @loan, :record?
  end

  # The popup's form again, with the reasons
  def refuse(id, partial, locals, result)
    respond_to do |format|
      format.turbo_stream { render turbo_stream: turbo_stream.replace(id, partial:, locals:), status: :unprocessable_content }
      format.html { redirect_to loan_path(@loan), alert: result.error }
    end
  end
end
