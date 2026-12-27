# ⑨ The Loan Covenants agent: reads one document of one loan and proposes covenants, or results for the covenants the loan
# has. Every proposal carries its page and quote. A person opens it in the ordinary form and saves; code then decides pass
# or breach, as always.
# Worked examples H-GC, H-GD, E-GD, X-GA–X-GC, X-GE — openspec/changes/debt-fund-management/phase9-agents.md#43-loan-covenants-loancovenantsagent-one-loan-and-one-document-per-run
class LoanCovenantsAgent < LoanAgentService
  DESCRIPTION = "Reads a loan agreement, or a borrower's accounts, and proposes covenants and results with the page and the words they come from.".freeze

  LONG_DESCRIPTION = <<~DESC.freeze
    Reads one document that is already on a loan.

    • Loan agreement or term sheet — proposes each covenant: its limit, how often it is tested, and the page and words it is from
    • Accounts or certificate — proposes a result for each covenant whose figure is stated in the document
    • Check — a proposal is dropped when its words aren't in the document, or its figure isn't in those words

    It works from a loan's Credit tab, Read a document. A person opens a proposal in the ordinary form and saves it. The agent
    never decides whether a covenant is kept, and never calculates a figure.
  DESC

  STEP_LABELS = { read_document: "Read document", find_covenants: "Find covenants", check_sources: "Check the sources" }.freeze
  UNREADABLE = "We couldn't read this document. Enter the figures yourself".freeze

  def self.run_now_note = "This agent works from a loan. Open a loan, choose Credit, then Read a document."

  step :read_document
  step :find_covenants
  step :check_sources

  # Nothing to do when run from a schedule
  def targets(_entity_id) = []

  private

  def read_document(ctx, target:, **)
    step_of(ctx, :read_document) do |report|
      check_allowed(ctx, target)
      input = report.json_fields["input"].to_h
      # Looked up among this loan's own documents again: it may have been deleted or hidden since
      document = LoanCovenantRecorder.evidence(target, ctx[:user]).find { |d| d.id == input["document_id"] } or raise Stop, "The document is no longer on this loan"
      ctx[:kind] = input["kind"]
      ctx[:covenants] = target.loan_covenants.running.where(kind: "figure").to_a
      raise Stop, "This loan has no covenant with a figure. Add one first, then read the document" if ctx[:kind] == "figures" && ctx[:covenants].empty?

      text = LoanDocumentPages.call(document) or raise Stop, UNREADABLE
      ctx[:pages] = text.pages
      report.json_fields["note"] = "The document is long, so only its first #{text.pages.size} pages were read." if text.cut
      "#{text.pages.size} #{'page'.pluralize(text.pages.size)} read"
    end
  end

  def find_covenants(ctx, target:, **)
    step_of(ctx, :find_covenants) do
      refusal = LoanAiLimit.refusal(ctx[:user], instead: "enter the figures yourself")
      raise Stop, refusal if refusal

      LoanAiLimit.count!(ctx[:user])
      ctx[:reply] = LoanCovenantReader.call(ctx[:agent], target, kind: ctx[:kind], pages: ctx[:pages], covenants: ctx[:covenants])
      "The document was read"
    rescue LoanAgentAi::Failed
      # X-GE
      raise Stop, UNREADABLE
    end
  end

  def check_sources(ctx, **)
    saved = step_of(ctx, :check_sources) do |report|
      found = LoanCovenantProposals.call(ctx[:reply].slice(*lists(ctx[:kind])), pages: ctx[:pages], covenants: ctx[:covenants])
      report.json_fields.merge!("proposals" => found.rows, "left_out" => found.left_out, "no_figure" => found.no_figure)
      "#{found.rows.size} proposed, #{found.left_out + found.no_figure} left out"
    end
    finish(ctx[:support_agent_report], "ready") if saved
    saved
  end

  # Only what was asked for, whatever the reply holds (X-GA)
  def lists(kind) = kind == "agreement" ? %w[covenants clauses] : %w[results parts]
end
