# Copy all now and the hourly catch-up (document-storage-sync ⑥). Runs as the connection's pass
# (IntegrationPassJob: one at a time, Skipped while paused or disconnected) and queues one Activity entry per
# document still to copy, each delivered by IntegrationDeliveryJob like an event — so every document has its own
# result, retries and Retry button, and the pass entry says how many were queued.
#
# - Copy all now (manual): every document of the switched-on kinds not yet copied.
# - Hourly (schedule): documents changed since the last pass started (5 minutes' overlap) — approvals made in bulk
#   without callbacks are caught here — or the rest of an unfinished Copy all now.
# - Already copied, or already queued: not queued again (E13). At most MAX_QUEUE a pass; the rest follow hourly.
#
# `documents` is a large table: batches of BATCH ids with only the columns the kind needs, the copied / queued
# checks one query per batch. Worked examples H9, H10, E13, E14, E15.
class DocumentStorageBackfill
  BATCH = 500
  MAX_QUEUE = 5_000
  OVERLAP = 5.minutes
  PENDING = %w[queued running].freeze
  COLUMNS = %i[id owner_type owner_tag approved template from_template_id tag_list].freeze

  # A document as plucked (Document's after_initialize reads columns a narrow select leaves out), answering what
  # the kind and approval rules ask
  Row = Struct.new(*COLUMNS) do
    def template? = template == true
    def approved? = approved == true
    def is_soa_template? = DocumentStorageKinds.soa_tags?(owner_tag, tag_list)
    # Document#subject_to_approval?
    def subject_to_approval? = from_template_id.present? && owner_tag != "Signed"
  end

  def initialize(connection)
    @connection = connection
  end

  # @return [Hash] {read:, written: (queued), skipped:, detail:}
  def call(run)
    raise IntegrationProvider::Skip.new("no root folder", plain: "Choose the folder CapHive copies into on the Storage tab first") unless DocumentStorageSettings.root(@connection)

    full = run.trigger == "manual" || @connection.settings_hash["backfill_pending"] == true
    since = full ? nil : cursor
    counts = { read: 0, written: 0, skipped: 0 }
    capped = false
    scope(since).in_batches(of: BATCH) do |batch|
      rows = batch.pluck(*COLUMNS).map { |values| Row.new(*values) }
      counts[:read] += rows.size
      soa = soa_templates(rows)
      wanted = rows.select { |doc| wanted?(doc, soa) }
      counts[:skipped] += rows.size - wanted.size
      fresh = without_copied_or_queued(wanted.map(&:id))
      counts[:skipped] += wanted.size - fresh.size
      room = MAX_QUEUE - counts[:written]
      capped = fresh.size > room
      fresh.first(room).each { |id| queue(id, run) }
      counts[:written] += [fresh.size, room].min
      break if capped
    end
    finish(run, full:, capped:)
    counts.merge(detail: detail(counts, capped))
  end

  private

  def scope(since)
    owner_types = DocumentStorageKinds::ALL.select { |k| DocumentStorageSettings.kind_on?(@connection, k.key) }.map(&:owner_type).uniq
    documents = Document.where(entity_id: @connection.entity_id, owner_type: owner_types, template: false)
    since ? documents.where(updated_at: (since - OVERLAP)..) : documents
  end

  def wanted?(doc, soa_template_ids)
    kind = DocumentStorageKinds.for(doc, soa_template_ids:)
    kind && DocumentStorageSettings.kind_on?(@connection, kind.key) && DocumentStorageKinds.released?(doc)
  end

  # The statement templates among this batch's source templates, in one query
  def soa_templates(rows)
    ids = rows.filter_map(&:from_template_id).uniq
    return Set.new if ids.empty?

    @soa_cache ||= {}
    missing = ids - @soa_cache.keys
    if missing.any?
      Document.with_deleted.where(id: missing).pluck(:id, :owner_tag, :tag_list).each do |id, owner_tag, tag_list|
        @soa_cache[id] = DocumentStorageKinds.soa_tags?(owner_tag, tag_list)
      end
      missing.each { |id| @soa_cache[id] ||= false }
    end
    ids.select { |id| @soa_cache[id] }.to_set
  end

  def without_copied_or_queued(ids)
    return [] if ids.empty?

    copied = IntegrationRecordLink.where(integration_connection_id: @connection.id, local_type: "Document", local_id: ids,
                                         external_type: DocumentStorageSync::EXTERNAL_TYPE).pluck(:local_id)
    queued = IntegrationSyncRun.where(subject_type: "Document", subject_id: ids - copied, integration_connection_id: @connection.id,
                                      status: PENDING).distinct.pluck(:subject_id)
    ids - copied - queued
  end

  def queue(document_id, run)
    entry = IntegrationSyncRun.create!(entity_id: @connection.entity_id, integration_connection: @connection, kind: "event_delivery",
                                       trigger: run.trigger, event_name: IntegrationDocumentEvents::READY, subject_type: "Document",
                                       subject_id: document_id, status: "queued", queued_at: Time.current, created_by_id: run.created_by_id,
                                       payload: { "event" => IntegrationDocumentEvents::READY, "backfill_of" => run.id,
                                                  "document" => { "id" => document_id } })
    IntegrationDeliveryJob.perform_later(entry.id)
  rescue StandardError => e
    Rails.logger.warn("[integrations] backfill enqueue failed run=#{entry&.id} #{e.class}; the sweep will retry") if entry
    raise unless entry
  end

  def cursor
    value = @connection.settings_hash["cursor"]
    value.present? ? Time.zone.parse(value.to_s) : nil
  rescue ArgumentError
    nil
  end

  def finish(run, full:, capped:)
    values = { "backfill_pending" => capped }
    values["cursor"] = (run.started_at || Time.current).iso8601 unless capped && full
    DocumentStorageSettings.merge!(@connection, values)
  end

  def detail(counts, capped)
    text = "#{counts[:written]} #{'document'.pluralize(counts[:written])} queued to copy"
    capped ? "#{text}; the rest follow in the next hourly pass" : text
  end
end
