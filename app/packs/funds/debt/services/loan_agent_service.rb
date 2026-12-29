# ⑨ What Loan Receipts, Loan Covenants and Loan Review share: when each is on, one report for each run, and steps that end
# in a plain sentence when something goes wrong. An agent only proposes: a person saves, on the ordinary form.
# Worked examples X-GC, X-GE — openspec/changes/debt-fund-management/phase9-agents.md#7-worked-examples
class LoanAgentService < SupportAgentService
  # Loan Setup has rules of its own (LoanTermsDraftPolicy)
  TYPES = %w[LoanReceiptsAgent LoanCovenantsAgent LoanReviewAgent].freeze

  # Ends a run with a sentence for the person who asked
  class Stop < StandardError; end

  FAILED = "Something went wrong. Nothing was changed. Try again".freeze

  class << self
    # The firm's row for this agent, while everything that must be on is on: the firm's licence, debt funds on the firm and
    # the fund, and the agent's own switch (X-GC). The licence is asked first, so a firm without the agent costs no query
    def record_for(fund)
      return if fund.nil? || !fund.entity.support_agents.set?(SupportAgentsSetupService.flag_for(name)) || !LoanPolicy.enabled?(fund)

      SupportAgent.enabled.find_by(entity_id: fund.entity_id, agent_type: name)
    end

    # Starts a run a person asked for. The report exists at once, so there is a page to go to, and carries what to read
    # @param owner [Fund, Loan]
    # @return [SupportAgentReport]
    def start(agent, owner:, user:, input:)
      report = SupportAgentReport.create!(owner:, support_agent: agent, status: :pending, json_fields: new.first_fields(user.id).merge("queued" => true, "input" => input, "asked_by" => user.full_name, "locale" => I18n.locale.to_s))
      # The wait lets the page subscribe before the first step is told
      SupportAgentJob.set(wait: 2.seconds).perform_later(support_agent_id: agent.id, target_id: owner.id, target_type: owner.class.name, user_id: user.id, with_steps: true, execution_mode: :single_company_with_steps)
      report
    end

    def stream(report) = "loan_agent_report_#{report.id}"
  end

  def first_fields(user_id)
    steps = self.class.step_definitions.map { |s| { "step" => s[:step], "id" => s[:id], "label" => s[:label], "short_label" => s[:short_label], "status" => "pending" } }
    { "steps" => steps, "final_status" => "running", "triggered_by" => user_id ? "manual" : "scheduled", "triggered_by_user_id" => user_id, "run_at" => Time.current.iso8601 }
  end

  # Takes the oldest run this person is waiting for. None (it was cancelled, or nobody gave anything to read): nil, and
  # the run ends without doing anything
  def initialize_report_with_steps(ctx, model:, support_agent:, user_id: nil, **)
    waiting = SupportAgentReport.where(owner: model, support_agent:, status: :pending).order(:id).select { |r| r.json_fields["queued"] && r.json_fields["triggered_by_user_id"] == user_id }
    # Under its lock, as two workers may look at once
    ctx[:support_agent_report] = waiting.find { |report| claim(report) }
  end

  private

  def claim(report)
    report.with_lock do
      next false unless report.json_fields["queued"] && report.pending?

      report.update!(json_fields: report.json_fields.except("queued"))
      true
    end
  end

  # One step: shown as running, then done with what the block says, or failed with a sentence. Step notes hold counts
  # only, never a name, a narration or a quote, as anyone who can see the agent can read them
  def step_of(ctx, id)
    report = ctx[:support_agent_report]
    return false if report.nil?

    mark_step_running(report, id)
    # Dates read and written as the person who asked sees them
    message = I18n.with_locale(report.json_fields["locale"] || I18n.default_locale) { yield(report) }
    mark_step_success(report, id, message:)
    true
  rescue Cancelled
    raise
  rescue Stop => e
    fail_run(report, id, e.message)
  rescue StandardError => e
    ErrorReport.notify(e, source: self.class.name, support_agent_report_id: report&.id)
    fail_run(report, id, FAILED)
  end

  def fail_run(report, id, message)
    report.json_fields["problem"] = message
    mark_step_failed(report, id, message:)
    finish(report, "failed", failed_step: id.to_s)
    false
  end

  # Open pages of this report load it again, each with its own reader's access
  def finish(report, status, failed_step: nil)
    finalize_report(report, status:, failed_step:)
    Turbo::StreamsChannel.broadcast_refresh_to(self.class.stream(report))
  rescue StandardError => e
    Rails.logger.warn("[#{self.class.name}] refresh failed: #{e.class}")
  end

  # The job reloads everything by id, so what the page checked is checked again here
  # @param loan [Loan] the loan, or a blank one of the fund
  def check_allowed(ctx, loan)
    ctx[:agent] = self.class.record_for(loan.fund)
    ctx[:user] = User.find_by(id: ctx[:user_id])
    raise Stop, "This agent is switched off" if ctx[:agent].nil?
    raise Stop, "You can no longer change this fund's loans" unless ctx[:user] && LoanPolicy.new(ctx[:user], loan).record?
  end
end
