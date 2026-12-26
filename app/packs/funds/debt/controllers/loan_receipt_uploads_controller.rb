# ③ Receipts from a file: download the template, upload, check every row's split, then save them all or none.
# Worked examples H29, X21 — openspec/changes/debt-fund-management/business-rules.md#2-dues-receipts-and-overdue--phase-2
# H-GB — phase9-agents.md#7-worked-examples
class LoanReceiptUploadsController < ApplicationController
  include LoanContext

  before_action :load_fund
  after_action :verify_authorized

  def new; end

  # Reads and splits the file; nothing is saved. The checked rows travel to Save in a signed field, so they can't be
  # changed on the way, and belong to this user and fund only
  def preview
    @import = params[:report_id].present? ? check_proposed : LoanReceiptImport.call(params[:file], loans:, user: current_user)
    @token = verifier.generate(LoanReceiptImport.pack(@import.rows), purpose:, expires_in: 2.hours) if @import.ok?
    redraw(@import.ok? ? :ok : :unprocessable_content)
  end

  def create
    rows = verifier.verified(params[:checked_rows].to_s, purpose:)
    return redirect_to(new_fund_loan_receipt_upload_path(@fund), alert: "The check has expired. Upload the file again.") if rows.blank?

    @import = LoanReceiptImport.save(rows, loans:, user: current_user)
    if @import.ok?
      redirect_to loans_tab_path, notice: "#{helpers.pluralize(rows.size, 'receipt')} saved."
    else
      redraw(:unprocessable_content)
    end
  end

  def template
    package = Axlsx::Package.new
    package.workbook.add_worksheet(name: "Receipts") do |sheet|
      sheet.add_row LoanReceiptImport::HEADERS
      date = sheet.styles.add_style(format_code: "dd/mm/yyyy")
      sheet.add_row ["Nila Foods", "14% NCD 2029", Time.zone.today, 3_150_000, 350_000, "HDFC-1182", "Keep on account"], style: [nil, nil, date, nil, nil, nil, nil]
    end
    send_data package.to_stream.read, filename: "loan_receipts_template.xlsx", type: Mime[:xlsx]
  end

  private

  def load_fund
    set_fund
    authorize new_loan, :record?
    loan_breadcrumbs("Upload receipts")
  end

  # H-GB: the rows ticked on the Loan Receipts agent's report of this fund. Only their numbers are sent; what to save is
  # read from the report, and a row recorded since is left out with a reason
  def check_proposed
    @report = policy_scope(SupportAgentReport, policy_scope_class: LoanAgentReportPolicy::Scope).where(owner: @fund).find(params[:report_id])
    authorize @report, :use?, policy_class: LoanAgentReportPolicy
    picked = Array(params[:rows]).map(&:to_i)
    offered = LoanAgentResult.new(@report, current_user).usable.index_by { |row| row["row"] }
    gone = picked - offered.keys
    return LoanReceiptImport::Result.new(rows: [], errors: gone.map { |row| "Row #{row}: it is already recorded, or can't be recorded from here" }) if gone.any?

    LoanReceiptImport.check(offered.values_at(*picked), loans:, user: current_user)
  end

  def loans = policy_scope(Loan).where(fund_id: @fund.id)

  def verifier = Rails.application.message_verifier(:loan_receipt_upload)

  def purpose = "fund-#{@fund.id}-user-#{current_user.id}"

  def redraw(status)
    respond_to do |format|
      format.turbo_stream { render turbo_stream: turbo_stream.replace("loan_receipt_upload", partial: "loan_receipt_uploads/upload", locals: { fund: @fund, import: @import, token: @token, report: @report }), status: }
      format.html { render :new, status: }
    end
  end
end
