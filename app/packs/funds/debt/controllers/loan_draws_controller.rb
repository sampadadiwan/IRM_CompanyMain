# ② Record draw, and correct one entered wrongly (H32, H33, X26), from the popup on the loan page. A refusal redraws the popup's form with the reason (X5, X6, X8–X10, X13).
class LoanDrawsController < ApplicationController
  include LoanContext

  after_action :verify_authorized

  def create
    @loan = policy_scope(Loan).find(params[:loan_id])
    authorize @loan, :record?
    sent = params.require(:loan_draw).permit(:drawn_on, :amount, :client_token)
    @draw = LoanDraw.new(drawn_on: sent[:drawn_on], amount_cents: LoanTerms.cents(sent[:amount]), client_token: sent[:client_token].presence || SecureRandom.uuid)
    result = LoanDrawRecorder.call(@loan, drawn_on: @draw.drawn_on, amount_cents: @draw.amount_cents, client_token: @draw.client_token.first(36), user: current_user)
    return redirect_to(loan_path(@loan), notice: "Draw recorded.") if result.ok?

    respond_to do |format|
      format.turbo_stream do
        render turbo_stream: turbo_stream.replace("loan_draw_form", partial: "loan_draws/form", locals: { loan: @loan, draw: @draw, errors: result.errors }),
               status: :unprocessable_content
      end
      format.html { redirect_to loan_path(@loan), alert: result.error }
    end
  end

  # H32, H33: the purchase, the payments and the position change with the draw
  def correct
    @draw = LoanDraw.where(loan_id: policy_scope(Loan).select(:id)).find(params[:id])
    authorize @draw.loan, :record?
    sent = params.require(:loan_draw).permit(:drawn_on, :amount, :correction_reason)
    remove = params[:remove].present?
    result = LoanDrawCorrector.call(@draw, drawn_on: sent[:drawn_on].presence&.to_date, amount_cents: LoanTerms.cents(sent[:amount]), reason: sent[:correction_reason], remove:, user: current_user)
    return redirect_to(loan_path(@draw.loan), notice: remove ? "Draw removed." : "Draw corrected.") if result.ok?

    respond_to do |format|
      format.turbo_stream do
        render turbo_stream: turbo_stream.replace("correct_form_#{@draw.id}", partial: "loan_draws/correct_form",
                                                                              locals: { draw: @draw, errors: result.errors, reason: sent[:correction_reason] }),
               status: :unprocessable_content
      end
      format.html { redirect_to loan_path(@draw.loan), alert: result.error }
    end
  rescue Date::Error
    redirect_to loan_path(@draw.loan), alert: "Enter the date the money was lent"
  end
end
