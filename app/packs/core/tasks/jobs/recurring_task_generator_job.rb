class RecurringTaskGeneratorJob < ApplicationJob
  queue_as :default

  def perform
    rules = TaskRecurrenceRule.where("end_date IS NULL OR end_date >= ?", Time.current.beginning_of_day)
    Rails.logger.info "[RecurringTaskGeneratorJob] Found #{rules.count} active rules. Time: #{Time.current}"
    # Task is indexed by Chewy, and background jobs have no default update strategy,
    # so Task.create! raises Chewy::UndefinedUpdateStrategy. The :sidekiq strategy
    # queues the index update instead of hitting Elasticsearch inline.
    Chewy.strategy(:sidekiq) do
      rules.find_each do |rule|
        generate_instances_for(rule)
      end
    end
  end

  private

  def generate_instances_for(rule)
    # Define the horizon (end of next quarter)
    horizon = 3.months.from_now.end_of_quarter
    Rails.logger.info "[RecurringTaskGeneratorJob] Processing Rule ID: #{rule.id}, Horizon: #{horizon}"

    # Initialize IceCube Schedule
    schedule = IceCube::Schedule.new(rule.start_date)

    # Parse rrule string into IceCube Rule
    # IceCube expects DTSTART in the rule if it's from_ical, or we can just pass the rule.
    # But typically from_ical works well for the rule part.
    begin
      rrule_str = rule.rrule
      rrule_str = "FREQ=#{rrule_str}" unless rrule_str.include?("FREQ=")

      # Handle Quarterly special case for IceCube
      if rrule_str.include?("FREQ=QUARTERLY")
        interval = rrule_str.match(/INTERVAL=(\d+)/)&.captures&.first || 1
        ice_cube_rule = IceCube::Rule.monthly(interval.to_i * 3)
      else
        ice_cube_rule = IceCube::Rule.from_ical(rrule_str)
      end
      ice_cube_rule.until(rule.end_date) if rule.end_date.present?
      schedule.add_recurrence_rule(ice_cube_rule)
    rescue StandardError => e
      Rails.logger.error "[RecurringTaskGeneratorJob] Error parsing rrule: #{e.message}"
      # Fallback or re-raise
      raise e
    end

    # If end_date is specified, respect it in the schedule
    # Note: schedule.end_time refers to the end of the event duration, not the recurrence end.
    # We must set UNTIL on the recurrence rule itself.

    # Get occurrences between last generation and horizon
    # IceCube occurrences_between(start, end) is exclusive of both start and end times.
    # To include the start date on first run, we subtract a second.
    # On subsequent runs, rule.generated_until will be the previous horizon.
    effective_start = rule.generated_until || (rule.start_date - 1.second)

    # We use occurrences(horizon) to get everything up to and including the horizon
    # then filter for those after effective_start
    occurrences = schedule.occurrences(horizon).select { |o| o > effective_start }
    Rails.logger.info "[RecurringTaskGeneratorJob] Found #{occurrences.count} occurrences between #{effective_start} and #{horizon}"

    # The rule's existing instance times, read once instead of one exists? per occurrence
    existing_times = occurrences.empty? ? Set.new : Task.where(task_recurrence_rule_id: rule.id).pluck(:original_start_date).compact.to_set { |time| time_key(time) }

    occurrences.each do |occurrence_time|
      # Skip if an instance already exists for this exact time (add? also catches a time repeated in this run)
      unless existing_times.add?(time_key(occurrence_time))
        Rails.logger.info "[RecurringTaskGeneratorJob] Task already exists for Rule #{rule.id} at #{occurrence_time}. Skipping."
        next
      end

      Rails.logger.info "[RecurringTaskGeneratorJob] Creating task for Rule #{rule.id} at #{occurrence_time}"

      # Prepare attributes
      task_attributes = rule.task_template_payload.merge(
        "task_recurrence_rule_id" => rule.id,
        "original_start_date" => occurrence_time,
        "due_date" => occurrence_time.to_date,
        # The rule's loaded entity, not its id: with the id each create! read the same entity again to validate it
        "entity" => rule.entity
      )

      # ActionText fields (details) need to be handled if they are in the payload
      Task.create!(task_attributes)
    end

    rule.update!(generated_until: horizon)
  end

  # A time as whole microseconds, the precision original_start_date is stored with
  def time_key(time)
    (time.to_time.to_r * 1_000_000).to_i
  end
end
