class WorkflowAutoReminderJob < ApplicationJob
  queue_as :default

  # Reminders one person gets about one step before the job goes quiet. Counted afresh when the step
  # becomes current again (e.g. after an undo).
  MAX_REMINDERS = 3

  # Runs daily. Iterates every active WorkflowInstance and sends reminder emails
  # to all pending actors whose step has been idle for longer than the effective
  # reminder_interval_days (step override → template default → skip if nil).
  #
  # Owner reminders are collected across all instances first, so a person gets one email per company per
  # run however many records are waiting on them. Approver reminders stay one each (they carry a magic link).
  def perform
    @due = Hash.new { |h, k| h[k] = [] } # [owner, entity_id] => items

    WorkflowInstance.instance_active.find_each do |instance|
      send_reminders_for(instance)
    rescue StandardError => e
      # Log and continue so one bad instance does not abort the whole run
      Rails.logger.error(
        "[WorkflowAutoReminderJob] instance #{instance.id}: #{e.class} – #{e.message}"
      )
    end

    @due.each do |(owner, _entity_id), items|
      deliver_owner_reminders(owner, items)
    rescue StandardError => e
      Rails.logger.error("[WorkflowAutoReminderJob] user #{owner.id}: #{e.class} – #{e.message}")
    end
  end

  # The owner to remind for a step, or nil when there is none or they are no longer active.
  # Read from the live template step first, so fixing an owner in the template fixes in-flight
  # journeys (design Decision 18).
  def self.owner_for(instance, step_data)
    owners_for(instance, step_data).first
  end

  # Everyone to remind (or email) for a step, active users only, resolved level by level:
  #   1. the record's override owners (e.g. a portfolio company's "Managed by");
  #   2. the step's named owner — or, with use: :actors, the step's actors (live template first);
  #   3. the record's default owners (the creator by default; a type may give several).
  # The first level that still has someone active after filtering wins, so an inactive manager falls
  # through to the step owner rather than leaving nobody. For a record type that overrides nothing,
  # this returns exactly what owner_for used to: [named owner] or [creator].
  # Worked examples H7, E7, E8, E9, E17, X3 — openspec/changes/kpi-report-journey/design.md#worked-examples
  def self.owners_for(instance, step_data, use: :owner)
    record = instance.workflowable
    levels = [
      -> { record.workflow_override_owners },
      -> { step_named_users(instance, step_data, use) },
      -> { record.workflow_default_owners }
    ]
    levels.each do |level|
      active = Array(level.call).compact.select(&:active).uniq
      return active if active.any?
    end
    []
  end

  # The step's own people, read from the live template step so fixing the template fixes in-flight
  # journeys (falls back to the snapshot when the step was removed from the template)
  def self.step_named_users(instance, step_data, use)
    live_step = instance.workflow_template&.workflow_steps&.find_by(position: step_data[:position].to_i)
    if use == :actors
      ids = live_step ? live_step.actor_user_ids : Array(step_data[:actor_ids])
      return User.where(id: ids).to_a
    end

    owner_id = live_step ? live_step.owner_user_id : step_data[:owner_user_id]
    owner_id ? [User.find_by(id: owner_id)].compact : []
  end
  private_class_method :step_named_users

  private

  def send_reminders_for(instance)
    # Journeys: bring the instance up to date from the data first, so nobody is reminded about a
    # step that is already done, then remind the right person for the step's kind
    if instance.evaluated
      WorkflowEvaluator.call(instance:, cause: :progress)
      instance.reload
      return unless instance.instance_active?
    end

    step_data = instance.current_step_data
    return unless step_data
    return send_owner_reminder(instance, step_data) if instance.evaluated && step_data[:kind].to_s.in?(%w[system acknowledge])

    interval = effective_interval(instance, step_data)
    return unless interval

    # Use the instance's updated_at as the step-start reference for the first cycle;
    # subsequent cycles use the most recent auto_reminder state-change timestamp.
    last_reminder_at = instance.workflow_state_changes
                                .where(step_position: instance.current_step_position,
                                       channel: :auto_reminder)
                                .maximum(:created_at)
    # Journeys time reminders from when the step became current (stamped from the data);
    # instance.updated_at moves on every evaluation so it can't be used for them
    reference_time = if instance.evaluated
                       [last_reminder_at, instance.current_step_since].compact.max || instance.updated_at
                     else
                       last_reminder_at || instance.updated_at
                     end
    return unless reference_time < interval.days.ago

    # Actors who still haven't submitted a response for this step
    responded_ids = instance.workflow_actor_responses
                            .active
                            .for_step(instance.current_step_position)
                            .pluck(:actor_id)
    pending_ids = Array(step_data[:actor_ids]).map(&:to_i) - responded_ids
    return if pending_ids.empty?

    pending_ids.each do |actor_id|
      actor = User.find_by(id: actor_id)
      next unless actor
      next if reminded_enough?(instance, instance.current_step_position, actor_id)

      WorkflowNotifier.with(record: instance, entity_id: instance.entity_id, # denormalized — no folder join needed
                            email_method: :reminder, step_position: instance.current_step_position).deliver_later(actor)

      # Record the dispatch so the next job run can calculate from this timestamp
      WorkflowStateChange.create!(
        workflow_instance: instance,
        step_position:     instance.current_step_position,
        actor:             actor,
        from_state:        nil,
        to_state:          "reminder_sent",
        note:              "Auto-reminder dispatched",
        channel:           :auto_reminder
      )
    end
  end

  # Queues the owner reminder; perform sends them grouped by person.
  # Worked examples H9, H15, E16, X4 — openspec/changes/archive/2026-10-02-capital-call-journey/design.md#worked-examples
  def send_owner_reminder(instance, step_data)
    interval = effective_interval(instance, step_data)
    return unless interval
    return unless remindable?(instance, step_data)

    position = instance.current_step_position
    last_reminder_at = instance.workflow_state_changes.where(step_position: position, to_state: "owner_reminded")
                               .maximum(:created_at)
    reference_time = [last_reminder_at, instance.current_step_since].compact.max || instance.updated_at
    return unless reference_time < interval.days.ago

    owners = self.class.owners_for(instance, step_data)
    return if owners.empty? # the panel shows "Owner unavailable — update the journey template"

    message = instance.step_result(position)&.dig("message")
    owners.each do |owner|
      next if reminded_enough?(instance, position, owner.id)

      @due[[owner, instance.entity_id]] << { instance:, position:, message: }
    end
  end

  # One email for everything waiting on this owner; a single item keeps the detailed reminder. Templates
  # with "Send email" off are left out of the combined email and go through the notifier on their own,
  # which still honours their WhatsApp switch.
  def deliver_owner_reminders(owner, items)
    combined, single = items.partition { |item| item[:instance].workflow_template&.notify_by_email != false }
    if combined.size < 2
      single += combined
      combined = []
    end

    single.each { |item| notify_owner(owner, item, email_method: :owner_reminder, message: item[:message]) }
    if combined.any?
      # WhatsApp follows the record the notification hangs off, so prefer one whose template has it on
      lead = combined.find { |item| item[:instance].workflow_template&.notify_by_whatsapp } || combined.first
      notify_owner(owner, lead, email_method: :owner_digest,
                                items: combined.map { |i| { instance_id: i[:instance].id, step_position: i[:position], message: i[:message] } })
    end

    # One history row per record per owner, which is also what MAX_REMINDERS counts
    items.each do |item|
      WorkflowStateChange.create!(workflow_instance: item[:instance], step_position: item[:position], actor: owner,
                                  to_state: "owner_reminded", note: item[:message], channel: :auto_reminder)
    end
  end

  def notify_owner(owner, item, **params)
    instance = item[:instance]
    WorkflowNotifier.with(record: instance, entity_id: instance.entity_id, step_position: item[:position], **params)
                    .deliver_later(owner)
  end

  # False for steps whose check says there is nothing for staff to chase (WorkflowChecks::Base#remind?)
  def remindable?(instance, step_data)
    return true if step_data[:check_key].blank?

    WorkflowChecks::Registry.fetch(step_data[:check_key]).remind?(instance.workflowable)
  end

  def reminded_enough?(instance, position, user_id)
    sent = instance.workflow_state_changes.where(step_position: position, actor_id: user_id, channel: :auto_reminder)
    sent = sent.where(created_at: instance.current_step_since..) if instance.current_step_since
    sent.count >= MAX_REMINDERS
  end

  # Returns the effective reminder interval for this step in days, or nil to skip.
  # The snapshot already stores the pre-resolved value (step override → template default → nil).
  # 0 or nil means disabled; any positive integer is the interval.
  def effective_interval(_instance, step_data)
    interval = step_data[:reminder_interval_days]
    interval.to_i.positive? ? interval.to_i : nil
  end
end
