# Document events for storage connectors (document-storage-sync ③). Kept apart from IntegrationEvents::CATALOGUE:
# they carry no fund figures, are offered only to connectors that list them in supported_events (SharePoint,
# Google Drive, Box), and never reach Slack or webhook endpoints, whose catalogue is IntegrationEvents.keys.
#
# Attached to Document from outside, like the business events (integration-connections D5): after_save / after_destroy
# stash the event, and one publish runs after the whole transaction commits. A document of a kind no storage connector
# copies (a deal's papers, a template, a logo) is ignored before any query. Errors are reported, never raised into
# the save. Worked examples H1, H4, H6, E4, E5, E6.
module IntegrationDocumentEvents
  Event = Data.define(:key, :label)

  READY = "document.ready".freeze       # a document investors can see: uploaded, or generated and approved
  REPLACED = "document.replaced".freeze # its file was replaced in CapHive → a new version in storage
  DELETED = "document.deleted".freeze   # deleted in CapHive → recorded, kept in storage

  CATALOGUE = [Event.new(key: READY, label: "Document ready"), Event.new(key: REPLACED, label: "Document replaced"),
               Event.new(key: DELETED, label: "Document deleted")].freeze

  STATUSES = IntegrationEventPublisher::STATUSES
  STASH = :@integration_document_events

  module_function

  def keys = CATALOGUE.map(&:key)
  def label(key) = CATALOGUE.find { |e| e.key == key.to_s }&.label

  # The event a save of this document raises, or nil. Cheap: attribute checks only.
  def event_for_save(document)
    return nil unless DocumentStorageKinds::OWNER_TYPES.include?(document.owner_type) && !document.template?
    return nil unless DocumentStorageKinds.released?(document)

    if document.previously_new_record? || document.saved_change_to_approved?(from: false, to: true)
      READY # H1 — uploaded, or generated and now approved (H4)
    elsif replaced?(document)
      REPLACED # H6
    end
  end

  # A stored file swapped for another (E5): Shrine's promotion from its cache to the store also changes file_data,
  # but it is the same file, so only a change away from a stored file counts
  def replaced?(document)
    return false unless document.saved_change_to_file_data?

    before, after = document.saved_change_to_file_data.map { |raw| parse(raw) }
    before["storage"] == "store" && before["id"].present? && before["id"] != after["id"]
  end

  def parse(raw)
    value = raw.is_a?(String) ? JSON.parse(raw) : raw
    value.is_a?(Hash) ? value : {}
  rescue JSON::ParserError
    {}
  end

  def attach!
    Document.include(Hooks) unless Document.include?(Hooks)
  end

  # Queues one Activity entry per subscribed storage connection of the document's own firm (X1 — never another's).
  # A deletion is queued only where the document was copied (H8, E6).
  def publish(key, document)
    entity = Entity.find_by(id: document.entity_id)
    return unless entity&.permissions&.enable_integrations?

    providers = IntegrationProviders.registry.select { |_k, klass| klass <= DocumentStorageProvider }.keys
    return if providers.empty?

    connections = IntegrationConnection.where(entity_id: entity.id, status: STATUSES, provider: providers).to_a
                                       .select { |connection| connection.subscribed_to?(key) && connection.provider_enabled? } # integration-entitlements E1
    connections.select! { |c| DocumentStorageSync.link_for(c, document).present? } if key == DELETED
    return if connections.empty?

    payload = { "event" => key, "occurred_at" => Time.current.iso8601, "entity_id" => document.entity_id,
                "document" => { "id" => document.id, "name" => document.name.to_s.truncate(255), "owner_type" => document.owner_type } }
    connections.each { |connection| IntegrationEventPublisher.queue(connection, key, document, payload) }
  end

  def report(error, record)
    IntegrationEventObserver.report(error, record)
  end

  module Hooks
    extend ActiveSupport::Concern

    included do
      after_save :integration_document_events_stash
      after_destroy :integration_document_events_destroyed
      after_rollback :integration_document_events_forget
    end

    private

    def integration_document_events_stash
      key = IntegrationDocumentEvents.event_for_save(self)
      integration_document_events_add(key) if key
    rescue StandardError => e
      IntegrationDocumentEvents.report(e, self)
    end

    def integration_document_events_destroyed
      integration_document_events_add(IntegrationDocumentEvents::DELETED) if DocumentStorageKinds::OWNER_TYPES.include?(owner_type) && !template?
    rescue StandardError => e
      IntegrationDocumentEvents.report(e, self)
    end

    def integration_document_events_add(key)
      keys = instance_variable_get(STASH) || []
      # ready already copies the current file, so a replace in the same transaction adds nothing
      keys |= [key] unless key == IntegrationDocumentEvents::REPLACED && keys.include?(IntegrationDocumentEvents::READY)
      instance_variable_set(STASH, keys)
      return if @integration_document_events_scheduled

      @integration_document_events_scheduled = true
      ActiveRecord.after_all_transactions_commit { integration_document_events_publish }
    end

    def integration_document_events_publish
      keys = instance_variable_get(STASH)
      instance_variable_set(STASH, nil)
      @integration_document_events_scheduled = false
      Array(keys).each { |key| IntegrationDocumentEvents.publish(key, self) }
    rescue StandardError => e
      IntegrationDocumentEvents.report(e, self)
    end

    def integration_document_events_forget
      instance_variable_set(STASH, nil)
      @integration_document_events_scheduled = false
    end
  end
end
