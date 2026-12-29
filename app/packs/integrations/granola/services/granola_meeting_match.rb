# Whose meeting is it? (card ④, D9) Attendee emails → investors, by the same rule as Smart email filing (FirmEmailMatch):
# an approved contact or the investor's main email; the firm's own people say nothing; one certain answer is filed,
# anything else waits for a person. Only reads. Worked examples H2, H4, H5, E2, E3, E5, E13, E14.
class GranolaMeetingMatch
  Result = Struct.new(:decision, :reason, :investors, :contacts, :author, keyword_init: true)

  MAX_EMAILS = 200

  def self.call(connection, payload) = new(connection, payload).call

  def self.emails(payload)
    Array(payload["attendees"]).filter_map { |a| a["email"].to_s.strip.downcase.presence if a.is_a?(Hash) }.uniq.first(MAX_EMAILS)
  end

  # E5 — the meeting's owner when they work at the firm, else the person who connected Granola; nil when neither does
  def self.author(connection, payload)
    owner = User.find_by(entity_id: connection.entity_id, email: payload.dig("owner", "email").to_s.strip.downcase)
    [owner, connection.connected_by].find { |user| staff?(user, connection.entity_id) }
  end

  def self.staff?(user, entity_id) = user.present? && user.active && user.entity_id == entity_id && !user.curr_role_investor?

  # The attendee this note was with: { investor id => approved contact }
  def self.contacts_for(entity_id, emails)
    InvestorAccess.approved.where(entity_id:, email: emails).order(:id).to_a.uniq(&:investor_id).index_by(&:investor_id)
  end

  def initialize(connection, payload)
    @connection = connection
    @entity_id = connection.entity_id
    @payload = payload
  end

  def call
    emails = self.class.emails(@payload)
    people = emails - User.where(entity_id: @entity_id, email: emails).pluck(:email).map(&:downcase)
    # E2 — Edge case: only the firm's own people
    return result(:ignore, "only_staff") if people.empty?

    contacts = self.class.contacts_for(@entity_id, people)
    investors = firm_investors.where(id: contacts.keys).or(firm_investors.where(primary_email: people))
                              .order(:id).limit(GranolaMeetingStore::MAX_SUGGESTIONS + 1).to_a
    return same_domain(people) if investors.empty?
    # H4 — Happy path: two investors, a person decides
    return result(:review, "several", investors) if investors.many?

    one(investors.first, contacts)
  end

  private

  def one(investor, contacts)
    author = self.class.author(@connection, @payload)
    return result(:review, "no_author", [investor]) unless author

    # E13 — Edge case: the author could not add this note by hand, so it isn't added for them
    note = Note.new(entity_id: @entity_id, user: author, owner: investor)
    return result(:review, "no_access", [investor]) unless Pundit.policy!(author, note).create?

    Result.new(decision: :file, investors: [investor], contacts:, author:)
  end

  # H5 — only the company's domain matches: a suggestion, never a filing. E3 — public mail hosts say nothing
  def same_domain(people)
    domains = people.filter_map { |email| email.split("@").last }.uniq - InvestorEmailMatcher::GENERIC_DOMAINS
    investors = domains.empty? ? [] : firm_investors.where(primary_email_domain: domains).order(:id).limit(GranolaMeetingStore::MAX_SUGGESTIONS).to_a
    investors.any? ? result(:review, "domain_only", investors) : result(:ignore, "nobody_known")
  end

  # E14 — Edge case: not a stakeholder merged into another
  def firm_investors
    Investor.where(entity_id: @entity_id).where.not("investors.investor_name LIKE ?", "%#{EmailFiling::MERGED_AWAY}")
  end

  def result(decision, reason, investors = []) = Result.new(decision:, reason:, investors:, contacts: {}, author: nil)
end
