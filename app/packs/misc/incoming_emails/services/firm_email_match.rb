# frozen_string_literal: true

# Finds the one record an email sent to a firm's address belongs to, or says why it can't. Fixed rules, no
# guessing: anything short of one certain answer waits for a person, with the likely records suggested.
# Only reads. Design: openspec/changes/smart-email-filing/design.md#-find-the-match
class FirmEmailMatch
  Result = Struct.new(:owner, :reason, :suggested, :sender, keyword_init: true)

  # "KYC" as a word of its own, or inside a file name (KYC_form.pdf), but not inside a longer word
  KYC_MENTION = /(?<![a-z])kyc(?![a-z])/i
  MAX_SUGGESTIONS = 5

  def self.call(entity:, email:)
    new(entity, email).call
  end

  # The firm's own person who really sent this, or nil
  def self.verified_staff(entity, email)
    staff = staff_with_address(entity, email.from_address)
    staff if staff && email.verified_sender?
  end

  def self.staff_with_address(entity, address)
    return nil if address.blank?

    user = User.find_by(email: address, entity_id: entity.id)
    user if user&.active && !user.curr_role_investor?
  end

  def initialize(entity, email)
    @entity = entity
    @email = email
  end

  def call
    # 1. Only the firm's own staff can file without a person checking (E5, X1), and only where the webhook
    #    itself is verified (X4)
    @sender = self.class.verified_staff(@entity, @email)
    return waiting(untrusted_reason) if untrusted_reason

    # 2. Exactly one stakeholder on the email, and one the sender may see
    investors = known_investors.to_a
    # E4 — Edge case: only the company's email domain matches: a suggestion, never a filing
    return waiting("no_match") if investors.empty?
    # E3 — Edge case: two stakeholders on the email
    return waiting("many_stakeholders", investors) if investors.many?

    investor = investors.first
    # E6 — Edge case: the sender can't see this stakeholder
    return waiting("no_access", investors) unless may_file?(investor)

    # 3. The stakeholder, or their KYC when the email talks about one
    mentions_kyc? ? match_kyc(investor) : filed(investor, "contact")
  end

  private

  def untrusted_reason
    return "filing_off" unless EmailFiling.enabled?
    return nil if @sender

    # Someone wrote a colleague's address but it is not proven, or it is simply not one of ours
    self.class.staff_with_address(@entity, @email.from_address) ? "not_verified" : "outside_sender"
  end

  # H2 — Happy path: the email mentions a KYC and the stakeholder has one
  def match_kyc(investor)
    kycs = investor.investor_kycs.limit(MAX_SUGGESTIONS + 1).to_a
    # E9 — Edge case: a KYC is mentioned but there is none
    return waiting("no_kyc", [investor]) if kycs.empty?
    # E2 — Edge case: two KYCs
    return waiting("many_kycs", kycs) if kycs.many?
    return waiting("no_access", kycs) unless may_file?(kycs.first)

    filed(kycs.first, "contact_kyc")
  end

  # E8 — a file name counts as much as the subject
  def mentions_kyc?
    [@email.subject, *@email.file_names].any? { |text| text.to_s.match?(KYC_MENTION) }
  end

  # The other people on the email: To, CC and whoever wrote a forwarded one. Not CapHive's own addresses
  # and not the firm's staff. An outside sender is on the email too.
  def people
    @people ||= begin
      addresses = @email.written_to + [@email.forwarded_from, @email.from_address].compact
      addresses = addresses.uniq.reject { |address| address.end_with?("@#{EmailFiling.domain}") }
      # The firm's staff write and receive everything, so they say nothing about who it is about
      addresses - User.where(entity_id: @entity.id, email: addresses).pluck(:email).map(&:downcase)
    end
  end

  # Stakeholders of this firm with an approved contact, or a main email, on this email
  def known_investors
    contacts = InvestorAccess.approved.where(entity_id: @entity.id, email: people).select(:investor_id)
    firm_investors.where(id: contacts).or(firm_investors.where(primary_email: people)).limit(MAX_SUGGESTIONS + 1)
  end

  # Stakeholders whose main email is at the same company. Public mail hosts say nothing (gmail.com)
  def same_domain_investors
    domains = people.filter_map { |address| address.split("@").last }.uniq - InvestorEmailMatcher::GENERIC_DOMAINS
    domains.empty? ? [] : firm_investors.where(primary_email_domain: domains).limit(MAX_SUGGESTIONS).to_a
  end

  def firm_investors
    # Not one merged into another (E34): its contacts moved, its primary email did not
    Investor.where(entity_id: @entity.id).where.not("investors.investor_name LIKE ?", "%#{EmailFiling::MERGED_AWAY}")
  end

  def may_file?(record)
    IncomingEmailPolicy.staff_may_file?(@sender, record)
  end

  def filed(owner, reason)
    Result.new(owner:, reason:, suggested: [], sender: @sender)
  end

  # Without named records, suggest who is on the email, else who shares the company's domain (E4, E5)
  def waiting(reason, records = nil)
    records ||= known_investors.to_a.presence || same_domain_investors
    Result.new(reason:, suggested: records.first(MAX_SUGGESTIONS), sender: @sender)
  end
end
