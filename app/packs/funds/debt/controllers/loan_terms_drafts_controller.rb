# ① Describe in words: a loan's first terms from a description or a term sheet. The page shows what was used, what is
# still open and what each correction would change; the AI runs in LoanTermsDraftJob. Drafts are reached through loans
# the user can see, LoanTermsDraftPolicy#draft? guards every change, and LoanTermsDraftAction makes it.
# Worked examples H41–H46, E37–E42, X27–X33 — openspec/changes/debt-fund-management/business-rules.md#4-describing-a-loan-in-words--phase-3
class LoanTermsDraftsController < ApplicationController
  include LoanContext

  before_action :set_draft, except: :create
  after_action :verify_authorized

  # The popup on step "terms": a new description replaces the last one, which stays in the database
  def create
    @loan = policy_scope(Loan).find(params[:loan_id])
    authorize LoanTermsDraft.new(loan: @loan, entity_id: @loan.entity_id), :draft?
    result = LoanTermsDraftAction.start(@loan, user: current_user, description: sent[:description].to_s.strip, file: sent[:file])
    return redirect_to(loan_terms_draft_path(result.draft)) if result.ok?

    redirect_back_or_to(edit_loan_terms_version_path(@loan.latest_version), alert: result.error)
  end

  def show
    # One query each, whatever the number of rounds
    ActiveRecord::Associations::Preloader.new(records: [@draft], associations: [:source_document, { rounds: :user }]).call
    @editable = policy(@draft).draft?
    @readiness = LoanTermsReadiness.new(@draft)
    @figures = @readiness.figures
    @version = @loan.latest_version
    loan_breadcrumbs("#{@loan.borrower_name}: #{@loan.name}")
  end

  # H45: "Tell CapHive what to fix"
  def ask = respond(LoanTermsDraftAction.ask(@draft, kind: "nudge", input: sent[:input].to_s.strip, **who))
  # H43
  def answer = respond(LoanTermsDraftAction.answer(@draft, question_id: sent[:question_id], value: sent[:value].to_s.strip, **who))
  def confirm = respond(LoanTermsDraftAction.confirm(@draft, question_id: sent[:question_id], **who))
  # E39: a term typed on the page
  def change = respond(LoanTermsDraftAction.edit(@draft, path: sent[:path], value: sent[:value].to_s.strip, **who))
  # H44, X27
  def figure = respond(LoanTermsDraftAction.figure(@draft, which: sent[:which], amount: sent[:value], **who))
  def forget_figure = respond(LoanTermsDraftAction.forget_figure(@draft, which: sent[:which], **who))

  def accept
    respond(LoanTermsDraftAction.accept(@draft, round_id: sent[:round_id], option: sent[:option], keep_locked: sent[:keep_locked] == "1", **who))
  end

  def decline = respond(LoanTermsDraftAction.decline(@draft, round_id: sent[:round_id], round_no: sent[:round_no]))
  # H46
  def undo = respond(LoanTermsDraftAction.undo(@draft, round_no: sent[:round_no]))

  # Fills in the form; sending the terms for approval stays a step of its own
  def use
    result = LoanTermsDraftAction.use(@draft, user: current_user, round_no: sent[:round_no])
    return respond(result) unless result.ok?

    redirect_to edit_loan_terms_version_path(@loan.latest_version), notice: "The terms are filled in. Check them, then choose Next."
  end

  private

  def set_draft
    @draft = policy_scope(LoanTermsDraft).find(params[:id])
    @loan = @draft.loan
    @fund = @loan.fund
    authorize @draft, action_name == "show" ? :show? : :draft?
  end

  # Always inside one key, which the logs filter as a whole (X31)
  def sent
    @sent ||= params.fetch(:loan_terms_draft, {}).permit(:description, :file, :input, :path, :value, :round_no, :round_id, :option, :keep_locked, :question_id, :which)
  end

  # The round the person's page showed (E41)
  def who = { user: current_user, round_no: sent[:round_no] }

  def respond(result)
    result.ok? ? redirect_to(loan_terms_draft_path(@draft)) : redirect_to(loan_terms_draft_path(@draft), alert: result.error)
  end
end
