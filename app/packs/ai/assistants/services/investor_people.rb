# frozen_string_literal: true

# The people at our investors: who has access, who gets our emails, who was told about a call, what an investor can see, and which of our own
# team may approve access (investor_people).
#
# Why it exists (Dec 27, 2026): no lookup read the contacts of an investor. "How many investors have ever signed in" and "if we email Fund I, who
# gets it" had no answer, and investors_without_login could only say who is left out.
#
# For company admins only, by the rule of the All Stakeholder Access screen (InvestorAccessPolicy#index?). InvestorAccess's list scope is not
# enough: it hands every row to staff who may not open that screen.
#
# This class checks who asks and what about, and answers the view of people itself. The others: InvestorEmailReach (gets_email),
# InvestorNoticesSent (notices), InvestorSharedThings (can_see), FirmTeamAccess (our_team). The contacts are read by InvestorContacts.
class InvestorPeople
  class Refused < StandardError; end

  VIEWS = %w[people gets_email notices can_see our_team].freeze
  STATUSES = %w[waiting not_approved never_signed_in cannot_sign_in email_off].freeze
  WAITING = "waiting for approval"
  NOT_APPROVED = "not approved"
  NO_CONTACT = "no contact on record"
  APPROVING = "Approving a contact lets them sign in, see what is shared with that investor, and starts their emails. A company admin does it on the investor's Users tab"
  MAX_ROWS = 500
  MAX_NAMES = 25
  # A firm's own fields on a contact, by the names lp_crm:seed_custom_fields gives them => what they are called here
  CONTACT_FIELDS = { "designation" => :job_title, "poc_role" => :role, "primary_contact" => :main_contact }.freeze

  # The screen's own rule. An investor's own admin is a company admin too, of another company
  def self.open_to?(user) = !user.curr_role_investor? && Pundit.policy(user, InvestorAccess).index?

  def self.yes_no(value) = value ? "yes" : "no"

  # "A; B; C and 4 more"
  def self.names(list)
    list = list.uniq
    list.size > MAX_NAMES ? "#{list.first(MAX_NAMES).join('; ')} and #{list.size - MAX_NAMES} more" : list.join("; ").presence
  end

  # The rows, saying so when there are more than are given
  def self.cut(rows)
    rows.size > MAX_ROWS ? { limited: true, rows_matching: rows.size, rows: rows.first(MAX_ROWS) } : { rows: }
  end

  def initialize(user:, view: nil, fund_id: nil, capital_call_id: nil, capital_distribution_id: nil, investor_id: nil, investor_name: nil, person_name: nil,
                 status: nil, topic: nil, added_from: nil, added_to: nil)
    @user = user
    @view = view.presence || "people"
    @asked = { "Fund" => fund_id, "CapitalCall" => capital_call_id, "CapitalDistribution" => capital_distribution_id }.compact_blank
    @who = { investor_id: investor_id.presence, investor_name:, person_name: }
    @status = status.presence
    @topic = topic.presence
    @from = added_from.presence
    @to = added_to.presence
  end

  # @return [Hash] { rows: [...] } with its counts beside them, or { error: }
  def call
    # Checked here too: the lookup is not offered to anybody else, but nothing else should depend on that
    raise Refused, "Who has access is shown to company admins only, as on the All Stakeholder Access screen." unless self.class.open_to?(@user)

    check_words
    find_records
    send(:"#{@view}_view")
  rescue Refused => e
    { error: e.message }
  end

  private

  def check_words
    [[@view, VIEWS], [@status, STATUSES], [@topic, InvestorAccess::NOTIFICATION_TOPICS.keys]].each do |given, allowed|
      raise Refused, "`#{given}` is not one of: #{allowed.join(', ')}." if given && allowed.exclude?(given)
    end
    @from, @to = [@from, @to].map { |day| day && Date.iso8601(day) }
    # Refused, not ignored: the answer would read as the filtered one
    raise Refused, "status cannot_sign_in takes no added_from or added_to." if @status == "cannot_sign_in" && (@from || @to)
    raise Refused, "status, added_from and added_to go with view people only." if @view != "people" && (@status || @from || @to)
    raise Refused, "added_from is after added_to." if @from && @to && @from > @to
  rescue Date::Error
    raise Refused, "Dates are written YYYY-MM-DD."
  end

  # The fund, call or distribution named: each must be one this user may open
  def find_records
    raise Refused, "Give one of fund_id, capital_call_id and capital_distribution_id, not several." if @asked.size > 1

    type, id = @asked.first
    return unless type

    record, message = McpRecordLookup.find(@user, type, id)
    raise Refused, message unless record

    @event = record unless type == "Fund"
    @fund = type == "Fund" ? record : record.fund
  end

  def contacts = @contacts ||= InvestorContacts.new(user: @user, fund_id: @fund&.id, **@who)

  def gets_email_view = InvestorEmailReach.new(user: @user, contacts:, fund: @fund, event: @event, topic: @topic).call

  def notices_view
    raise Refused, "For who was told, give capital_call_id or capital_distribution_id." unless @event

    InvestorNoticesSent.new(user: @user, contacts:, event: @event).call
  end

  def can_see_view = InvestorSharedThings.new(user: @user, contacts:, fund: @fund).call

  def our_team_view = FirmTeamAccess.new(user: @user).call

  # ---- The people ------------------------------------------------------------------------------------------------------------------------

  def people_view
    return cannot_sign_in if @status == "cannot_sign_in"

    # The counts are of everybody asked about, never of the filtered rows: "0 have ever signed in" under never_signed_in would be read as a fact
    people = contacts.people
    matching = people.select { |person| wanted?(person) }
    rows = matching.map { |person| row(person) } + without_contact_rows
    { matching: (tally(matching) if filtered?), everybody_outside: everybody(people), own_contacts: counts(people.reject(&:advisor)), advisors: counts(people.select(&:advisor)), who_has_signed_in: signed_in(people), what_approving_does: (APPROVING if people.any? { |person| !person.approved }), **missing_contacts,
      job_title_and_main_contact: (contact_fields.empty? ? "not recorded: this firm has no such fields on its contacts" : nil), **self.class.cut(rows) }.compact
  end

  # investors_without_login's own answer: nobody at the investor itself can sign in, and why
  def cannot_sign_in
    # A name that matches nobody is refused, not answered with "everybody can sign in"
    contacts.investors if contacts.named?
    rows = InvestorsWithoutLogin.new(user: @user, fund_id: @fund&.id, investor_name: @who[:investor_name]).call
    raise Refused, rows[:error] if rows.is_a?(Hash)

    # Named by id or by a person (the page the user is on names the investor by id)
    rows = rows.select { |row| contacts.investors.key?(row[:view_link].split("/").last.to_i) } if @who[:investor_id] || @who[:person_name].present?
    { investors_nobody_can_sign_in_for: rows.size, not_looked_at:, **self.class.cut(rows) }.compact
  end

  # Only investors with a commitment are in that list. One asked for by name and outside it read as "they can sign in"
  def not_looked_at
    return unless contacts.named?

    outside = contacts.investors.values.reject(&:committed?)
    return if outside.empty?

    empty = without_contact.map(&:name)
    outside.map { |investor| "#{investor.name} has no commitment, so it is not in this list#{': it has no contact on record, so nobody there can sign in' if empty.include?(investor.name)}" }
           .first(MAX_NAMES).join("; ")
  end

  def wanted?(person)
    return false if (@from && person.added_on < @from) || (@to && person.added_on > @to)

    case @status
    when "waiting" then person.access == WAITING
    when "not_approved" then !person.approved
    when "never_signed_in" then !person.signed_in
    when "email_off" then !person.email_enabled
    else true
    end
  end

  def filtered? = [@status, @from, @to].any?

  # How many the filter found
  def tally(people)
    advisors, own = people.partition(&:advisor)
    { own_contacts: own.map(&:user_id).uniq.size, advisors: advisors.map(&:user_id).uniq.size, investors: investors_of(people) }
  end

  def row(person)
    waiting = person.access == WAITING
    { investor: person.investor.name, category: person.investor.category, person: person.name, kind: person.advisor ? "advisor" : "own contact",
      advisor_firm: (contacts.firms[person.firm_id] if person.advisor), access: person.access, added_on: person.added_on.iso8601,
      days_waiting: ((Time.zone.today - person.added_on).to_i if waiting), access_given_by: contacts.givers[person.given_by_id] || "not recorded",
      account: account(person), ever_signed_in: self.class.yes_no(person.signed_in), email: person.email_enabled ? "on" : "off", topics: person.topics.presence || "all",
      copies_to_others: self.class.yes_no(person.copied), whatsapp: self.class.yes_no(person.whatsapp), **own_fields(person), view_link: "/investors/#{person.investor.id}" }
  end

  def account(person)
    return "switched off" unless person.active

    person.locked ? "locked for now; it unlocks by itself" : "active"
  end

  # Job title, role and main contact, where this firm keeps them. Never the notes about a person
  def own_fields(person)
    contact_fields.to_h do |field|
      value = person.custom[field].presence
      value = self.class.yes_no(ActiveModel::Type::Boolean.new.cast(value)) if field == "primary_contact"
      [CONTACT_FIELDS[field], value || "not recorded"]
    end
  end

  def contact_fields
    @contact_fields ||= FormCustomField.joins(:form_type).where(form_types: { entity_id: @user.entity_id, name: "InvestorAccess" }, name: CONTACT_FIELDS.keys).distinct.pluck(:name) & CONTACT_FIELDS.keys
  end

  # "How many people outside the firm can get in?" in one figure: contacts and advisors, the contact of our own money in the fund too
  def everybody(people)
    { people: people.map(&:user_id).uniq.size, approved: people.select(&:approved).map(&:user_id).uniq.size, waiting_for_approval_only: (people.map(&:user_id) - people.select(&:approved).map(&:user_id)).uniq.size }
  end

  # A person at several investors is one person, and each investor counts once
  def counts(people)
    approved = people.select(&:approved)
    { people: people.map(&:user_id).uniq.size, investors: investors_of(people), approved_people: approved.map(&:user_id).uniq.size, waiting_for_approval: people.count { |person| person.access == WAITING },
      investors_ever_signed_in: investors_of(people.select(&:signed_in)), people_approved_and_never_signed_in: approved.reject(&:signed_in).map(&:user_id).uniq.size,
      investors_approved_and_never_signed_in: investors_of(approved) - investors_of(approved.select(&:signed_in)) }
  end

  def investors_of(people) = people.map { |person| person.investor.id }.uniq.size

  def signed_in(people)
    self.class.names(people.select(&:signed_in).map { |person| "#{person.name}#{' (our own money in the fund, not an outside investor)' if person.investor.ours?}" }) || "nobody"
  end

  # The investors with nobody on record at all, which no row of people can show
  def without_contact = @without_contact ||= contacts.investors.values.reject { |investor| contacts.by_investor.key?(investor.id) }

  def missing_contacts
    companies, investors = without_contact.partition(&:portfolio_company?)
    all_companies = contacts.investors.values.count(&:portfolio_company?)
    investors = investors.select(&:committed?)
    { investors_with_nobody_on_record: (self.class.names(investors.map(&:name)) if investors.any?),
      portfolio_companies_with_no_contact: ("#{companies.size} of #{all_companies}: #{self.class.names(companies.map(&:name))}" if companies.any?) }
  end

  # One company without a contact, or all of them: the same question has another answer
  def all_companies_note
    @all_companies_note ||= begin
      companies = Pundit.policy_scope!(@user, ::Investor).unscope(:order).where(category: "Portfolio Company")
      ids = companies.distinct.pluck(:id)
      with = InvestorAccess.where(investor_id: ids).unscope(:order).distinct.count(:investor_id)
      with.zero? && ids.many? ? " The same is true of all #{ids.size} portfolio companies." : " #{with} of the #{ids.size} portfolio companies have one."
    end
  end

  # Asked for by name: said in a row, or an empty list would read as "not found"
  def without_contact_rows
    return [] unless (@who[:investor_id] || @who[:investor_name].present?) && !filtered?

    without_contact.map do |investor|
      note = investor.portfolio_company? ? "Nobody to send a KPI reminder to: it is refused until a contact is added and approved.#{all_companies_note}" : "Nobody here can sign in or be emailed until a contact is added and approved."
      { investor: investor.name, category: investor.category, person: nil, kind: nil, access: NO_CONTACT, ever_signed_in: nil, note:, view_link: "/investors/#{investor.id}" }
    end
  end
end
