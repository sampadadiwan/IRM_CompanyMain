# A stand-in pull connector for Cucumber only (salesforce-connector D5, integration-connections D13):
# proves the scheduled fetch without any vendor. Each pass reads the scripted external records and
# matches them to investors by name through matched records; failures are scripted too.
class TestFetcherProvider < IntegrationProvider
  cattr_accessor :records, default: []       # [{ "id" => "C-1", "investor" => "Rhea Family Trust", "name" => "Rhea" }]
  cattr_accessor :failures, default: []      # e.g. [:transient] or [:refused] — consumed one per call
  cattr_accessor :fail_always, default: nil  # :transient for X1
  cattr_accessor :hold, default: nil         # a block run during the pass (E3)

  def key = "test_fetcher"
  def label = "Test fetcher"
  def capabilities = %i[pull]
  def configured? = true
  def pass_interval = 60.minutes

  def sync_pass(connection, _run)
    fail_if_scripted!
    hold&.call
    counts = { read: 0, written: 0, skipped: 0, failed: 0, detail: nil }
    records.each do |record|
      counts[:read] += 1
      outcome, message = apply(connection, record)
      counts[outcome] += 1
      counts[:detail] ||= message
    end
    counts
  end

  private

  def fail_if_scripted!
    failure = fail_always || failures.shift
    raise IntegrationProvider::Transient, "server error" if failure == :transient
    raise IntegrationProvider::Refused, "access refused" if failure == :refused
    raise NoMethodError, "undefined method 'oops' for nil" if failure == :bug
  end

  # H2 match then reuse; E5 unchanged; E6 ours; X3 already matched elsewhere
  def apply(connection, record)
    link = IntegrationRecordLink.find_for_external(connection, "Contact", record["id"])
    return [:skipped, nil] if link&.ours?

    investor = connection.entity.investors.find_by(investor_name: record["investor"])
    return [:failed, "#{record['id']} has no investor"] unless investor

    fingerprint = IntegrationRecordLink.fingerprint(record)
    if link
      return [:failed, "#{record['id']} is already matched to another record"] if link.local_id != investor.id
      return [:skipped, nil] unless link.changed?(fingerprint)

      link.touch_sync!(fingerprint)
    else
      IntegrationRecordLink.link!(connection, investor, external_type: "Contact", external_id: record["id"], origin: "external", fingerprint:)
    end
    [:written, nil]
  rescue IntegrationRecordLink::Conflict => e
    [:failed, e.message]
  end
end
