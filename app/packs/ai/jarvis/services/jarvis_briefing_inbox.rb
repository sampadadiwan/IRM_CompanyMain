# frozen_string_literal: true

# One user's briefing (add-jarvis-wow D61, D62, card ③): the events the 15-minute sweep noted that this user has not heard, turned
# into lines AS THE USER. The events are bare references; each subject is loaded through the user's own Pundit scope (one query per
# kind) and its figures are read now, so a record the user cannot open is never listed or counted (E413, X404), a switched-off kind
# or a deleted record drops out (E414), and a call collected since the sweep shows today's outstanding, not the one at midnight.
#
# "Heard" is one marker per user: the newest `jarvis_sessions.briefed_through` (set when Brief me reads the briefing or Dismiss is
# pressed), never older than 7 days (E415).
#
# Item: { kind:, label:, path:, at:, figures: { "outstanding" => "₹3,00,00,000.00", ... }, row: {uniform columns for the table/model} }
#
# @see openspec/changes/add-jarvis-wow/design.md (D61, D62, card ③), lld.md (Method Contracts, Queries)
class JarvisBriefingInbox
  LIST = 20
  SPOKEN = 5
  READ_LIMIT = 100
  KIND_ORDER = JarvisBriefingKinds::ALL
  DOC_OWNERS = JarvisBriefingKinds::DOC_OWNERS
  KIND_WORDS = { "call_overdue" => "Overdue call", "kyc_expired" => "Expired KYC", "payment_large" => "Large payment",
                 "documents_added" => "Documents added" }.freeze
  # Unpaid means anything but these (CapitalRemittance#set_status)
  PAID_STATUSES = %w[Paid Overpaid].freeze

  class << self
    # @param user [User]
    # @param limit [Integer] lines kept (the card lists LIST)
    # @return [Hash] { since:, through:, total:, items: [...], more: Integer } - through is the newest event time in the whole set
    def for(user, limit: LIST)
      since = since_for(user)
      events = events_for(user, since)
      items = KIND_ORDER.flat_map { |kind| items_of(kind, events.select { |event| event.kind == kind }, user, since) }
      { since:, through: items.pluck(:at).max, total: items.size, items: items.first(limit), more: [items.size - limit, 0].max }
    end

    # E415 — the newest heard time of any of the user's sessions, never older than the 7-day window
    # @return [Time]
    def since_for(user)
      floor = Time.current - JarvisBriefingEvent::RETENTION
      [JarvisSession.where(user_id: user.id).maximum(:briefed_through), floor].compact.max
    end

    # Brief me read it, or Dismiss was pressed: the marker only moves forward, and a time before the marker or in the future is
    # refused (a forged far-future value must not hide events past the window, X403)
    # @raise [ArgumentError] through outside [marker, now]
    def mark_heard(session, through)
      marker = since_for(session.user)
      raise ArgumentError, "through must be between #{marker.iso8601} and now" if through.nil? || through < marker || through > Time.current

      session.update_column(:briefed_through, [session.briefed_through, through].compact.max)
    end

    private

    # Only the kinds the firm has on today, newer than the marker; at most READ_LIMIT, newest first. The firm is the user's own (X404).
    def events_for(user, since)
      kinds = JarvisHouseRule.where(entity_id: user.entity_id).pick(:briefing_kinds)
      kinds = Array(kinds) & KIND_ORDER
      return [] if kinds.empty?

      JarvisBriefingEvent.where(entity_id: user.entity_id, kind: kinds).where("occurred_at > ?", since)
                         .order(occurred_at: :desc).limit(READ_LIMIT).to_a
    end

    def items_of(kind, events, user, _since)
      return [] if events.empty?

      send(kind, events, user)
    end

    def money(cents, currency)
      ApplicationController.helpers.money_to_currency(Money.new(cents, currency.presence || "INR"), {})
    end

    def stamp(time)
      "#{I18n.l(time.to_date)} #{time.strftime('%H:%M')}"
    end

    def row(kind, item:, at:, outstanding: nil, owed_by: nil, paid: nil)
      { "kind" => KIND_WORDS.fetch(kind), "item" => item, "outstanding" => outstanding, "owed_by" => owed_by, "paid" => paid, "when" => stamp(at) }
    end

    def paths = Rails.application.routes.url_helpers

    # E413 — the call through the user's own scope; "owed by" counts the remittances still unpaid (also scoped)
    def call_overdue(events, user)
      calls = Pundit.policy_scope!(user, CapitalCall).where(id: events.map(&:subject_id)).includes(:fund).index_by(&:id)
      # Investors who still owe, by the same rule as `outstanding` (a status reads Pending while money waits to be verified)
      owed = Pundit.policy_scope!(user, CapitalRemittance).where(capital_call_id: calls.keys)
                   .where("(#{CapitalRemittance::OUTSTANDING_CENTS_SQL}) > ?", CapitalRemittance::LATE_ALLOWANCE_CENTS)
                   .group(:capital_call_id).distinct.count(:investor_id)
      still_owed = CapitalRemittance.outstanding_cents_by_call(Pundit.policy_scope!(user, CapitalRemittance).where(capital_call_id: calls.keys))
      events.filter_map do |event|
        call = calls[event.subject_id]
        next unless call

        # The same "outstanding" as Jarvis's lookups: money received and waiting for verification is not owed
        # A call with no remittances issued yet is owed in full: only the call itself says how much (E431)
        left = still_owed.fetch(call.id) { call.call_amount_cents - call.collected_amount_cents }.to_d
        next unless left.positive? # collected since the sweep: no longer news

        money = money(left, call.fund&.currency)
        # A call with no unpaid remittances yet (none issued) still has money outstanding: "owed by 0" read as nonsense (owner, 2026-12-19)
        debtors = owed.fetch(call.id, 0)
        label = "#{call.name} · #{call.fund&.name} overdue · #{money} outstanding#{" · owed by #{debtors} #{'investor'.pluralize(debtors)}" if debtors.positive?}"
        { kind: "call_overdue", label:, path: paths.capital_call_path(call), at: event.occurred_at, figures: { "outstanding" => money },
          row: row("call_overdue", item: "#{call.name} on #{call.fund&.name} is overdue", at: event.occurred_at, outstanding: money, owed_by: owed.fetch(call.id, 0)) }
      end
    end

    def kyc_expired(events, user)
      kycs = Pundit.policy_scope!(user, InvestorKyc).where(id: events.map(&:subject_id)).index_by(&:id)
      events.filter_map do |event|
        kyc = kycs[event.subject_id]
        next unless kyc&.expiry_date && kyc.expiry_date < Time.zone.today # renewed since: dropped

        label = "#{kyc.full_name} KYC expired #{I18n.l(kyc.expiry_date)}"
        { kind: "kyc_expired", label:, path: paths.polymorphic_path(kyc), at: event.occurred_at, figures: {},
          row: row("kyc_expired", item: label, at: event.occurred_at) }
      end
    end

    def payment_large(events, user)
      payments = Pundit.policy_scope!(user, CapitalRemittancePayment).where(id: events.map(&:subject_id))
                       .includes(:fund, capital_remittance: :investor).index_by(&:id)
      events.filter_map do |event|
        payment = payments[event.subject_id]
        next unless payment

        money = money(payment.amount_cents, payment.fund&.currency)
        who = payment.capital_remittance&.investor&.investor_name
        label = "#{who} paid #{money} · #{event.occurred_at.strftime('%H:%M')}"
        { kind: "payment_large", label:, path: paths.capital_remittance_path(payment.capital_remittance_id), at: event.occurred_at, figures: { "paid" => money },
          row: row("payment_large", item: "#{who} paid on #{I18n.l(payment.payment_date)}", at: event.occurred_at, paid: money) }
      end
    end

    # One line per record however many hours it was added in; the count is the user's own view of its documents since the marker
    def documents_added(events, user)
      owners = events.group_by(&:subject_type).slice(*DOC_OWNERS).to_h do |type, list|
        [type, Pundit.policy_scope!(user, type.constantize).where(id: list.map(&:subject_id)).index_by(&:id)]
      end
      counts = document_counts(events, user)
      events.group_by { |event| [event.subject_type, event.subject_id] }.filter_map do |(type, id), list|
        owner = owners.dig(type, id)
        count = counts[[type, id]].to_i
        next unless owner && count.positive?

        label = "#{count} #{'document'.pluralize(count)} added to #{owner_name(owner)}"
        at = list.map(&:occurred_at).max
        { kind: "documents_added", label:, path: paths.polymorphic_path(owner), at:, figures: {}, row: row("documents_added", item: label, at:) }
      end
    end

    def document_counts(events, user)
      oldest = events.map(&:occurred_at).min - 1.hour
      Pundit.policy_scope!(user, Document).where(owner_type: events.map(&:subject_type).uniq & DOC_OWNERS, owner_id: events.map(&:subject_id).uniq)
            .where(created_at: oldest..).group(:owner_type, :owner_id).count
    end

    def owner_name(owner)
      owner.respond_to?(:full_name) ? owner.full_name : owner.name
    end
  end
end
