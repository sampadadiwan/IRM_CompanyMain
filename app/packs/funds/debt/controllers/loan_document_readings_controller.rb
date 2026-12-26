# ⑨ Loan › Credit › Read a document: takes one of the loan's own documents and starts the Loan Covenants agent. Saves no
# covenant and no result.
# Worked examples H-GC, H-GD, X-GC — openspec/changes/debt-fund-management/phase9-agents.md#5-workflow-journey
class LoanDocumentReadingsController < ApplicationController
  include LoanContext

  before_action :load_agent
  after_action :verify_authorized

  def new
    load_documents
  end

  def create
    load_documents
    # Among the documents this person can open on this loan, whatever id was sent
    document = @documents.find { |d| d.id == params[:document_id].to_i }
    kind = params[:kind].presence_in(LoanCovenantReader::KINDS.keys)
    problem = if document.nil? then "Choose a document"
              elsif kind.nil? then "Say what the document is"
              else LoanAiLimit.refusal(current_user, instead: "enter the figures yourself")
              end
    return refuse(problem) if problem

    report = LoanCovenantsAgent.start(@agent, owner: @loan, user: current_user, input: { "document_id" => document.id, "kind" => kind, "name" => document.name.truncate(100) })
    redirect_to loan_agent_report_path(report), status: :see_other
  end

  private

  def load_agent
    @loan = policy_scope(Loan).find(params[:loan_id])
    @fund = @loan.fund
    authorize @loan, :record?
    @agent = LoanCovenantsAgent.record_for(@fund) if @loan.status != "closed"
    raise Pundit::NotAuthorizedError if @agent.nil?
  end

  def load_documents
    @documents = LoanCovenantRecorder.evidence(@loan, current_user).select { |document| LoanDocumentPages.readable?(document) }
  end

  def refuse(problem)
    respond_to do |format|
      format.turbo_stream do
        render turbo_stream: turbo_stream.replace("document_form", partial: "loan_document_readings/form", locals: { loan: @loan, documents: @documents, problem:, chosen: params[:document_id], kind: params[:kind] }), status: :unprocessable_content
      end
      format.html { redirect_to loan_path(@loan, tab: "credit-tab"), alert: problem }
    end
  end
end
