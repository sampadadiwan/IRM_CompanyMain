# Background job for executing support agent tasks.
#
# Handles both batch processing of all enabled agents and single agent execution
# with optional step-by-step progress tracking.
#
# @example Run a single agent with steps
#   SupportAgentJob.perform_later(support_agent_id: 1, target_id: 5, target_type: "CapitalCall", user_id: 10, with_steps: true)
#
# @example Run all enabled agents
#   SupportAgentJob.perform_later
#
# @see SupportAgent
# @see SupportAgentService
class SupportAgentJob < ApplicationJob
  queue_as :default

  # Executes the support agent job.
  #
  # When called without support_agent_id, enqueues jobs for all enabled agents.
  # When called with support_agent_id, executes that agent against specified or all targets.
  #
  # @param support_agent_id [Integer, nil] the ID of the support agent to run
  # @param target_id [Integer, nil] the ID of the specific target to process
  # @param target_type [String, nil] the class name of the target model
  # @param user_id [Integer, nil] the ID of the user who triggered the job
  # @param with_steps [Boolean] whether to track step-by-step progress
  # @param batch_ids [Array<Integer>, nil] array of IDs for batch processing
  # @param batch_ids_type [String, nil] the type of IDs provided for batch processing (must match agent's target type)
  # @return [void]
  # Executes the support agent job.
  #
  # EXECUTION MODES for PortfolioCompanyAgent:
  # 1. :adhoc_batch (default)
  #    - Multiple companies run sequentially without step UI
  #    - Called from portfolio_agent_run.html.erb (adhoc button)
  #    - Shows batch summary notification on completion
  #    - Enqueues single AgentChartJob for generated reports
  #
  # 2. :single_company_with_steps
  #    - Single company with step-by-step progress UI
  #    - Called from investor show page (Run Agent button)
  #    - Shows progress panel with real-time step updates
  #    - Broadcasts step completions via Turbo Stream
  #
  # 3. :scheduled (planned)
  #    - Multiple companies run silently (no UI)
  #    - Called by AgentScheduleJob (cron)
  #    - Shows "Charts generated" notification (not chat UI)
  #
  # When called without support_agent_id, enqueues jobs for all enabled agents.
  # When called with support_agent_id, executes that agent against specified or all targets.
  #
  # @param support_agent_id [Integer, nil] the ID of the support agent to run
  # @param target_id [Integer, nil] the ID of the specific target to process
  # @param target_type [String, nil] the class name of the target model
  # @param user_id [Integer, nil] the ID of the user who triggered the job
  # @param with_steps [Boolean] whether to track step-by-step progress (ignored for batch runs)
  # @param batch_ids [Array<Integer>, nil] array of IDs for batch processing
  # @param batch_ids_type [String, nil] the type of IDs provided for batch processing (must match agent's target type)
  # @param execution_mode [Symbol, nil] mode of execution (:adhoc_batch, :single_company_with_steps, :scheduled)
  # @param estimated_closing_date [String, nil] YYYY-MM-DD closing date for due-date calculation (CP/CS agent individual runs)
  # @return [void]
  def perform(support_agent_id: nil, target_id: nil, target_type: nil, user_id: nil, with_steps: false, batch_ids: nil, batch_ids_type: nil, execution_mode: :adhoc_batch, rta_pdf_document_id: nil, bank_statement_document_id: nil, estimated_closing_date: nil, bank_feed: false)
    # plaid-bank-feed D6 — bank_feed: the remittance reconciliation reads the fund's bank feed deposits instead of a file
    if support_agent_id.nil?
      support_agents = SupportAgent.enabled
      support_agents.each do |agent|
        SupportAgentJob.perform_later(support_agent_id: agent.id)
      end
    else
      support_agent = SupportAgent.find(support_agent_id)
      user = User.find(user_id) if user_id.present?
      entity = support_agent.entity

      # Create an execution log to track this run
      execution_log = AgentExecutionLog.create!(
        support_agent: support_agent,
        entity: entity,
        triggered_by: user,
        trigger_type: user_id.present? ? :manual : :scheduled,
        status: :queued,
        attempt_number: 1
      )

      begin
        execution_log.mark_running!

        # Get targets - either specific one or all from the agent
        if batch_ids.present? && batch_ids_type.present?
          # Batch processing: validate and fetch targets securely
          targets = fetch_batch_targets(support_agent, batch_ids, batch_ids_type)
          if targets.empty?
            execution_log.mark_failed!("No valid targets found for batch")
            return
          end
          # If the agent class supports a batch entrypoint, delegate the whole batch to it.
          agent_class = support_agent.agent
          if agent_class.respond_to?(:process_batch)
            # Reports saved from here on belong to this run (see SupportAgentService.blocked_owner_ids)
            batch_started_at = 1.second.ago
            # For batch runs, never use with_steps (batch runs always skip step UI)
            batch_result = agent_class.process_batch(
              support_agent_id: support_agent.id,
              targets: targets,
              user_id: user_id,
              entity_id: support_agent.entity_id,
              with_steps: false,
              execution_mode: execution_mode
            )
            # process_batch returns { successes: [...], errors: [...] } or nil (agent
            # skipped the run, e.g. outside its active window). Record the summary with
            # the same keys the scheduled path (AgentRunnerJob) uses — the execution
            # history tab reads "processed"/"failed", so any other keys render as 0.
            batch_result = {} unless batch_result.is_a?(Hash)
            batch_errors = Array(batch_result[:errors])
            batch_processed = Array(batch_result[:successes]).size
            # build_summary is the shared canonical shape (see AgentExecutionLog) —
            # it also persists capped per-target error details for failure emails
            # Of the processed records, those the run left blocked ("need attention" in the history)
            batch_blocked = SupportAgentService.blocked_owner_ids(
              support_agent: support_agent, since: batch_started_at,
              owner_ids: Array(batch_result[:successes]).pluck(:id)
            )
            execution_log.mark_completed!(
              AgentExecutionLog.build_summary(total: targets.size, processed: batch_processed, errors: batch_errors,
                                              needs_attention: batch_blocked.size).merge(batch: true)
            )
            # Email the failure details — the in-app toast is transient and manual
            # runs have no schedule-based notifications.
            notify_batch_errors(execution_log, batch_processed) if batch_errors.any?
            return
          end
        elsif target_id.present? && target_type.present?
          # N8-2 — the named record must be a RUN_TARGET_TYPES model (N8-X) in the agent's own firm.
          # Checked here as well as in the controller, since the job is also enqueued from other code
          # paths: nothing runs, and no report or document is created, for another tenant's record.
          named_target = run_target_in_agent_firm(support_agent, target_type, target_id)
          unless named_target
            execution_log.mark_failed!("Target #{target_type.to_s.truncate(50)} ID=#{target_id} is not a record of this firm")
            return
          end

          targets = if target_type == "Entity" && execution_mode == :single_company_with_steps
                      resolve_step_ui_target(support_agent, target_id)

                    elsif target_type == "Entity"
                      # Scheduled/batch runs expand to individual sub-targets (e.g. Funds)
                      support_agent.agent.new.targets(target_id)
                    else
                      # The exact record (N8-H)
                      [named_target]
                    end
        else
          # No target specified: run for all targets from agent's entity
          targets = support_agent.agent.new.targets(support_agent.entity_id)
          targets = targets.where(id: target_id) if target_id.present?
        end

        errors = []
        successes = []
        # Set when the user cancels the run from its progress panel
        cancelled = false
        # Of the processed targets: how many the run left blocked, and how many it skipped
        needs_attention_count = 0
        skipped_count = 0
        # A batch run is when multiple targets are processed in one job
        is_batch_run = targets.many?

        targets.each_with_index do |target, index|
          target_name = target.try(:investor_name) || target.try(:name) || "ID=#{target.id}"

          # Broadcast batch progress for multi-target runs without step UI
          if is_batch_run
            SupportAgentService.broadcast_batch_progress(
              support_agent: support_agent,
              current: index + 1,
              total: targets.size,
              target_name: target_name,
              user_id: user_id,
              successes: successes.size,
              errors: errors.size
            )
          end

          # Determine if this target should run with step UI
          # Only single_company_with_steps mode uses with_steps for individual targets
          target_with_steps = (execution_mode == :single_company_with_steps) && with_steps

          # Reports saved from here on belong to this run (see SupportAgentService.run_outcome)
          run_started_at = 1.second.ago

          if target_with_steps
            # Initialize report with steps and pass to agent
            agent_instance = support_agent.agent.new
            report = agent_instance.initialize_report_with_steps({}, model: target, support_agent: support_agent, user_id: user_id)
            result = support_agent.agent.call(support_agent_id: support_agent_id, target: target, user_id: user_id, entity_id: support_agent.entity_id, support_agent_report: report, rta_pdf_document_id: rta_pdf_document_id, bank_statement_document_id: bank_statement_document_id, estimated_closing_date: estimated_closing_date, **feed_args(bank_feed))
          else
            result = support_agent.agent.wtf?(support_agent_id: support_agent_id, target: target, user_id: user_id, entity_id: support_agent.entity_id, rta_pdf_document_id: rta_pdf_document_id, bank_statement_document_id: bank_statement_document_id, estimated_closing_date: estimated_closing_date, **feed_args(bank_feed))
          end

          # Did the run find something to fix, stop early, or finish clean? (counts only — a target
          # that ran without raising is still "processed", as before)
          outcome = SupportAgentService.run_outcome(result, support_agent: support_agent, target: target, since: run_started_at)
          needs_attention_count += 1 if outcome == :needs_attention
          skipped_count += 1 if outcome == :skipped

          # Track successes for the batch summary AND the execution log — single
          # runs must count too, or their log summary records "0 processed".
          successes << { id: target.id, name: target_name, type: target.class.name }
          unless is_batch_run
            # Send individual notification for non-batch or non-PortfolioCompanyAgent. Named for
            # people (agent name, record name), and honest about a run that found problems.
            safe_name = ERB::Util.html_escape(target_name)
            agent_name = ERB::Util.html_escape(support_agent.name)
            message, level = case outcome
                             when :needs_attention then ["#{agent_name}: #{safe_name} needs attention", "warning"]
                             when :skipped then ["#{agent_name} stopped early for #{safe_name} — nothing was checked. See the agent's Execution History.", "info"]
                             else ["#{agent_name} finished for #{safe_name}", "success"]
                             end

            # Add link to view reports if this is a PortfolioCompanyAgent
            if support_agent.agent_type == "PortfolioCompanyAgent" && target.is_a?(Investor)
              # Get the support agent show page URL with the Portfolio Reports tab
              reports_url = Rails.application.routes.url_helpers.support_agent_path(
                support_agent,
                owner_id: target.id,
                owner_type: "Investor"
              )
              message += " - <a href='#{reports_url}' class='text-decoration-underline'>View Report</a>"
            end

            # For non-batch runs send immediate notifications
            send_notification(message, user_id, level)
          end
                rescue SupportAgentService::Cancelled
                  # The user cancelled from the progress panel: stop the whole run here. Not an
                  # error — no toast, no error entry; the report already says "Cancelled".
                  cancelled = true
                  break
                rescue StandardError => e
                  error_msg = "#{support_agent.agent_type} error processing Target ID=#{target.id}: #{e.message}"
                  Rails.logger.error { error_msg }
                  Rails.logger.error { e.backtrace.join("\n") }
                  # What the user sees: the agent and record by name, not class names and ids
                  user_error_msg = "#{ERB::Util.html_escape(support_agent.name)} could not finish for " \
                                   "#{ERB::Util.html_escape(target_name)}: #{ERB::Util.html_escape(e.message.truncate(150))}"

                  error_detail = {
                    support_agent: support_agent.agent_type,
                    target_id: target.id,
                    target_name: target.try(:investor_name) || target.try(:name) || "ID=#{target.id}",
                    error: e.message
                  }
                  errors << error_detail

                  # For batch runs, collect errors; for single runs, send immediate notification
                  send_notification(user_error_msg, user_id, "danger") unless is_batch_run

                  # Mark the report as failed so it can be re-run
                  if target_with_steps && report.present?
                    report.json_fields["final_status"] = "error"
                    report.json_fields["error_message"] = e.message
                    report.json_fields["completed_at"] = Time.current.iso8601
                    report.status = :failed
                    report.save!
                  end
        end
        # A cancelled run ends here: history shows it as stopped by the user, nothing else is sent
        if cancelled
          execution_log.mark_failed!("Cancelled by user")
          return
        end

        # Broadcast batch completion and send summarized notification
        if is_batch_run
          SupportAgentService.broadcast_batch_complete(
            support_agent: support_agent,
            user_id: user_id,
            successes: successes.size,
            errors: errors.size,
            total: targets.size
          )

          # Use the first target's class name as the batch target type for summary
          batch_target_type = targets.first.class.name
          send_batch_summary(support_agent, successes, errors, user_id, batch_target_type, needs_attention: needs_attention_count)

          # Agent-specific post-batch redirect: delegates to the agent class's
          # broadcast_batch_redirect which builds the correct URL (e.g. obligation
          # matrix with legal_category pre-selected) and broadcasts a delayed
          # Turbo visit so the user lands on results after the batch summary.
          support_agent.agent.broadcast_batch_redirect(support_agent.id) if successes.any? && support_agent.agent.respond_to?(:broadcast_batch_redirect)
        end

        # Mark execution log as completed. build_summary is the shared canonical
        # shape (total/processed/failed + capped error_details) used by both the
        # manual and scheduled paths — the execution history tab reads these keys.
        # `targets` lets the execution history link back to what was processed (e.g. the capital
        # call a reconciliation ran against); capped so a large batch doesn't bloat the JSON.
        execution_log.mark_completed!(
          AgentExecutionLog.build_summary(total: targets.size, processed: successes.count, errors: errors,
                                          needs_attention: needs_attention_count, skipped: skipped_count)
                           .merge(targets: successes.first(AgentExecutionLog::MAX_TARGET_LINKS).map { |t| t.slice(:id, :name, :type) })
        )
        # Email the failure details for batch runs (must come after mark_completed!
        # so the mailer templates see the final status and summary).
        notify_batch_errors(execution_log, successes.count) if is_batch_run && errors.any?
      rescue StandardError => e
        Rails.logger.error { "SupportAgentJob failed: #{e.message}" }
        Rails.logger.error { e.backtrace.join("\n") }
        execution_log.mark_failed!(e.message)
      end
    end
  end

  # Sends a summarized notification for batch runs across multiple target types
  # This is a generic replacement for portfolio-only summaries and builds a
  # contextual link based on the provided batch_target_type.
  # @param needs_attention [Integer] of the processed targets, how many the run left blocked
  def send_batch_summary(support_agent, successes, errors, user_id, batch_target_type, needs_attention: 0)
    total = successes.count + errors.count
    success_count = successes.count
    error_count = errors.count

    # Build summary message
    message = "<strong>#{support_agent.name}</strong> completed batch run for #{batch_target_type.pluralize}:<br/>"
    message += "✓ <strong>#{success_count}</strong> of <strong>#{total}</strong> processed successfully"
    # Processed is not the same as fine: say how many records the agent found problems on
    message += "<br/>⚠ <strong>#{needs_attention}</strong> need attention" if needs_attention.positive?

    message += "<br/>✗ <strong>#{error_count}</strong> failed" if error_count.positive?

    # Show first few errors if any
    if errors.any?
      message += "<br/><br/><small class='text-muted'>Recent errors:</small>"
      errors.first(3).each do |err|
        message += "<br/><small>• #{err[:target_name] || err[:name] || err[:target_id]}: #{err[:error]}</small>"
      end
      message += "<br/><small>...and #{errors.count - 3} more</small>" if errors.count > 3
    end

    notification_type = if error_count.zero?
                          "success"
                        elsif success_count.positive?
                          "warning"
                        else
                          "danger"
                        end

    send_notification(message, user_id, notification_type)
  end

  private

  # Emails batch failure details via the same notifier the scheduler uses —
  # AgentFailureNotifier resolves the recipient (the triggering user for manual
  # runs) and also alerts the internal support team. Never lets a mail problem
  # fail the job itself.
  #
  # @param execution_log [AgentExecutionLog] the completed log (with summary)
  # @param success_count [Integer] used to pick partial-success vs full failure
  def notify_batch_errors(execution_log, success_count)
    notifier = AgentFailureNotifier.new(execution_log)
    success_count.positive? ? notifier.notify_partial_success : notifier.notify_failure
  rescue StandardError => e
    Rails.logger.error { "SupportAgentJob: failed to send batch error email: #{e.message}" }
  end

  # Fetches batch targets securely with entity validation and type checking
  #
  # @param support_agent [SupportAgent] the agent being run
  # @param batch_ids [Array<Integer>] array of target IDs
  # @param batch_ids_type [String] the type of targets (must be whitelisted)
  # @return [ActiveRecord::Relation] validated and scoped targets
  def fetch_batch_targets(support_agent, batch_ids, batch_ids_type)
    # Security: Whitelist allowed target types to prevent arbitrary class instantiation
    allowed_types = {
      "Investor" => Investor,
      "InvestorKyc" => InvestorKyc,
      "CapitalCall" => CapitalCall,
      "Fund" => Fund
      # Add other valid target types as needed
    }

    # Validate the type is allowed
    unless allowed_types.key?(batch_ids_type)
      Rails.logger.error "SupportAgentJob: Invalid batch_ids_type '#{batch_ids_type}'. Must be one of: #{allowed_types.keys.join(', ')}"
      return []
    end

    target_class = allowed_types[batch_ids_type]

    # Security: Ensure all targets belong to the same entity as the support agent
    # This prevents cross-entity data access
    targets = target_class.where(id: batch_ids, entity_id: support_agent.entity_id)
    # Log security event if some IDs were filtered out (potential unauthorized access attempt)
    if targets.count < batch_ids.count
      filtered_count = batch_ids.count - targets.count
      Rails.logger.warn "SupportAgentJob: Filtered #{filtered_count} unauthorized #{batch_ids_type} IDs for entity #{support_agent.entity_id}"
    end

    targets
  end

  # N8 — the record a run names, or nil when its type is not one of SupportAgent::RUN_TARGET_TYPES
  # (N8-X), it does not exist, or it belongs to another firm than the agent's (N8-2). An Entity target
  # is its own firm, so a foreign entity id never expands into that tenant's sub-targets.
  #
  # @param support_agent [SupportAgent] the agent being run
  # @param target_type [String] the requested model name
  # @param target_id [Integer, String] the requested record id
  # @return [ApplicationRecord, nil]
  def run_target_in_agent_firm(support_agent, target_type, target_id)
    # L14 helper: only the allowed model names resolve
    target_class = ApplicationRecord.model_class_from_param(target_type, allowed: SupportAgent::RUN_TARGET_TYPES)
    target = target_class&.find_by(id: target_id)
    return target if target && SupportAgent.firm_id_of(target) == support_agent.entity_id

    # Refused: log it as the batch path logs filtered ids
    Rails.logger.warn "SupportAgentJob: refused target #{target_type.to_s.truncate(50)} ID=#{target_id} for agent #{support_agent.id} of entity #{support_agent.entity_id}"
    nil
  end

  # Resolves the target for step-UI runs. Expands the entity into
  # agent-specific sub-targets (e.g. CapitalCommitments for SLO,
  # PortfolioInvestments for CP/CS). Falls back to the raw Entity
  # only when the agent returns no sub-targets at all.
  #
  # @param support_agent [SupportAgent] the agent record
  # @param target_id [Integer, String] entity ID to expand
  # @return [Array] resolved target records for the extraction pipeline
  def resolve_step_ui_target(support_agent, target_id)
    expanded = support_agent.agent.new.targets(target_id)
    count = expanded.respond_to?(:count) ? expanded.count : expanded.size
    return expanded.to_a if count >= 1 && !expanded.first.is_a?(Entity)

    [Entity.find(target_id)]
  end

  # plaid-bank-feed D6 — only a feed run passes bank_feed, so other agents' steps never see an unknown keyword
  def feed_args(bank_feed)
    bank_feed ? { bank_feed: true } : {}
  end
end
