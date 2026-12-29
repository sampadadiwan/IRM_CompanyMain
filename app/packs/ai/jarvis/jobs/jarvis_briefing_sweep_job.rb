# frozen_string_literal: true

# Every 15 minutes (config/initializers/sidekiq.rb): notes briefing events at each firm that has Jarvis on and at least one
# kind switched on (add-jarvis-wow D60, card ①). Each firm is its own unit: one firm's error is reported once with its id and
# the others carry on (X401). That firm's cursor is not moved (the sweep writes it only after its insert), so the next run retries.
class JarvisBriefingSweepJob < ApplicationJob
  queue_as :low
  # The next run is the retry
  sidekiq_options retry: 0

  def perform
    # A handful of rows (one per firm that saved house rules); the kinds are tested in Ruby because the JSON length function
    # differs between MySQL and the sqlite test database
    JarvisHouseRule.where.not(briefing_kinds: nil).includes(:entity).find_each do |rule|
      next if Array(rule.briefing_kinds).empty? || rule.entity.nil?

      begin
        JarvisBriefingSweep.call(rule.entity)
      rescue StandardError => e
        ExceptionNotifier.notify_exception(e, data: { entity_id: rule.entity_id, what: "JarvisBriefingSweepJob" })
        Rails.logger.error("JarvisBriefingSweepJob: entity #{rule.entity_id} failed: #{e.class}: #{e.message}")
      end
    end
  end
end
