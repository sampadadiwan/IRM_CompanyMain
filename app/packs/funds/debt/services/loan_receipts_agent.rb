# ⑨ The Loan Receipts agent: reads a bank statement for one fund and proposes which payment each amount settles. Code
# reads and matches; the AI is asked only about texts with no borrower's name in them. It saves nothing: the rows a person
# ticks go to the ordinary Upload receipts check.
# Worked examples H-GA, H-GB, E-GA–E-GC, X-GC, X-GE — openspec/changes/debt-fund-management/phase9-agents.md#42-loan-receipts-loanreceiptsagent-one-fund-per-run
class LoanReceiptsAgent < LoanAgentService
  DESCRIPTION = "Reads a bank statement and proposes which loan payment each amount settles. A person checks and saves them.".freeze

  LONG_DESCRIPTION = <<~DESC.freeze
    Reads a bank statement (.xlsx or .csv) for one fund and proposes the receipts in it.

    • Read — takes only the rows where money came in
    • Leave out — marks what is already recorded, by bank reference, or by date, amount and borrower
    • Match — finds the borrower's name in the bank's text, then the payment the amount settles
    • Ask AI — only for texts with no borrower's name. It gets those texts and the borrowers' names, never an amount
    • Propose — Matched, Part payment, More than is due, Check this, or Not a loan

    It works from a fund's Loans, Dues, Read bank statement. A person ticks rows and saves them in the ordinary Upload
    receipts check. The agent records nothing itself.
  DESC

  STEP_LABELS = { read_statement: "Read statement", match_payments: "Match payments", ask_about_rest: "Ask AI about the rest", save_proposals: "Save proposals" }.freeze

  def self.run_now_note = "This agent works from a statement. Open a fund's Loans, choose Dues, then Read bank statement."

  step :read_statement
  step :match_payments
  step :ask_about_rest
  step :save_proposals

  # Nothing to do when run from a schedule
  def targets(_entity_id) = []

  # A run cancelled before it began never read its file, so the file goes now
  def initialize_report_with_steps(ctx, model:, support_agent:, **)
    super
    SupportAgentReport.where(owner: model, support_agent:, status: :failed).order(id: :desc).limit(20).each { |report| forget_file(report) if report.cancelled? }
    ctx[:support_agent_report]
  end

  private

  def read_statement(ctx, target:, **)
    step_of(ctx, :read_statement) do |report|
      check_allowed(ctx, Loan.new(fund: target, entity_id: target.entity_id))
      ctx[:rows] = rows = read(report.json_fields["input"].to_h)
      "#{rows.size} #{'row'.pluralize(rows.size)} with money coming in"
    end
  ensure
    # Read or not
    forget_file(ctx[:support_agent_report]) if ctx[:support_agent_report]
  end

  def read(input)
    Shrine.uploaded_file(input["file"]).download { |copy| LoanStatementReader.call(copy.path, extension: input["extension"], day_first: day_first?) }
  rescue LoanStatementReader::Unreadable => e
    raise Stop, e.message
  end

  # 03/04 is 3 April where the app writes days first
  def day_first? = I18n.t("date.formats.default").then { |format| format.index("%d") < format.index("%m") }

  # The file is needed once; the report keeps its name
  def forget_file(report)
    input = report.json_fields["input"].to_h
    return if input["file"].blank?

    Shrine.uploaded_file(input["file"]).delete
    report.update!(json_fields: report.json_fields.merge("input" => input.except("file")))
  rescue StandardError => e
    Rails.logger.warn("[LoanReceiptsAgent] statement of report #{report.id} not deleted: #{e.class}")
  end

  def match_payments(ctx, target:, rows: [], **)
    step_of(ctx, :match_payments) do
      loans = LoanPolicy::Scope.new(ctx[:user], Loan).resolve.where(fund_id: target.id)
      ctx[:matcher] = LoanStatementRecords.matcher(loans, currency: target.currency)
      ctx[:unnamed] = ctx[:matcher].unnamed(rows)
      "#{rows.size - ctx[:unnamed].size} matched by name or already recorded"
    end
  end

  # X-GE: when the AI can't be asked or doesn't answer, those rows become Check this and the rest stand
  def ask_about_rest(ctx, target:, **)
    step_of(ctx, :ask_about_rest) do |report|
      ctx[:picked] = {}
      matcher = ctx[:matcher]
      next "Nothing left to ask about" if ctx[:unnamed].empty? || matcher.borrowers.empty?

      refusal = LoanAiLimit.refusal(ctx[:user], instead: "look at the rows marked Check this")
      if refusal
        report.json_fields["note"] = "#{refusal}."
        next "The AI limit is reached"
      end

      LoanAiLimit.count!(ctx[:user])
      ctx[:picked] = LoanNarrationReader.call(ctx[:agent], target, rows: ctx[:unnamed], borrowers: matcher.borrowers)
      "#{ctx[:unnamed].size} asked about"
    rescue LoanAgentAi::Failed
      report.json_fields["note"] = "The AI didn't answer, so rows without a borrower's name are marked Check this."
      "The AI didn't answer"
    end
  end

  def save_proposals(ctx, rows: [], **)
    saved = step_of(ctx, :save_proposals) do |report|
      proposals = ctx[:matcher].call(rows, picked: ctx[:picked]).map { |proposal| packed(proposal) }
      report.json_fields["proposals"] = proposals
      usable = proposals.count { |p| p["status"].in?(LoanStatementMatcher::USABLE) }
      "#{usable} proposed, #{proposals.size - usable} left for a person"
    end
    finish(ctx[:support_agent_report], "ready") if saved
    saved
  end

  def packed(proposal)
    row = proposal.row
    { "row" => row.number, "on" => row.on.iso8601, "cents" => row.cents, "narration" => row.narration, "reference" => row.reference, "status" => proposal.status,
      "loan_id" => proposal.loan&.id, "borrower" => proposal.loan&.borrower, "loan" => proposal.loan&.name, "reason" => proposal.reason, "names" => proposal.names, "by_ai" => proposal.by_ai,
      "pays" => proposal.pays.map { |p| { "due_on" => p[:due_on].iso8601, "cents" => p[:cents].to_i, "left" => p[:left].to_i } }, "left" => proposal.left.to_i, "over" => proposal.over.to_i }.compact
  end
end
