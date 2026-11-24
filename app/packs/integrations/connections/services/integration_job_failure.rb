# The end of a delivery or pass that failed for a reason no connector expected (a bug, a missing class,
# a killed worker): the Activity entry says so in plain words, the error is reported, and the job does
# not retry — a bug would only fail again (salesforce-connector design, Exception handling).
module IntegrationJobFailure
  MESSAGE = "Something went wrong. CapHive has been told.".freeze

  module_function

  def record(run, error)
    where = Array(error.backtrace).grep(%r{/app/}).first(4).map { |line| line.sub(Rails.root.to_s, "") }.join(" < ")
    Rails.logger.error("[integrations] run=#{run&.id} #{error.class}: #{error.message.to_s.truncate(200)} at #{where}")
    ExceptionNotifier.notify_exception(error, data: { integration_sync_run_id: run&.id }) if defined?(ExceptionNotifier)
    run&.fail!(MESSAGE, detail: "#{error.class}: #{error.message}".truncate(2000)) unless run.nil? || run.terminal?
    count_toward_health(run)
  end

  # A connector bug that fails every run must reach Sync failing (24 h clock) like an outage, so admins
  # hear of it — not only CapHive support (design review defect 2). Never raises over the original error.
  def count_toward_health(run)
    run&.integration_connection&.record_failure!(MESSAGE)
  rescue StandardError => e
    Rails.logger.error("[integrations] could not record failure run=#{run&.id} #{e.class}")
  end
end
