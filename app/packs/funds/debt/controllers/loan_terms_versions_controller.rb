# ② Steps 2–4 of Add loan, and Change terms: fill in or upload the terms, check every payment, send for approval, then
# approve or reject. A version is reached through a loan the user can see; LoanTermsVersionPolicy decides each action,
# and LoanTermsAction makes each change.
# Worked examples H2–H7, H9–H13, E5, X1–X4 — openspec/changes/debt-fund-management/business-rules.md#1-terms-schedule-and-draws--phase-1
class LoanTermsVersionsController < ApplicationController
  include LoanContext

  before_action :set_version, except: %i[create payment_list_template]
  after_action :verify_authorized

  # Change terms: a new draft that starts from the terms in force (H9)
  def create
    @loan = policy_scope(Loan).find(params[:loan_id])
    authorize @loan, :update?
    latest = @loan.latest_version
    # One change at a time: an unfinished version is opened again
    return redirect_to(edit_loan_terms_version_path(latest)) if latest.editable?
    return redirect_to(loan_path(@loan), alert: "New terms are already waiting for approval.") if latest.submitted?

    version = LoanTermsVersion.new(latest.slice(:entity_id, :investment_instrument_id, :terms, :schedule_source, :rating, :seniority, :security_note)
                                         .merge(version_no: latest.version_no + 1))
    result = LoanTermsAction.save(version, {}, user: current_user)
    result.ok? ? redirect_to(edit_loan_terms_version_path(version)) : redirect_to(loan_path(@loan), alert: result.error)
  end

  def edit
    wizard_breadcrumbs
  end

  # Save draft keeps whatever was typed (E5); Next also checks it
  def update
    result = LoanTermsAction.save(@version, version_params, user: current_user)
    keep_commitment if result.ok?
    @errors = result.errors
    return redirect_to(loan_path(@loan), notice: "Draft saved.") if result.ok? && params[:save_draft]

    @errors = LoanTermsAction.problems_for(@version) if result.ok?
    if @errors.empty?
      redirect_to schedule_loan_terms_version_path(@version)
    else
      wizard_breadcrumbs
      render :edit, status: :unprocessable_content
    end
  end

  # The panel beside the form, from what is typed so far
  def preview
    @version.assign_attributes(version_params)
    render partial: "loan_terms_versions/plain_words", locals: { version: @version, currency: @loan.currency }
  end

  # H10, H13, X1, X2: the list becomes this draft's schedule only when every row is right
  def upload
    sent = params.fetch(:loan_terms_version, {}).permit(:issue_on, :face_value, :effective_from)
    terms = LoanTerms.normalize(issue_on: sent[:issue_on], principal: { face_value: sent[:face_value] })
    face = LoanTerms.cents(terms.dig("principal", "face_value"))
    from = LoanTerms.date(sent[:effective_from]) if @version.version_no > 1
    @import = LoanScheduleImport.call(params[:file], issue_on: LoanTerms.date(terms["issue_on"]), face_cents: face, currency: @loan.currency,
                                                     from:, kept: from ? @loan.loan_dues.live.select { |d| d.fixed_before?(from) } : [])
    if @import.ok?
      terms["lines"] = @import.lines
      terms["maturity_on"] = @import.lines.last["due_on"]
      result = LoanTermsAction.save(@version, { terms:, schedule_source: "uploaded", effective_from: from }, user: current_user)
      keep_commitment if result.ok?
      return redirect_to(schedule_loan_terms_version_path(@version)) if result.ok?

      @import.errors.concat(result.errors)
    end
    render turbo_stream: turbo_stream.replace("payment_list_form", partial: "loan_terms_versions/upload_form", locals: { version: @version, loan: @loan, import: @import }),
           status: :unprocessable_content
  end

  def payment_list_template
    authorize LoanTermsVersion.new, :template?
    package = Axlsx::Package.new
    package.workbook.add_worksheet(name: "Payments") do |sheet|
      sheet.add_row LoanScheduleImport::HEADERS
      date = sheet.styles.add_style(format_code: "dd/mm/yyyy")
      sheet.add_row [Time.zone.today >> 3, 300_000, 0, 0], style: [date, nil, nil, nil]
      sheet.add_row [Time.zone.today >> 6, 300_000, 10_000_000, 0], style: [date, nil, nil, nil]
    end
    send_data package.to_stream.read, filename: "payment_list_template.xlsx", type: Mime[:xlsx]
  end

  # Step 3
  def schedule
    problems = LoanTermsAction.problems_for(@version)
    return redirect_to(edit_loan_terms_version_path(@version), alert: problems.to_sentence) if problems.any?

    load_schedule
    wizard_breadcrumbs
  end

  # Step 4
  def finish
    problems = LoanTermsAction.problems_for(@version)
    return redirect_to(edit_loan_terms_version_path(@version), alert: problems.to_sentence) if problems.any?

    load_schedule
    @approvers = approvers
    wizard_breadcrumbs
  end

  def submit
    respond_with_result(LoanTermsAction.submit(@version, user: current_user), "Sent for approval.")
  end

  def withdraw
    respond_with_result(LoanTermsAction.withdraw(@version, user: current_user), "Terms are a draft again.")
  end

  def approve
    respond_with_result(LoanTermsAction.approve(@version, user: current_user), "Terms approved.")
  end

  def reject
    respond_with_result(LoanTermsAction.reject(@version, user: current_user, reason: params[:rejection_reason]), "Terms sent back with your reason.")
  end

  private

  def set_version
    @version = policy_scope(LoanTermsVersion).find(params[:id])
    # The loan the user came from; any of the instrument's loans they can see leads to the same terms
    @loan = policy_scope(Loan).find_by!(investment_instrument_id: @version.investment_instrument_id)
    @fund = @loan.fund
    authorize @version, "#{{ 'preview' => 'update', 'upload' => 'update', 'schedule' => 'update', 'finish' => 'submit' }.fetch(action_name, action_name)}?"
  end

  # Only the listed terms are ever read; status, approver and version number never come from the form
  def version_params
    sent = params.require(:loan_terms_version).permit(:effective_from, :rating, :seniority, :security_note, :source_reference, :source_document_id, terms: LoanTerms::PERMITTED)
    attrs = sent.except(:terms).to_h.compact_blank
    # Cleared fields are cleared, not skipped
    attrs = %w[effective_from rating seniority security_note source_reference].index_with(nil).merge(attrs)
    # A linked agreement must be one of the loan's own documents
    attrs["source_document_id"] = @loan.documents.where(id: sent[:source_document_id]).pick(:id)
    attrs.merge("terms" => LoanTerms.normalize(sent[:terms]), "schedule_source" => "built")
  end

  # A loan made by one fund lends the whole amount, so its limit follows the terms until they are approved
  def keep_commitment
    return unless @version.version_no == 1 && LoanTermsAction.loans_of(@version).where.not(id: @loan.id).none?

    @loan.update!(commitment_cents: [LoanTerms.cents(@version.terms.dig("principal", "face_value")), 0].max, partly_modelled: LoanTerms.partly_modelled?(@version.terms))
  end

  def load_schedule
    # Exactly what approval would create: payments already fixed, then the new ones
    @lines = LoanDuesRebuilder.preview(@loan, @version)
    lent = @loan.loan_draws.map { |d| [d.drawn_on, d.amount_cents] }.presence ||
           [[LoanTerms.date(@version.terms["issue_on"]), LoanTerms.cents(@version.terms.dig("principal", "face_value"))]]
    @yearly_return = LoanReturn.pct(LoanReturn.flows(@version.terms, lent, @lines))
  end

  # Who can approve: the firm's Approver-role staff with edit access to the fund, the preparer included (H16)
  def approvers
    people = User.where(entity_id: @loan.entity_id).with_role(:approver).order(:first_name).limit(50).to_a
    # FundPolicy#update? for all of them in two queries: a company admin, or edit access to this fund
    admins = User.where(id: people.map(&:id)).with_role(:company_admin).pluck(:id)
    editors = AccessRight.where(owner_type: "Fund", owner_id: @fund.id, user_id: people.map(&:id)).select { |ar| ar.permissions.set?(:update) }.map(&:user_id)
    people.select { |u| (admins + editors).include?(u.id) }.map(&:full_name)
  end

  def wizard_breadcrumbs = loan_breadcrumbs("#{@loan.borrower_name}: #{@loan.name}")

  def respond_with_result(result, notice)
    result.ok? ? redirect_to(loan_path(@loan), notice:) : redirect_to(loan_path(@loan), alert: result.error)
  end
end
