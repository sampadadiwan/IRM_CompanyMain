# ⑨ The Loan Review agent: every Monday, one report for each lending fund with what is late, what is coming in and going
# out, income, covenants and loans about to end. Code works out every figure; the AI only writes a few sentences from
# them, shown when LoanSummaryCheck agrees. One email for each fund, and only when there is something to report.
# Worked examples H-GE, E-GE, E-GF, X-GC — openspec/changes/debt-fund-management/phase9-agents.md#44-loan-review-loanreviewagent-one-fund-per-run-mondays
class LoanReviewAgent < LoanAgentService
  DESCRIPTION = "Every Monday, sums up each lending fund: late payments, money coming in and going out, income, covenants and loans about to end.".freeze

  LONG_DESCRIPTION = <<~DESC.freeze
    Prepares one report for each fund that lends.

    • Collections — who is late, by how much, and a reminder you can copy
    • Money expected — payments in the next three months, against loans not lent yet and the fund's own repayments
    • Income — earned against received this quarter
    • Covenants — failed, close to the limit, or waiting for a result
    • Loans ending in 90 days

    Every figure comes from CapHive's own screens. AI writes a short summary from them, and it is left out if any number or name
    in it isn't in the figures. The people who get the loans summary get one email for each fund, only when there is something
    to report. It changes nothing, and never writes to a borrower. Switch the agent on here, and its weekly run on the Schedule tab.
  DESC

  STEP_LABELS = { gather_figures: "Gather figures", write_summary: "Write summary", send_review: "Save and email" }.freeze

  step :gather_figures
  step :write_summary
  step :send_review

  # The latest review of a fund, while the agent is on, or nil. For the link on the Loans overview
  def self.latest(fund)
    agent = record_for(fund)
    agent && SupportAgentReport.where(owner: fund, support_agent: agent, status: :completed).order(id: :desc).first
  end

  # The firm's funds that have loans, with loans still switched on
  def targets(entity_id)
    Fund.where(entity_id:, id: Loan.where(entity_id:).select(:fund_id)).includes(:entity, :evergreen_fund_setting).order(:id).select { |fund| self.class.record_for(fund) }
  end

  # One report for each fund, written again every week. Kept across runs: the day its email went out
  def initialize_report_with_steps(ctx, model:, support_agent:, user_id: nil, **)
    report = progress_report_for(model, support_agent)
    report.update!(status: :pending, json_fields: first_fields(user_id).merge(report.json_fields.to_h.slice("emailed_on")))
    report.mark_as_latest!
    ctx[:support_agent_report] = report
  end

  private

  def gather_figures(ctx, target:, **)
    # Run Now in a firm where no fund lends yet names the firm itself
    return step_of(ctx, :gather_figures) { raise Stop, "No fund of this firm has loans yet" } unless target.is_a?(Fund)

    # X-GC: switched off since it was asked for, or the schedule was left on. Nothing is written over
    ctx[:agent] = self.class.record_for(target) or return false
    ctx[:user] = reader(ctx, target) or return false
    ctx[:support_agent_report] ||= initialize_report_with_steps(ctx, model: target, support_agent: ctx[:agent], user_id: ctx[:user_id])
    step_of(ctx, :gather_figures) do |report|
      report.json_fields["asked_by"] = ctx[:user].full_name if ctx[:user_id]
      report.json_fields["figures"] = LoanReviewFigures.new(target, user: ctx[:user]).call
      "Figures are ready"
    end
  end

  # Whose access the figures are read with: the person who asked, or for a scheduled run someone who gets the email. Anyone
  # who can see the fund sees the same loans
  def reader(ctx, fund)
    ctx[:readers] = LoanSummaryReaders.of(fund)
    asked = User.find_by(id: ctx[:user_id]) if ctx[:user_id]
    user = ctx[:user_id] ? asked : ctx[:readers].first || User.where(entity_id: fund.entity_id, active: true).with_role(:company_admin).order(:id).first
    user if user && LoanPolicy.new(user, Loan.new(fund:, entity_id: fund.entity_id)).show?
  end

  # The figures stand whatever happens here
  def write_summary(ctx, target:, **)
    step_of(ctx, :write_summary) do |report|
      figures = report.json_fields["figures"]
      next "Nothing to sum up" unless LoanReviewFigures.news?(figures)
      # A scheduled run has nobody to count it for (LoanAiLimit)
      next "The AI limit is reached" if ctx[:user_id] && LoanAiLimit.refusal(ctx[:user])

      LoanAiLimit.count!(ctx[:user]) if ctx[:user_id]
      facts = LoanReviewFacts.call(figures, target)
      summary = LoanReviewWriter.call(ctx[:agent], target, facts)
      # E-GE
      next "The summary didn't match the figures, so it was left out" unless LoanSummaryCheck.ok?(summary, facts)

      report.json_fields["summary"] = summary
      "Written from the figures"
    rescue LoanAgentAi::Failed
      "The AI didn't answer, so there is no summary"
    end
  end

  def send_review(ctx, target:, **)
    report = ctx[:support_agent_report]
    done = step_of(ctx, :send_review) { emails?(ctx, report) ? "Email sent to #{ctx[:readers].size}" : "No email" }
    return false unless done

    finish(report, "ready")
    # After the report is complete, as the email reads it
    LoanReviewNotifier.announce(target, report, ctx[:readers]) if report.json_fields["emailed_on"] == today && ctx[:sending]
    true
  end

  # Monday's run only: whoever runs it by hand is looking at the page. E-GF: nothing to report, no email. Once a day, even
  # when the run is tried again
  def emails?(ctx, report)
    return false if ctx[:user_id] || ctx[:readers].empty? || report.json_fields["emailed_on"] == today || !LoanReviewFigures.news?(report.json_fields["figures"])

    report.json_fields["emailed_on"] = today
    ctx[:sending] = true
  end

  # A review that can't be made counts as a failed run, so the schedule tries again and tells whoever it is set to tell
  def fail_run(report, id, message)
    super
    raise Stop, message
  end

  def today = Time.zone.today.iso8601
end
