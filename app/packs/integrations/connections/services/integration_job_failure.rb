# The end of a delivery or pass that failed for a reason no connector expected (a bug, a missing class,
# a killed worker): the Activity entry says so in plain words, the error is reported, and the job does
# not retry — a bug would only fail again (salesforce-connector design, Exception handling).
module IntegrationJobFailure
  MESSAGE = "Something went wrong. CapHive has been told.".freeze

  module_function

  def record(run, error)
    Rails.logger.error("[integrations] run=#{run&.id} #{error.class}: #{error.message.to_s.truncate(200)}")
    ExceptionNotifier.notify_exception(error, data: { integration_sync_run_id: run&.id }) if defined?(ExceptionNotifier)
    run&.fail!(MESSAGE, detail: "#{error.class}: #{error.message}".truncate(2000)) unless run.nil? || run.terminal?
  end
end
