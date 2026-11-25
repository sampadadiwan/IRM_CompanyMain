# Attaches the catalogue's events to the business models from outside (integration-connections D5):
# after_save stashes the event when its transition test is true (so a later save in the same
# transaction can't hide it, E25) and schedules one publish for after the whole transaction commits;
# a rollback forgets both (E23). Errors are logged and reported, never raised into the business action.
#
# The publish uses ActiveRecord.after_all_transactions_commit — the same mechanism counter_culture's
# execute_after_commit totals use, registered earlier in the same save — so a connector reading the
# record's figures sees the updated totals (a remittance's paid amount reaching its commitment;
# salesforce-connector H9). A plain after_commit callback ran before those totals.
module IntegrationEventObserver
  STASH = :@integration_event_keys

  module Hooks
    extend ActiveSupport::Concern

    included do
      after_save :integration_events_stash
      after_rollback :integration_events_forget
    end

    private

    def integration_events_stash
      IntegrationEvents.for_model(self.class.name).each do |event|
        next unless event.test.call(self)

        keys = instance_variable_get(STASH) || []
        instance_variable_set(STASH, keys | [event.key])
        integration_events_schedule
      end
    rescue StandardError => e
      IntegrationEventObserver.report(e, self)
    end

    # Once per transaction, however many saves stash events (E25)
    def integration_events_schedule
      return if @integration_events_scheduled

      @integration_events_scheduled = true
      ActiveRecord.after_all_transactions_commit { integration_events_publish }
    end

    def integration_events_publish
      keys = instance_variable_get(STASH)
      instance_variable_set(STASH, nil)
      @integration_events_scheduled = false
      Array(keys).each { |key| IntegrationEventPublisher.publish(key, self) }
    rescue StandardError => e
      IntegrationEventObserver.report(e, self)
    end

    def integration_events_forget
      instance_variable_set(STASH, nil)
      @integration_events_scheduled = false
    end
  end

  module_function

  def attach!
    IntegrationEvents::CATALOGUE.map(&:model).uniq.each do |name|
      model = name.constantize
      model.include(Hooks) unless model.include?(Hooks)
    end
  end

  def report(error, record)
    Rails.logger.error("[integrations] event error #{record.class.name}##{record.id}: #{error.class} #{error.message.truncate(200)}")
    ExceptionNotifier.notify_exception(error) if defined?(ExceptionNotifier)
  end
end
