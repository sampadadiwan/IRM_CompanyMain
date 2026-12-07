# Tracks individual execution attempts of a scheduled or manually triggered agent.
#
# AgentExecutionLog provides an audit trail for agent runs, capturing timing,
# status, results, and any errors that occurred. Each execution progresses
# through statuses: queued -> running -> completed/failed.
#
# @example Creating a log for a scheduled run
#   AgentExecutionLog.create!(
#     agent_schedule: schedule,
#     support_agent: agent,
#     entity: entity,
#     trigger_type: 'scheduled',
#     status: 'queued',
#     attempt_number: 1
#   )
#
# @example Tracking execution lifecycle
#   log.mark_running!
#   # ... agent executes ...
#   log.mark_completed!(processed: 10, errors: 0)
#   # or on failure:
#   log.mark_failed!("Connection timeout")
#
# @see AgentSchedule
# @see AgentRunnerJob
class AgentExecutionLog < ApplicationRecord
  # @!attribute [rw] agent_schedule
  #   @return [AgentSchedule, nil] the schedule that triggered this execution (nil for manual triggers without schedule)
  belongs_to :agent_schedule, optional: true

  # @!attribute [rw] support_agent
  #   @return [SupportAgent] the agent that was executed
  belongs_to :support_agent

  # @!attribute [rw] entity
  #   @return [Entity] the entity context for this execution
  belongs_to :entity

  # @!attribute [rw] triggered_by
  #   @return [User, nil] the user who manually triggered this execution (nil for scheduled runs)
  belongs_to :triggered_by, class_name: 'User', optional: true

  # @!attribute [rw] trigger_type
  #   @return [String] how the execution was initiated ('scheduled' or 'manual')
  enum :trigger_type, {
    scheduled: 'scheduled',
    manual: 'manual'
  }, prefix: true

  # @!attribute [rw] status
  #   @return [String] current execution status ('queued', 'running', 'completed', 'failed')
  enum :status, {
    queued: 'queued',
    running: 'running',
    completed: 'completed',
    failed: 'failed',
    partial_success: 'partial_success'
  }, prefix: true

  validates :trigger_type, presence: true
  validates :status, presence: true
  validates :attempt_number, numericality: { greater_than_or_equal_to: 1 }

  # @!scope class
  # @!method recent
  #   Returns execution logs ordered by most recent first.
  #   @return [ActiveRecord::Relation<AgentExecutionLog>]
  scope :recent, -> { order(created_at: :desc) }

  # @!scope class
  # @!method for_agent_entity(agent_id, entity_id)
  #   Returns execution logs for a specific agent and entity combination.
  #   @param agent_id [Integer] the support agent ID
  #   @param entity_id [Integer] the entity ID
  #   @return [ActiveRecord::Relation<AgentExecutionLog>]
  scope :for_agent_entity, ->(agent_id, entity_id) { where(support_agent_id: agent_id, entity_id: entity_id) }

  # @!scope class
  # @!method active
  #   Returns execution logs that are currently active (queued or running).
  #   @return [ActiveRecord::Relation<AgentExecutionLog>]
  scope :active, -> { where(status: %w[queued running]) }

  # @!scope class
  # @!method by_schedule(schedule_id)
  #   Returns execution logs for a specific schedule.
  #   @param schedule_id [Integer] the agent schedule ID
  #   @return [ActiveRecord::Relation<AgentExecutionLog>]
  scope :by_schedule, ->(schedule_id) { where(agent_schedule_id: schedule_id) }

  # Cap on processed-target links persisted in result_summary["targets"] (see SupportAgentJob) —
  # enough to link every call/fund of a normal run without bloating a large batch's JSON.
  MAX_TARGET_LINKS = 50

  # Cap on per-target error details persisted in result_summary — enough for a
  # useful failure email without bloating the column on huge batches.
  MAX_ERROR_DETAILS = 20

  # Builds the canonical result_summary hash shared by every execution path
  # (manual SupportAgentJob and scheduled AgentRunnerJob). Keeping one builder
  # prevents the summary key drift ("successes/errors" vs "processed/failed")
  # that previously made the execution history render "0 processed".
  #
  # Persists per-target failure details (capped) so failure emails and the
  # history detail view can show WHAT failed, not just how many.
  #
  # @param total [Integer] number of targets in the run
  # @param processed [Integer] successfully processed count
  # @param errors [Array<Hash>] error entries with :target_name/:target_id and :error keys
  # @param needs_attention [Integer] of the processed targets, how many the run left "blocked"
  # @param skipped [Integer] of the processed targets, how many the agent stopped early on
  # @return [Hash] summary for #mark_completed!
  def self.build_summary(total:, processed:, errors: [], needs_attention: 0, skipped: 0)
    summary = { total: total, processed: processed, failed: errors.count }
    # Subsets of processed, recorded only when present so earlier summaries keep their shape
    summary[:needs_attention] = needs_attention if needs_attention.positive?
    summary[:skipped] = skipped if skipped.positive?
    if errors.any?
      summary[:error_details] = errors.first(MAX_ERROR_DETAILS).map do |e|
        # Truncate individual messages — LLM/API errors can embed whole payloads
        { target_name: e[:target_name] || "ID=#{e[:target_id]}", error: e[:error].to_s.truncate(300) }
      end
    end
    summary
  end

  # Transitions the execution to 'running' status and records the start time.
  #
  # @return [Boolean] true if the update succeeded
  # @raise [ActiveRecord::RecordInvalid] if the update fails validation
  def mark_running!
    update!(status: 'running', started_at: Time.current)
  end

  # Transitions the execution to 'completed' status and records the completion time.
  #
  # @param summary [Hash, String, nil] optional summary of the execution results
  # @param status [String] execution status (default: 'completed', can be 'partial_success')
  # @return [Boolean] true if the update succeeded
  # @raise [ActiveRecord::RecordInvalid] if the update fails validation
  def mark_completed!(summary = nil, status: 'completed')
    update!(
      status: status,
      completed_at: Time.current,
      result_summary: summary
    )
  end

  # Transitions the execution to 'failed' status and records the error.
  #
  # @param error_msg [String] description of the error that caused the failure
  # @return [Boolean] true if the update succeeded
  # @raise [ActiveRecord::RecordInvalid] if the update fails validation
  def mark_failed!(error_msg)
    update!(
      status: 'failed',
      completed_at: Time.current,
      error_message: error_msg
    )
  end

  # Calculates the execution duration in seconds.
  #
  # @return [Float, nil] duration in seconds, or nil if execution hasn't completed
  def duration
    return nil unless started_at && completed_at

    completed_at - started_at
  end

  # Returns a human-readable formatted duration string.
  #
  # @return [String, nil] formatted duration (e.g., "2m 30s", "5s", "< 1s"), or nil if not available
  def duration_formatted
    return nil unless duration
    return "< 1s" if duration < 1
    return "#{duration.to_i}s" if duration < 60

    minutes = (duration / 60).to_i
    seconds = (duration % 60).to_i
    seconds.zero? ? "#{minutes}m" : "#{minutes}m #{seconds}s"
  end

  # Most reports shown when a run is opened in the Execution History
  MAX_RUN_REPORTS = 20

  # When this run's agent saved its reports: the run's own start..finish, with a few seconds'
  # slack (a report is written just before the log is closed). Kept tight so runs started in
  # the same minute don't show each other's reports. nil when the run never started.
  #
  # @return [Range, nil]
  def report_window
    return nil if started_at.blank?

    (started_at - 5.seconds)..((completed_at || started_at) + 5.seconds)
  end

  # What the run produced for people: the reports its agent saved while it ran, records that
  # need attention first. Most agents keep one report per record and overwrite it on the next run;
  # when that already happened, the records the run lists (result_summary targets) are returned
  # with their newer report and replaced: true, so the screen can say so instead of showing nothing.
  #
  # Example: Data Quality ran on Growth Fund at 18:31 → [{ report: <Growth Fund report>, replaced: false }];
  # opened after the next night's run → [{ report: <that night's report>, replaced: true }].
  #
  # @param limit [Integer] most reports returned (a batch beyond it is on the agent's own tabs)
  # @param scope [ActiveRecord::Relation, nil] the agent's results-tab query (AgentReportsQuery), so
  #   only reports that tab would list are picked — e.g. RTA's result rows, not its step-tracking row
  # @return [Array<Hash>] { report: SupportAgentReport, replaced: Boolean }
  def run_reports(limit: MAX_RUN_REPORTS, scope: nil)
    window = report_window
    return [] unless window

    # The tab query's own order/limit would fight the ones below
    base = scope ? scope.unscope(:order, :limit) : SupportAgentReport.where(support_agent_id: support_agent_id)
    agent_reports = base.includes(:owner)
    # Targets name their own class (IndividualKyc); reports store the base class (InvestorKyc)
    listed_targets = Array((result_summary || {}).with_indifferent_access[:targets])
    targets = listed_targets.map { |t| t.merge("type" => self.class.base_type(t["type"])) }
    # Step 1: the reports this run saved — only for the records it lists, when it lists them
    reports = agent_reports.where(updated_at: window).order(updated_at: :desc).limit(limit * 2).to_a
    listed = targets.to_set { |t| [t["type"], t["id"].to_i] }
    reports = reports.select { |r| listed.include?([r.owner_type, r.owner_id]) } if listed.any? && reports.any? { |r| listed.include?([r.owner_type, r.owner_id]) }
    replaced = false
    # Step 2: none left — the records this run listed, as their latest report now stands
    if reports.empty?
      reports = targets.group_by { |t| t["type"] }.flat_map do |type, items|
        agent_reports.latest_only.where(owner_type: type, owner_id: items.pluck("id")).to_a
      end
      replaced = reports.any?
    end
    # Step 3: agents that run on the firm (Cash Flow, Deals Report) also save one report per fund or
    # deal — those are the output; the firm-level one only holds the steps
    per_record = reports.reject { |r| r.owner_type == "Entity" }
    reports = per_record if per_record.any?
    # Step 4: one report per record (the newest), records that need attention first
    reports.sort_by { |r| -r.updated_at.to_f }
           .uniq { |r| [r.owner_type, r.owner_id] }
           .sort_by { |r| r.final_status == "blocked" ? 0 : 1 }
           .first(limit)
           .map { |r| { report: r, replaced: replaced } }
  end

  # The class name a polymorphic owner_type stores for a record type: the STI base class
  # ("IndividualKyc" → "InvestorKyc"); unknown names are returned as they are.
  #
  # @param type [String]
  # @return [String]
  def self.base_type(type)
    klass = type.to_s.safe_constantize
    klass.respond_to?(:base_class) ? klass.base_class.name : type.to_s
  end

  # Determines if this execution can be retried based on schedule retry settings.
  #
  # @return [Boolean] true if retry is allowed (failed status and attempts remaining)
  def can_retry?
    return false unless status_failed?
    return false unless agent_schedule

    attempt_number < (agent_schedule.retry_count + 1)
  end
end
