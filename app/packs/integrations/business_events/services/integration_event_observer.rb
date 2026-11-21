# Attaches the catalogue's events to the business models from outside (integration-connections D5):
# after_save stashes the event when its transition test is true (so a later save in the same
# transaction can't hide it, E25), after_commit publishes, after_rollback forgets (E23).
# Errors are logged and reported, never raised into the business action.
module IntegrationEventObserver
  STASH = :@integration_event_keys

  module Hooks
    extend ActiveSupport::Concern

    included do
      after_save :integration_events_stash
      after_commit :integration_events_publish
      after_rollback :integration_events_forget
    end

    private

    def integration_events_stash
      IntegrationEvents.for_model(self.class.name).each do |event|
        next unless event.test.call(self)

        keys = instance_variable_get(STASH) || []
        instance_variable_set(STASH, keys | [event.key])
      end
    rescue StandardError => e
      IntegrationEventObserver.report(e, self)
    end

    def integration_events_publish
      keys = instance_variable_get(STASH)
      instance_variable_set(STASH, nil)
      Array(keys).each { |key| IntegrationEventPublisher.publish(key, self) }
    rescue StandardError => e
      IntegrationEventObserver.report(e, self)
    end

    def integration_events_forget
      instance_variable_set(STASH, nil)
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
