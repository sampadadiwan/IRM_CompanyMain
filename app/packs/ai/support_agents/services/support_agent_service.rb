# frozen_string_literal: true

# Base class for all support agent services using the Trailblazer step pipeline.
# Provides step broadcasting, report management, batch progress broadcasting,
# and a shared batch runner for agents with process_batch.
#
# @see SupportAgent
# @see SupportAgentJob
class SupportAgentService < Trailblazer::Operation
  # Class-level step labels that can be overridden by subclasses
  STEP_LABELS = {}.freeze

  # Raised from a step update when the user cancelled the run (support_agents#cancel). The jobs
  # rescue it to stop the run quietly: no error toast, no retry, no failure email.
  class Cancelled < StandardError; end

  # Returns step definitions introspected from the Trailblazer operation
  def self.step_definitions
    nodes = Trailblazer::Activity::Introspect.Nodes(self)
    steps = nodes.values
                 .map(&:id)
                 .reject { |id| id.to_s.start_with?("Start.", "End.") }

    steps.map.with_index(1) do |step_id, index|
      {
        step: index,
        id: step_id.to_s,
        label: step_label(step_id),
        short_label: short_label(step_id)
      }
    end
  end

  def self.step_label(step_id)
    const_get(:STEP_LABELS)[step_id.to_sym] || step_id.to_s.humanize
  rescue NameError
    step_id.to_s.humanize
  end

  def self.short_label(step_id)
    step_label(step_id).truncate(12, omission: '')
  end

  # Configuration health check shown on the agent show page before any run.
  # Subclasses that depend on specific setup (e.g. PortfolioScoringAgent's
  # sector skill files) override this to return human-readable problem strings.
  # The default is "no issues" so agents without special setup render no banner
  # and are completely unaffected.
  #
  # @param _support_agent [SupportAgent] the agent record to inspect
  # @return [Array<String>] human-readable configuration problems (empty = healthy)
  def self.config_issues(_support_agent)
    []
  end

  # For an agent that works from its own page and has nothing to run: where to find it, shown in place of Run Now.
  # nil (every agent but those that override it) keeps the button.
  def self.run_now_note = nil

  # Class-level mirror of the instance enabled? check (which fails CLOSED —
  # a missing/blank json_fields key disables the step). Used by config_issues
  # overrides so their warnings agree with actual runtime behaviour.
  def self.toggle_on?(support_agent, key)
    %w[true 1 enabled yes].include?((support_agent.json_fields || {})[key].to_s.downcase)
  end

  # Flags toggle keys the agent reads via enabled?() that were never set —
  # since enabled? fails closed, a missing key silently skips the step, which
  # users routinely mistake for the agent being broken. An explicit "No" is a
  # deliberate choice and is NOT flagged.
  #
  # @param toggles [Hash{String => String}] json_fields key => human description of the step it gates
  # @return [Array<String>]
  def self.missing_toggle_issues(support_agent, toggles)
    fields = support_agent.json_fields || {}
    toggles.filter_map do |key, feature|
      next if fields[key].to_s.strip.present?

      "'#{key}' is not set, so #{feature} is silently skipped. Set it to Yes or No on the agent edit page."
    end
  end

  # Ids of the records this agent's run left blocked: its reports saved since the run started whose
  # final_status is "blocked". For batch runs, which report per-target successes but no outcome.
  # One query over the reports the run itself saved (one per target), so it stays small.
  #
  # @param support_agent [SupportAgent]
  # @param since [Time] when the run started
  # @param owner_ids [Array<Integer>] the targets the run processed
  # @return [Array<Integer>]
  def self.blocked_owner_ids(support_agent:, since:, owner_ids:)
    return [] if owner_ids.blank?

    SupportAgentReport.where(support_agent_id: support_agent.id, owner_id: owner_ids, updated_at: since..)
                      .pluck(:owner_id, :json_fields)
                      .select { |_id, fields| (fields.is_a?(String) ? JSON.parse(fields) : fields.to_h)["final_status"] == "blocked" }
                      .map(&:first).uniq
  end

  # What a finished run means for one target, for history counts and the run toast:
  #   :needs_attention — the run saved a "blocked" report for the target (it found something to fix)
  #   :skipped         — the pipeline stopped early without such a report (agent disabled, KYC not
  #                      yet completed, not a portfolio company, a step that gave up…)
  #   :clean           — anything else
  # A stopped pipeline alone is not "needs attention": several agents return false from their
  # first step on purpose, to skip a target they don't apply to.
  #
  # @param result [Trailblazer::Operation::Result, nil] what the agent's call/wtf? returned
  # @param support_agent [SupportAgent]
  # @param target [ApplicationRecord] the record the agent ran on
  # @param since [Time] when this run started (reports saved before it belong to earlier runs)
  # @return [Symbol]
  def self.run_outcome(result, support_agent:, target:, since:)
    # The newest report this run saved for the target, if it saved one
    report = SupportAgentReport.where(owner: target, support_agent_id: support_agent.id, updated_at: since..)
                               .order(updated_at: :desc).first
    return :needs_attention if report&.final_status == "blocked"
    return :skipped if result.respond_to?(:failure?) && result.failure?

    :clean
  end

  def initialize_agent(ctx, **)
    @support_agent = SupportAgent.find(ctx[:support_agent_id])
    ctx[:support_agent] = @support_agent
    # The target (e.g. the KYC) owns the run's LLM usage, so its cost can be totalled per record
    ctx[:llm] = LlmService.ruby_llm_chat(entity: @support_agent.entity, model: @support_agent.effective_model, owner: ctx[:target])
  end

  # Verifies all required documents (from form fields and support_agent config)
  # are uploaded by the investor.
  #
  # Returns true in all branches so Trailblazer continues to the next step.
  def check_document_presence(ctx, model:, support_agent:, **)
    if enabled?("validate_documents")
      if model.present?
        Rails.logger.debug { "[#{self.class.name}] Starting document presence check for InvestorKyc ID=#{model.id}" }
        # List of required documents from form and support agent json fields
        check_all_docs = ctx[:check_all_docs].present?
        required_docs = if check_all_docs
                          model.form_custom_fields.where(field_type: "File").map(&:label)
                        else
                          model.required_fields_for(field_type: "File").map(&:label)
                        end
        required_docs += support_agent.json_fields["required_docs"].to_s.split(",").map(&:strip)
        required_docs.uniq!

        Rails.logger.debug { "Required documents: #{required_docs.inspect}" }

        uploaded_docs = model.documents.pluck(:name).uniq

        required_docs.each do |name|
          unless uploaded_docs.include?(name)
            ctx[:issues][:document_issues] << { type: :missing, message: name, severity: :blocking, step: :document_presence }
            Rails.logger.debug { "[#{self.class.name}] Missing document detected: #{name}" }
          end
        end
        ctx[:issues][:document_issues] << { type: :info, message: "All required documents are uploaded", severity: :success, step: :document_presence } if ctx[:issues][:document_issues].empty?
        Rails.logger.debug { "[#{self.class.name}] Document presence check completed. Issues found: #{ctx[:issues][:document_issues].count}" }
      else
        ctx[:issues][:document_issues] << { type: :missing, message: "No record found for document check", severity: :blocking, step: :document_presence }
        Rails.logger.warn { "[#{self.class.name}] No model provided for document presence check." }
      end
    else
      Rails.logger.debug { "[#{self.class.name}] Document validation is disabled, skipping check." }
    end
    # Explicit true: Trailblazer treats any falsy step return as failure and
    # short-circuits the remaining pipeline. Missing issues are recorded above;
    # the step itself should always succeed so subsequent steps still run.
    true
  end

  # Generates per-investor/fund reports summarizing issues and state.
  # Stores report as persisted SupportAgentReport record.
  def generate_progress_reports(ctx, model:, support_agent:, **)
    Rails.logger.debug { "[#{self.class.name}] Generating progress report for InvestorKyc ID=#{model.id} for #{support_agent.id}" }

    report = SupportAgentReport.find_or_initialize_by(owner: model, support_agent: support_agent)

    # WE need to cleanup issues where the message is nil or empty
    ctx[:issues].each_value do |issues|
      issues.reject! { |issue| issue[:message].blank? }
    end

    # Preserve existing metadata (triggered_by, triggered_by_user_id, run_at, etc.) by merging instead of replacing.
    # Stringify ctx[:issues] keys so json_fields stays consistent with string-keyed DB round-trips.
    # Without this, symbol keys (e.g. :aml_report) merged in-memory would differ from the string
    # keys ("aml_report") used by callers that read json_fields after a DB reload.
    has_blocking = ctx[:issues].values.flatten.any? { |issue| issue[:severity] == :blocking }
    report.json_fields = (report.json_fields || {}).merge(ctx[:issues].transform_keys(&:to_s)).merge(
      "final_status" => has_blocking ? "blocked" : "ready",
      "completed_at" => Time.current.iso8601
    )
    # MySQL doesn't auto-detect JSON field changes, must explicitly mark as changed
    report.json_fields_will_change!
    report.status = has_blocking ? SupportAgentReport.statuses[:failed] : SupportAgentReport.statuses[:completed]
    report.save
    report.mark_as_latest!

    ctx[:support_agent_report] = report
    Rails.logger.debug { "[#{self.class.name}] Report generated and saved (Report ID=#{report.id})" }
    report.valid?
  end

  def enabled?(field)
    # to_s guards against non-string JSON values (true, 1) which would
    # otherwise raise NoMethodError on downcase — keeps this in lockstep
    # with the class-level toggle_on? used by config health checks
    %w[true 1 enabled yes].include? @support_agent.json_fields[field].to_s.downcase
  end

  # Initializes a SupportAgentReport with step definitions
  # The row a run's live step progress is written to (the run modal's controller and the job both ask). By default an
  # agent's first report row for the record; an agent that keeps its results rows overrides it (plaid-bank-feed E30).
  def progress_report_for(model, support_agent)
    SupportAgentReport.find_or_initialize_by(owner: model, support_agent: support_agent)
  end

  def initialize_report_with_steps(ctx, model:, support_agent:, user_id: nil, **)
    report = progress_report_for(model, support_agent)

    steps = self.class.step_definitions.map do |step_def|
      {
        "step" => step_def[:step],
        "id" => step_def[:id],
        "label" => step_def[:label],
        "short_label" => step_def[:short_label],
        "status" => "pending"
      }
    end

    report.json_fields = {
      "steps" => steps,
      "final_status" => "running",
      "triggered_by" => user_id.present? ? "manual" : "scheduled",
      "triggered_by_user_id" => user_id,
      "run_at" => Time.current.iso8601
    }
    report.status = :pending
    report.save!
    report.mark_as_latest!

    ctx[:support_agent_report] = report
    report
  end

  # Broadcasts a step update via Turbo Streams
  def broadcast_step(report, step_id, status:, message: nil, count: nil, failed_records: nil)
    # Stop here if the user cancelled. This runs before the save below, which would otherwise
    # write this job's older copy of the report over the cancellation.
    raise Cancelled, "Cancelled by user" if cancelled?(report)

    step_data = report.json_fields["steps"]&.find { |s| s["id"] == step_id.to_s }
    return unless step_data

    step_data["started_at"] = Time.current.iso8601 if status.to_s == "running"
    step_data["status"] = status.to_s
    step_data["message"] = message if message
    step_data["count"] = count if count
    step_data["failed_records"] = failed_records if failed_records

    if status.to_s.in?(%w[success failed skipped])
      step_data["completed_at"] = Time.current.iso8601
      if step_data["started_at"].present?
        started = Time.zone.parse(step_data["started_at"])
        step_data["duration_ms"] = ((Time.current - started) * 1000).round
      end
    end

    report.save!

    begin
      Turbo::StreamsChannel.broadcast_replace_to(
        "support_agent_report_#{report.id}",
        target: "step_#{step_data['step']}",
        partial: "support_agents/step_circle",
        locals: { step: step_data }
      )

      Turbo::StreamsChannel.broadcast_replace_to(
        "support_agent_report_#{report.id}",
        target: "progress_bar_#{report.id}",
        partial: "support_agents/progress_bar",
        locals: { report: report }
      )
    rescue StandardError, ScriptError => e
      Rails.logger.warn { "[SupportAgentService] Broadcast failed: #{e.message}" }
    end
  end

  def mark_step_running(report, step_id)
    broadcast_step(report, step_id, status: :running)
  end

  def mark_step_success(report, step_id, message: nil, count: nil)
    broadcast_step(report, step_id, status: :success, message: message, count: count)
  end

  def mark_step_failed(report, step_id, message: nil, count: nil, failed_records: nil)
    broadcast_step(report, step_id, status: :failed, message: message, count: count, failed_records: failed_records)
  end

  def mark_step_skipped(report, step_id, message: nil)
    broadcast_step(report, step_id, status: :skipped, message: message)
  end

  def finalize_report(report, status:, failed_step: nil)
    # A cancellation that arrived after the last step stands: don't write this run's result over it
    return if cancelled?(report)

    report.json_fields["final_status"] = status.to_s
    report.json_fields["failed_step"] = failed_step if failed_step
    report.json_fields["completed_at"] = Time.current.iso8601

    if report.json_fields["run_at"].present?
      run_at = Time.zone.parse(report.json_fields["run_at"])
      report.json_fields["total_duration_ms"] = ((Time.current - run_at) * 1000).round
    end

    report.status = status.to_s == "ready" ? :completed : :failed
    report.save!

    begin
      Turbo::StreamsChannel.broadcast_replace_to(
        "support_agent_report_#{report.id}",
        target: "progress_panel_#{report.id}",
        partial: "support_agents/progress_panel",
        locals: { report: report, support_agent: report.support_agent, target: report.owner, collapsed: false }
      )
    rescue StandardError, ScriptError => e
      Rails.logger.warn { "[SupportAgentService] Broadcast failed: #{e.message}" }
    end
  end

  # True when the saved report carries a cancellation. Reads the stored value only, without
  # reloading: steps may hold unsaved changes on the in-memory report that a reload would discard.
  #
  # @param report [SupportAgentReport, nil]
  # @return [Boolean]
  def cancelled?(report)
    return false unless report&.persisted?

    stored = SupportAgentReport.where(id: report.id).pick(:json_fields)
    stored = JSON.parse(stored) if stored.is_a?(String)
    stored.is_a?(Hash) && stored["cancelled_at"].present?
  end

  # --- Batch progress broadcasting ---

  # Broadcasts per-target progress during a batch run.
  # The show page subscribes to "batch_progress_#{support_agent.id}"
  # and the partial replaces #batch_progress_panel.
  #
  # @param support_agent [SupportAgent] the agent running the batch
  # @param current [Integer] 1-based index of the current target
  # @param total [Integer] total number of targets
  # @param target_name [String] display name of the current target
  # @param user_id [Integer] the user who triggered the run
  # @param successes [Integer] count of successfully processed targets so far
  # @param errors [Integer] count of failed targets so far
  # @return [void]
  def self.broadcast_batch_progress(support_agent:, current:, total:, target_name:, user_id:, successes: 0, errors: 0)
    Turbo::StreamsChannel.broadcast_replace_to(
      "batch_progress_#{support_agent.id}",
      target: "batch_progress_panel",
      partial: "support_agents/batch_progress_panel",
      locals: {
        support_agent: support_agent,
        current: current,
        total: total,
        target_name: target_name,
        successes: successes,
        errors: errors,
        status: :running
      }
    )
  end

  # Broadcasts batch completion to update the progress panel
  # and trigger a reports tab reload via Stimulus.
  #
  # @param support_agent [SupportAgent] the agent that completed the batch
  # @param user_id [Integer] the user who triggered the run
  # @param successes [Integer] total successful targets
  # @param errors [Integer] total failed targets
  # @param total [Integer] total targets processed
  # @return [void]
  def self.broadcast_batch_complete(support_agent:, user_id:, successes:, errors:, total:)
    Turbo::StreamsChannel.broadcast_replace_to(
      "batch_progress_#{support_agent.id}",
      target: "batch_progress_panel",
      partial: "support_agents/batch_progress_panel",
      locals: {
        support_agent: support_agent,
        current: total,
        total: total,
        target_name: nil,
        successes: successes,
        errors: errors,
        status: :complete
      }
    )
  end

  # Shared batch runner for agents with process_batch.
  # Handles the loop, progress broadcasting, error collection, and summary notification.
  # Agent-specific post-batch work (e.g. chart jobs) is done via the after_batch block.
  #
  # @param support_agent_id [Integer]
  # @param targets [Array, ActiveRecord::Relation] records to process
  # @param user_id [Integer, nil]
  # @param entity_id [Integer]
  # @param execution_mode [Symbol] :adhoc_batch or :scheduled
  # @yield [successes] optional block called after all targets are processed (e.g. to enqueue chart jobs)
  # @yieldparam successes [Array<Hash>] array of {id:, name:} for successfully processed targets
  # @return [Hash] { successes: [...], errors: [...] }
  def self.run_batch(support_agent_id:, targets:, user_id:, entity_id:, execution_mode: :adhoc_batch)
    support_agent = SupportAgent.find(support_agent_id)
    targets_array = targets.to_a
    total = targets_array.size

    successes = []
    errors = []

    targets_array.each_with_index do |target, index|
      target_name = target.try(:investor_name) || target.try(:name) || "ID=#{target.id}"

      broadcast_batch_progress(
        support_agent: support_agent,
        current: index + 1,
        total: total,
        target_name: target_name,
        user_id: user_id,
        successes: successes.size,
        errors: errors.size
      )

      result = support_agent.agent.wtf?(
        support_agent_id: support_agent_id,
        target: target,
        user_id: user_id,
        entity_id: entity_id,
        batch_mode: true
      )

      if result.failure?
        Rails.logger.warn { "#{support_agent.agent_type}.run_batch pipeline failure for Target ID=#{target.id}" }
        errors << { target_id: target.id, target_name: target_name, error: "Pipeline failure (step returned false)" }
      else
        successes << { id: target.id, name: target_name }
      end
    rescue StandardError => e
      Rails.logger.error { "#{support_agent.agent_type}.run_batch error for Target ID=#{target.id}: #{e.message}" }
      Rails.logger.error { e.backtrace.join("\n") }
      errors << { target_id: target.id, target_name: target_name, error: e.message }
    end

    yield(successes) if block_given?

    broadcast_batch_complete(
      support_agent: support_agent,
      user_id: user_id,
      successes: successes.size,
      errors: errors.size,
      total: total
    )

    if execution_mode != :scheduled
      begin
        batch_target_type = targets_array.first.class.name if targets_array.any?
        SupportAgentJob.new.send(:send_batch_summary, support_agent, successes, errors, user_id, batch_target_type) if defined?(SupportAgentJob)
      rescue StandardError => e
        Rails.logger.error { "#{support_agent.agent_type}.run_batch: failed to send batch summary: #{e.message}" }
      end
    end

    { successes: successes, errors: errors }
  end
end
