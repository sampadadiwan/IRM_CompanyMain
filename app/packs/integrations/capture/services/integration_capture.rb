# The capture pipeline for one verified inbound request (slack-capture cards ①–⑥): which connection,
# who the sender is, then help / usage / search / prepare / save. Every step re-resolves the
# connection and the user — nothing from an earlier request is trusted. Only `save` writes.
module IntegrationCapture
  module_function

  def call(provider, inbound)
    return CaptureReply.of(:help, message: provider.help_text) if inbound.action == :help # H9 — anyone

    connection, reason = IntegrationCaptureConnectionFinder.call(provider, inbound)
    return refuse(provider, connection, nil, reason) if reason

    user, no_user = IntegrationSenderMatcher.call(connection, inbound.external_user_id)
    return refuse(provider, connection, nil, :no_user, email: no_user.last) if no_user

    dispatch(provider, connection, user, inbound)
  rescue IntegrationProvider::Refused
    connection&.mark_needs_reconnect!("#{provider.label} refused CapHive's access")
    CaptureReply.of(:refused, message: IntegrationCaptureMessages.text(:needs_attention, system: provider.label))
  rescue IntegrationProvider::Transient
    CaptureReply.of(:refused, message: IntegrationCaptureMessages.text(:busy, system: provider.label))
  end

  def dispatch(provider, connection, user, inbound)
    case inbound.action
    when :search then CaptureReply.of(:options, options: IntegrationOwnerPicker.search(connection, user, inbound.query))
    when :prepare then prepare(provider, connection, user, inbound)
    when :switch_kind then switch_kind(provider, connection, inbound)
    when :save then save(provider, connection, user, inbound)
    else CaptureReply.of(:usage, message: provider.usage_text)
    end
  end

  # A command names the owner: one exact match saves; none or several opens the form (E15–E18, X17)
  def save(provider, connection, user, inbound)
    owner = if inbound.owner_id
              IntegrationOwnerPicker.find(connection, user, inbound.owner_id)
            else
              matches = IntegrationOwnerPicker.exact(connection, user, inbound.owner_name)
              return prepare(provider, connection, user, inbound) unless matches.size == 1

              matches.first
            end
    return refuse(provider, connection, user, :no_access) unless owner # X11, X12

    attrs = resolve_assignee(connection, inbound.attrs)
    IntegrationCaptureFiler.call(connection:, user:, kind: inbound.kind, owner:, attrs:, source: inbound.source, context: inbound.context)
  end

  # The form's defaults: owner suggestions, the already-saved notice for this source (E12)
  def prepare(provider, connection, user, inbound)
    defaults = { kind: inbound.kind, attrs: inbound.attrs, kinds: connection.capture_kinds, hint: nil, owner: nil, owners: [] }
    if inbound.owner_name.present?
      defaults[:owners] = IntegrationOwnerPicker.search(connection, user, inbound.owner_name)
      defaults[:hint] = "No investor you can access matches “#{inbound.owner_name.truncate(60)}”." if defaults[:owners].empty? # E16, X17
    end
    defaults[:already] = already_saved(connection, user, inbound)
    defaults[:owner] = defaults[:already][:owner] if defaults[:already]
    provider.open_form(connection, inbound, defaults)
    CaptureReply.of(:form_opened)
  end

  # The form's "Save as" changed: show that kind's fields. A kind this connection doesn't save is ignored.
  def switch_kind(provider, connection, inbound)
    provider.switch_form(connection, inbound) if connection.capture_kinds.include?(inbound.kind)
    CaptureReply.of(:form_opened)
  end

  def already_saved(connection, user, inbound)
    return nil if inbound.source.blank?

    link = IntegrationRecordLink.find_for_external(connection, IntegrationCaptureFiler.external_type(inbound.kind), inbound.source)
    record = link&.local
    return nil unless record && IntegrationOwnerPicker.find(connection, user, record.owner_id)

    { owner: [record.owner_id, record.owner.investor_name], record:, on: link.created_at.to_date }
  end

  # A task's assignee named in the other system → the firm's active user (via the same matcher)
  def resolve_assignee(connection, attrs)
    return attrs unless attrs[:assignee_external_id].present? || attrs[:assignee_name].present?

    assignee = if attrs[:assignee_external_id].present?
                 IntegrationSenderMatcher.call(connection, attrs[:assignee_external_id]).first
               else
                 named = connection.entity.employees.active.where("LOWER(first_name) = ? OR LOWER(CONCAT(first_name, ' ', last_name)) = ?",
                                                                  attrs[:assignee_name].downcase, attrs[:assignee_name].downcase).limit(2).to_a
                 named.first if named.size == 1
               end
    attrs.merge(assignee:)
  end

  def refuse(provider, connection, user, reason, email: nil)
    message = IntegrationCaptureMessages.text(reason, system: provider.label, email:, firm: connection&.entity&.name)
    IntegrationCaptureFiler.log(connection, user, "skipped", run_reason(reason, email, message), nil) if connection
    CaptureReply.of(:refused, message:)
  end

  # E8 — Activity says why in short words
  def run_reason(reason, email, message)
    reason == :no_user ? "no CapHive user for #{email}" : message
  end
end
