# Saves one captured item once, as the matched user (slack-capture card ⑥, D4, D6):
# - the same source item updates its record; a record edited in CapHive since is left alone (E2);
# - the record's own policy decides, as that user (create? / update?);
# - record and link are written in one transaction with no HTTP; the Activity entry after commit.
# Never raises for refusals. Worked examples H1, H3, E2, E8, E10.
module IntegrationCaptureFiler
  POLICY_ACTIONS = { true => :create?, false => :update? }.freeze

  module_function

  def call(connection:, user:, kind:, owner:, attrs:, source:, context:)
    system = connection.provider_label
    capture = IntegrationCaptureKinds.fetch(kind)
    return refuse(connection, user, IntegrationCaptureMessages.text(:unknown_kind, system:)) unless capture # E10
    return refuse(connection, user, IntegrationCaptureMessages.text(:kind_off, system:, kind_plural: capture.plural)) unless connection.capture_kinds.include?(kind)

    error = capture.validate(attrs)
    return refuse(connection, user, error) if error

    link = IntegrationRecordLink.find_for_external(connection, external_type(kind), source) if source.present?
    record = link&.local
    if record && capture.fingerprint(record) != link.fingerprint
      return refuse(connection, user, IntegrationCaptureMessages.text(:edited_since, kind: capture.label)) # E2
    end

    new_record = record.nil?
    record = new_record ? capture.build(user:, owner:, attrs:, system:, context:) : capture.apply(record, attrs, system:, context:)
    record.owner = owner unless new_record
    return refuse(connection, user, IntegrationCaptureMessages.text(:no_access)) unless Pundit.policy!(user, record).public_send(POLICY_ACTIONS.fetch(new_record))

    save!(connection, record, link, kind, source, capture)
    log(connection, user, "succeeded", capture.summary(record, user), record)
    CaptureReply.of(:saved, record:, owner:, kind:, status: new_record ? :saved : :updated, message: capture.saved_message(record))
  rescue ActiveRecord::RecordInvalid => e
    refuse(connection, user, e.record.errors.full_messages.to_sentence.truncate(200))
  end

  def save!(connection, record, link, kind, source, capture)
    ActiveRecord::Base.transaction do
      record.save!
      fingerprint = capture.fingerprint(record.reload)
      if link
        link.local = record if link.local_id != record.id
        link.update!(fingerprint:, last_synced_at: Time.current, local: record)
      elsif source.present?
        IntegrationRecordLink.link!(connection, record, external_type: external_type(kind), external_id: source, origin: "external",
                                                        fingerprint:)
      end
    end
  end

  def external_type(kind) = "Message:#{kind}"

  def refuse(connection, user, message)
    log(connection, user, "skipped", message, nil)
    CaptureReply.of(:refused, message:)
  end

  # E8 — every capture, saved or refused, is one Activity entry on the connection
  def log(connection, user, status, message, record)
    return unless connection

    now = Time.current
    IntegrationSyncRun.create!(entity_id: connection.entity_id, integration_connection: connection, kind: "capture", trigger: "inbound",
                               status:, created_by: user, subject: record, error_message: message.to_s.truncate(255),
                               queued_at: now, started_at: now, finished_at: now, attempts: 1)
  end
end
