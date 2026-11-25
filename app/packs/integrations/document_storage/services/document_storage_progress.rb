# How far a storage connection's copying has got, for the Storage tab (document-storage-sync ⑥, H10): documents
# copied, waiting to copy, and failed in the last 7 days, plus the latest Copy all now / hourly pass. A few counts
# on indexed columns; nothing is loaded row by row.
class DocumentStorageProgress
  DOCUMENT_EVENTS = IntegrationDocumentEvents.keys

  def initialize(connection)
    @connection = connection
  end

  def copied
    @copied ||= IntegrationRecordLink.where(integration_connection_id: @connection.id, local_type: "Document",
                                            external_type: DocumentStorageSync::EXTERNAL_TYPE).count
  end

  def waiting = @waiting ||= deliveries.where(status: %w[queued running]).count

  # Failed copies of the last 7 days that haven't gone through since (what Retry all failed would send)
  def failed = @failed ||= IntegrationSyncRun.retryable_for(@connection).count { |run| DOCUMENT_EVENTS.include?(run.event_name) }

  def last_pass = @last_pass ||= @connection.integration_sync_runs.where(kind: "pass").order(id: :desc).first

  def pending_backfill? = @connection.settings_hash["backfill_pending"] == true

  private

  def deliveries
    @connection.integration_sync_runs.where(kind: "event_delivery", event_name: DOCUMENT_EVENTS)
  end
end
