# frozen_string_literal: true

# Saves an email SendGrid posted: once per record or firm it was addressed to, with its files, either on its
# record or waiting in Needs Filing. A repeat of the same email changes nothing.
# Design: openspec/changes/smart-email-filing/design.md#-save-the-email
class InboundEmailReceive
  def self.call(params)
    new(InboundEmail.new(params)).call
  end

  def initialize(email)
    @email = email
  end

  # The emails saved now; empty when it was ignored, unknown or already here
  def call
    # X5 — Error case: an out-of-office reply is not worth keeping
    if @email.automatic?
      Rails.logger.info "[EmailFiling] automatic reply ignored"
      return []
    end

    routes = InboundEmailRoute.for(@email)
    # X3 — Error case: nobody uses this address. Accepted, or SendGrid would send it again for days
    Rails.logger.warn "[EmailFiling] no firm or record uses this address: not saved" if routes.empty?

    routes.filter_map { |route| receive(route) }
  end

  private

  def receive(route)
    # One unit: if the files can't be stored the email isn't either, and SendGrid's retry starts clean
    incoming = one_at_a_time(route.entity) do
      # E7 — Edge case: the same email delivered twice
      next if already_saved?(route)

      build(route, destination_for(route)).tap do |email|
        email.save!
        email.save_attachments(@email.params)
      end
    end
    confirm(incoming) if incoming
    incoming
  rescue ActiveRecord::RecordNotUnique
    # Two deliveries at the same moment: the other one saved it
    nil
  end

  # Two deliveries of one email can overlap, and the unique index can't stop a second WAITING copy (its owner is
  # NULL). So a firm's emails are saved one at a time, in a transaction. The lock is on the settings row and not the
  # firm's own: every insert that refers to the firm would wait for that one.
  def one_at_a_time(entity, &)
    setting = entity.entity_setting
    setting ? setting.with_lock(&) : IncomingEmail.transaction(&)
  end

  # H7, H8 — Happy path: tell the staff member where it went, once the email and its files are saved.
  # E16 — nobody else is told. Nor is anyone while the webhook is unverified, when the sender is only a claim (X4).
  #   openspec/changes/smart-email-filing/business-rules.md#3-confirmations--phase-2
  def confirm(incoming)
    IncomingEmailConfirmationJob.perform_later(incoming.id) if incoming.sender_user_id && EmailFiling.enabled?
  end

  # A record's address: once on that record. The firm's address: once in the firm, wherever it was filed since
  def already_saved?(route)
    saved = IncomingEmail.where(entity_id: route.entity.id, internet_message_id: @email.message_id)
    saved = saved.where(owner_type: route.owner.class.base_class.name, owner_id: route.owner.id) if route.kind == :record
    saved.exists?
  end

  def destination_for(route)
    # The firm's address: look for the record
    return FirmEmailMatch.call(entity: route.entity, email: @email) if route.kind == :firm

    sender = FirmEmailMatch.verified_staff(route.entity, @email)
    # X4 — with verification off a record's address does not file by itself either
    return FirmEmailMatch::Result.new(reason: "filing_off", suggested: [route.owner], sender:) if route.kind == :record && !EmailFiling.enabled?

    FirmEmailMatch::Result.new(owner: route.owner, reason: route.reason, suggested: route.suggested, sender:)
  end

  def build(route, destination)
    IncomingEmail.new(
      entity: route.entity,
      owner: destination.owner,
      sender_user: destination.sender,
      filing_reason: destination.reason,
      filing_suggestions: suggestions(destination.suggested),
      forwarded_from: @email.forwarded_from&.truncate(255),
      from: @email.field(:from).truncate(255),
      # The address that brought it here first: with a BCC it is not in the To line at all
      to: [route.address, @email.field(:to)].uniq.join(", ").truncate(1000),
      cc_emails: @email.field(:cc).presence,
      subject: @email.subject.truncate(255),
      body: @email.body,
      message_id: @email.message_id,
      # The key the Outlook and Gmail add-ins look for, so an email filed here is not offered to be filed again
      internet_message_id: @email.message_id,
      received_at: Time.current
    )
  end

  # Only the types the list can offer; type and id, never a name, so a rename or a lost access shows correctly
  def suggestions(records)
    Array(records).filter_map do |record|
      type = EmailFiling.type_of(record)
      { "type" => type, "id" => record.id } if type
    end.uniq.presence
  end
end
