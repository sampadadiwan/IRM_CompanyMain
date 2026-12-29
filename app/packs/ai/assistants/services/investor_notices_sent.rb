# frozen_string_literal: true

# Who was told about a capital call or a distribution (investor_people, view notices): a row for each folio, from the notices on record.
#
# "Marked sent" is a tick on the folio, and a person can set it by hand: it is never proof that somebody was told. The notices themselves are
# the proof, and they are deleted after the firm's keeping time (NoticeKeeping), so for an old call nothing can be said either way.
class InvestorNoticesSent
  TOLD = "told"
  NO_RECORD = "marked sent, but there is no record that anyone was told"
  NOT_SENT = "not sent"

  Folio = Struct.new(:id, :investor_id, :name, :marked, keyword_init: true)
  Notice = Struct.new(:folio_id, :user_id, :emailed, :bounced, :skipped, :sent_on, keyword_init: true)

  # @param event [CapitalCall, CapitalDistribution] one the user may open
  def initialize(user:, contacts:, event:)
    @user = user
    @contacts = contacts
    @event = event
    @call = event.is_a?(CapitalCall)
  end

  def call
    rows = folios.map { |folio| row(folio) }
    firm = @event.entity
    { about: @call ? @event.name : @event.title, notice_date: day&.iso8601, set_to_notify_investors: InvestorPeople.yes_no(notifies?), marked_sent: folios.count(&:marked), folios: folios.size,
      not_marked_sent: InvestorPeople.names(folios.reject(&:marked).map { |folio| investor_name(folio) }), folios_with_a_notice_on_record: rows.count { |row| row[:what_happened] == TOLD },
      too_old_to_tell: InvestorPeople.yes_no(too_old?), notices_are_kept_for_months: NoticeKeeping.months(firm), notices_kept_since: NoticeKeeping.kept_since(firm).iso8601,
      # Whether it was on when these were sent is not recorded beside them
      sandbox_today: NoticeKeeping.sandbox_note(firm), **InvestorPeople.cut(rows) }.compact
  end

  private

  def day = @call ? (@event.call_date || @event.due_date) : @event.distribution_date
  def notifies? = @call ? @event.send_call_notice_flag : @event.send_notification_on_complete
  def too_old? = NoticeKeeping.too_old?(@event.entity, day || @event.created_at)
  def record_class = @call ? CapitalRemittance : CapitalDistributionPayment
  def investor_name(folio) = @contacts.investors[folio.investor_id].name

  def folios
    @folios ||= begin
      seen = record_class.where(id: Pundit.policy_scope!(@user, record_class).unscope(:order).reselect(record_class.arel_table[:id]))
      seen.where((@call ? :capital_call_id : :capital_distribution_id) => @event.id, investor_id: @contacts.investors.keys)
          .pluck(:id, :investor_id, :folio_id, :notification_sent).map { |id, investor_id, name, marked| Folio.new(id:, investor_id:, name:, marked: marked ? true : false) }
          .sort_by { |folio| [investor_name(folio), folio.name.to_s] }
    end
  end

  def row(folio)
    sent = notices.fetch(folio.id, [])
    { investor: investor_name(folio), folio_id: folio.name, notice_marked_sent: InvestorPeople.yes_no(folio.marked), what_happened: what_happened(folio, sent),
      who_was_told: InvestorPeople.names(sent.filter_map { |notice| people[notice.user_id] }), emails_sent: sent.count(&:emailed), emails_bounced: sent.count(&:bounced),
      not_emailed_because: sent.filter_map(&:skipped).uniq.join("; ").presence, last_notice_on: sent.map(&:sent_on).max&.iso8601, view_link: "/#{record_class.model_name.route_key}/#{folio.id}" }
  end

  def what_happened(folio, sent)
    return TOLD if sent.any?
    return NOT_SENT unless folio.marked

    too_old? ? NoticeKeeping::TOO_OLD : NO_RECORD
  end

  # folio => every notice and reminder about it sent to people outside the firm. Our own staff can be told about a folio too: they are not the investor
  def notices = @notices ||= on_record.select { |notice| people.key?(notice.user_id) }.group_by(&:folio_id)

  def on_record
    @on_record ||= Pundit.policy_scope!(@user, Noticed::Notification).unscope(:order).joins(:event)
                         .where(noticed_events: { record_type: record_class.polymorphic_name, record_id: folios.map(&:id) }, recipient_type: "User")
                         .pluck("noticed_events.record_id", :recipient_id, :email_sent, :bounced_at, :skip_reason, :created_at).map do |id, user_id, emailed, bounced, skipped, at|
      Notice.new(folio_id: id, user_id:, emailed: emailed ? true : false, bounced: bounced.present?, skipped: skipped.presence, sent_on: at.to_date)
    end
  end

  # user id => name, of those told who are not the firm's own staff
  def people
    @people ||= User.where(id: on_record.map(&:user_id).uniq).where.not(entity_id: @event.entity_id).pluck(:id, :first_name, :last_name)
                    .to_h { |id, first, last| [id, "#{first} #{last}".strip] }
  end
end
