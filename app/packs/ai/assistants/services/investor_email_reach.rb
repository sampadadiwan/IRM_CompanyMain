# frozen_string_literal: true

# If we email the investors of a fund, a call or a distribution, who gets it, who is missed and why (investor_people, view gets_email).
#
# Who gets it is the app's own rule, not a copy of it: Investor.subscriber_user_map, which the notices themselves are sent by. It checks each
# person's own right to the fund, so it is run once for each fund and never for each investor. Then the contact's Email Enabled switch, which
# that rule leaves out and the mail delivery checks last (NotificationExtensions#email_enabled).
#
# What stops every email is said first: a list of names means nothing while the firm is in sandbox or the call is not approved.
class InvestorEmailReach
  # Which emails a call's or a distribution's notice is
  TOPICS = { "CapitalCall" => "CapitalCall", "CapitalDistribution" => "Distribution" }.freeze
  # Contacts checked in one answer about every fund at once: beyond this, one fund is asked for
  MAX_CHECKS = 600

  # One investor in one fund. people: the contacts who get the email. copies: how many notices each of them gets
  Reach = Struct.new(:fund, :investor, :people, :copies, :held_back, keyword_init: true) do
    def emails = held_back ? 0 : people.size * copies
    def reached? = emails.positive?
    def only_advisor? = reached? && people.all?(&:advisor)
  end

  # @param contacts [InvestorContacts] the investors asked about
  # @param fund [Fund, nil] nil for every fund the user may see
  # @param event [CapitalCall, CapitalDistribution, nil] the notice asked about
  # @param topic [String, nil] one of InvestorAccess::NOTIFICATION_TOPICS
  def initialize(user:, contacts:, fund: nil, event: nil, topic: nil)
    @user = user
    @contacts = contacts
    @fund = fund
    @event = event
    @topic = topic || TOPICS[event&.class&.name]
  end

  def call
    raise InvestorPeople::Refused, "Funds are not open to this user, so who gets a fund's emails cannot be shown." unless McpAreas.open?(@user, "funds")

    head = { what_stops_every_email: stops.presence || "nothing", sandbox: InvestorPeople.yes_no(NoticeKeeping.sandbox?(firm)), about_emails: @topic || "any topic" }
    # Said even then: sandbox and WhatsApp do not depend on the fund
    return head.merge(whatsapp: whatsapp_switches, note: "There are too many contacts to check every fund at once. Give a fund_id for who gets its emails.", rows: []) if too_many?

    { **head, **totals, whatsapp: whatsapp_switches.merge(investors_who_get_our_notices_on_it: whatsapp_reach), by_fund: (by_fund if funds.size > 1), **InvestorPeople.cut(reach.map { |one| row(one) }) }.compact
  end

  private

  def firm = @firm ||= @fund ? @fund.entity : @user.entity

  def stops = [NoticeKeeping.sandbox_note(firm), *event_stops].compact

  def event_stops
    case @event
    when CapitalCall
      [("The call is not approved, so no notice goes out." unless @event.approved), ("The call is set not to send its notice to investors." unless @event.send_call_notice_flag)]
    when CapitalDistribution
      [("The distribution is not approved, so no notice goes out." unless @event.approved), ("The distribution is set not to send notices when payments complete." unless @event.send_notification_on_complete)]
    else []
    end
  end

  # ---- Funds and their investors -----------------------------------------------------------------------------------------------------------

  def funds
    @funds ||= @fund ? [@fund] : Pundit.policy_scope!(@user, Fund).unscope(:order).where(id: committed.map(&:first).uniq, snapshot: false).order(:name).to_a.uniq
  end

  # [fund id, investor id] of every commitment asked about
  def committed = @committed ||= @contacts.investors.values.flat_map { |investor| investor.fund_ids.map { |fund_id| [fund_id, investor.id] } }

  def investors_in(fund) = committed.filter_map { |fund_id, investor_id| investor_id if fund_id == fund.id }

  def too_many? = funds.size > 1 && funds.sum { |fund| investors_in(fund).sum { |id| @contacts.by_investor.fetch(id, []).count(&:approved) } } > MAX_CHECKS

  def reach = @reach ||= funds.flat_map { |fund| reach_in(fund) }

  # The one run of the app's own rule for this fund. An empty topic matches every contact, whatever they are set to take
  def reach_in(fund)
    ids = notices_by_investor ? notices_by_investor.keys & @contacts.investors.keys : investors_in(fund)
    allowed = Investor.subscriber_user_map(records.values_at(*ids).compact, fund, tag: @topic.to_s).transform_values { |users| users.to_set(&:id) }
    remember(fund, allowed)
    ids.map { |id| @contacts.investors[id] }.sort_by(&:name).map do |investor|
      people = @contacts.by_investor.fetch(investor.id, []).select { |person| person.email_enabled && allowed[investor.id]&.include?(person.user_id) }
      Reach.new(fund:, investor:, people:, copies: notices_by_investor ? notices_by_investor[investor.id].size : 1, held_back: held_back(investor))
    end
  end

  def records = @records ||= Investor.where(id: @contacts.investors.keys).index_by(&:id)

  # [fund id, investor id] => who the rule lets through, for saying why the others are missed
  def remember(fund, allowed) = allowed.each { |investor_id, users| (@allowed ||= {})[[fund.id, investor_id]] = users }

  # ---- A call's or a distribution's own notices: one for each folio ------------------------------------------------------------------------

  # investor id => [notice record id, commitment id] of each of its folios; nil when a fund is asked about
  def notices_by_investor
    return unless @event

    @notices_by_investor ||= begin
      klass, key = @event.is_a?(CapitalCall) ? [CapitalRemittance, :capital_call_id] : [CapitalDistributionPayment, :capital_distribution_id]
      seen = klass.where(id: Pundit.policy_scope!(@user, klass).unscope(:order).reselect(klass.arel_table[:id])).where(key => @event.id)
      seen.pluck(:investor_id, :id, :capital_commitment_id).group_by(&:first).transform_values { |found| found.map { |_investor, id, commitment| [id, commitment] } }
    end
  end

  # Why this investor's notice would not go out though somebody there could get it
  def held_back(investor)
    return unless @event

    mine = notices_by_investor[investor.id]
    return "its commitment has Skip Doc Gen set to Yes" if mine.all? { |_id, commitment| skipped.include?(commitment) }

    "its notice document is waiting for approval" if mine.all? { |id, _commitment| unapproved_notices.include?(id) }
  end

  def skipped = @skipped ||= CapitalCommitment.skip_doc_gen_ids(CapitalCommitment.where(id: notices_by_investor.values.flatten(1).map(&:last))).to_set

  # CapitalRemittance#notification_blocked_reasons' own check, in one read
  def unapproved_notices
    @unapproved_notices ||= if @event.is_a?(CapitalCall)
                              Document.where(owner_type: "CapitalRemittance", owner_id: notices_by_investor.values.flatten(1).map(&:first), owner_tag: "Generated", approved: false).distinct.pluck(:owner_id).to_set
                            else
                              Set.new
                            end
  end

  # ---- What is said ------------------------------------------------------------------------------------------------------------------------

  def row(one)
    { investor: one.investor.name, fund: one.fund.name, gets_email: InvestorPeople.yes_no(one.reached?), who_gets_it: InvestorPeople.names(one.people.map { |person| named(person) }), emails: one.emails,
      only_through_advisor: InvestorPeople.yes_no(one.only_advisor?), who_does_not_and_why: missed(one), view_link: "/investors/#{one.investor.id}" }
  end

  def named(person) = "#{person.name}#{' (advisor)' if person.advisor}#{" (takes only: #{person.topics})" if @topic.nil? && person.topics.present?}"

  def missed(one)
    others = @contacts.by_investor.fetch(one.investor.id, []) - one.people
    said = others.map { |person| "#{named(person)}: #{why_missed(one, person)}" }
    said << "no contact and no advisor on record" if one.people.empty? && others.empty?
    said << one.held_back if one.held_back
    said.join("; ").presence
  end

  def why_missed(one, person)
    return "access is #{person.access}" unless person.approved
    return "takes only #{person.topics} emails" unless person.takes?(@topic)
    return "email is turned off" unless person.email_enabled

    (@allowed || {})[[one.fund.id, one.investor.id]]&.include?(person.user_id) ? "not sent" : "cannot open this fund"
  end

  # An investor in two funds, and an advisor of three investors, are each counted once; emails are counted one by one
  def totals
    reached = reach.select(&:reached?)
    investors = reach.map(&:investor).uniq
    covered = reached.map(&:investor).uniq
    # Only through an advisor wherever it is reached at all
    advised = covered.select { |investor| reached.select { |one| one.investor == investor }.all?(&:only_advisor?) }
    { investors_asked_about: investors.size, investors_reached: covered.size, people: reached.flat_map(&:people).map(&:user_id).uniq.size, emails: reach.sum(&:emails),
      reached_only_through_an_advisor: { investors: advised.size, names: InvestorPeople.names(advised.map(&:name)) }.compact,
      nobody_gets_it_for: { investors: (investors - covered).size, names: InvestorPeople.names((investors - covered).map(&:name)) }.compact }
  end

  def by_fund
    reach.group_by(&:fund).map { |fund, same| { fund: fund.name, investors: same.size, investors_reached: same.count(&:reached?), people: same.select(&:reached?).flat_map(&:people).map(&:user_id).uniq.size, emails: same.sum(&:emails) } }
  end

  # ---- WhatsApp: the firm's switch, a message in the template, and the person's own switch and number, all three -----------------------------

  def whatsapp_switches
    @whatsapp_switches ||= { firm_switch: firm.permissions.enable_whatsapp? ? "on" : "off", templates_with_a_whatsapp_message: CustomNotification.where(entity_id: firm.id, enabled: true).where.not(whatsapp: [nil, ""]).count }
  end

  def whatsapp_reach
    return 0 if whatsapp_switches[:firm_switch] == "off" || whatsapp_switches[:templates_with_a_whatsapp_message].zero?

    reach.select { |one| @contacts.by_investor.fetch(one.investor.id, []).any? { |person| person.whatsapp && (@allowed || {})[[one.fund.id, one.investor.id]]&.include?(person.user_id) } }.map(&:investor).uniq.size
  end
end
