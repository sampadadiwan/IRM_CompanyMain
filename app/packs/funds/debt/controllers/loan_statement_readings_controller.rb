# ⑨ Dues › Read bank statement: takes the file and starts the Loan Receipts agent for the fund. Saves no receipt.
# Worked examples H-GA, X-GC — openspec/changes/debt-fund-management/phase9-agents.md#5-workflow-journey
class LoanStatementReadingsController < ApplicationController
  include LoanContext

  before_action :load_agent
  after_action :verify_authorized

  def new; end

  def create
    file = params[:file]
    problem = LoanStatementReader.problem(file)
    return refuse(problem) if problem

    # Kept outside the fund's documents, which investors may see, and deleted once read
    stored = Shrine.upload(file.tempfile, :cache, metadata: false)
    name = file.original_filename.to_s
    report = LoanReceiptsAgent.start(@agent, owner: @fund, user: current_user, input: { "file" => stored.data, "extension" => File.extname(name).downcase, "name" => name.truncate(100) })
    redirect_to loan_agent_report_path(report), status: :see_other
  end

  private

  def load_agent
    set_fund
    authorize new_loan, :record?
    # X-GC: off for the firm, or debt funds off, is refused like a page the person may not open
    @agent = LoanReceiptsAgent.record_for(@fund) or raise Pundit::NotAuthorizedError
  end

  def refuse(problem)
    respond_to do |format|
      format.turbo_stream { render turbo_stream: turbo_stream.replace("statement_form", partial: "loan_statement_readings/form", locals: { fund: @fund, problem: }), status: :unprocessable_content }
      format.html { redirect_to fund_loan_dues_path(@fund), alert: problem }
    end
  end
end
