# frozen_string_literal: true

# The people at the firm's investors: who they are, whether their access is approved, and how they are set to be told things. Read by
# InvestorPeople's views. Everything is read once, narrow columns, whatever the number of people.
#
# No email address, phone number or copied-to address leaves this class: they are turned into yes or no as they are read. Of a sign-in only
# whether there has ever been one is kept, never when, from where or on what.
class InvestorContacts
  Investor = Struct.new(:id, :name, :category, :company_id, :fund_ids, keyword_init: true) do
    def portfolio_company? = category == "Portfolio Company"
    # The firm's own money in its fund
    def ours? = category == "GP"
    def committed? = fund_ids.any?
  end

  Person = Struct.new(:investor, :user_id, :name, :advisor, :approved, :email_enabled, :topics, :copied, :whatsapp, :added_on, :given_by_id, :custom,
                      :active, :locked, :signed_in, :firm_id, keyword_init: true) do
    # As the notice code reads it (InvestorAccess.subscribed_to): no topics means every topic
    def takes?(topic) = topics.blank? || topics.downcase.include?(topic.to_s.downcase)
    def can_sign_in? = approved && active

    def access
      return "approved" if approved

      # A contact can be kept unapproved on purpose, and nothing says which it is: "waiting" is said only where there is money in a fund
      investor.committed? ? InvestorPeople::WAITING : InvestorPeople::NOT_APPROVED
    end
  end

  # @param user [User] a company admin (InvestorPeople checks it)
  # @param fund_id [Integer, nil] only investors with a commitment in this fund
  def initialize(user:, investor_id: nil, investor_name: nil, person_name: nil, fund_id: nil)
    @user = user
    @investor_id = investor_id
    @investor_name = investor_name.presence
    @person_name = person_name.presence
    @fund_id = fund_id
  end

  def named? = [@investor_id, @investor_name, @person_name].any?

  # id => investor, those asked about. Named by a person at them: the investors that person is a contact of
  # @raise [InvestorPeople::Refused] when a name matches nobody
  def investors
    @investors ||= begin
      found = asked_investors
      raise InvestorPeople::Refused, "No investor or company here is called #{@investor_name}." if @investor_name && found.empty?
      raise InvestorPeople::Refused, "That investor was not found." if @investor_id && found.empty?

      if @person_name
        found = found.slice(*everyone(found).select { |person| named_person?(person) }.map { |person| person.investor.id })
        raise InvestorPeople::Refused, "Nobody called #{@person_name} is a contact or an advisor of an investor here." if found.empty?
      end
      found
    end
  end

  # Everybody on these investors, or only the person named
  def people(only_named: true)
    all = everyone(investors)
    only_named && @person_name ? all.select { |person| named_person?(person) } : all
  end

  # investor id => its people, whoever was named
  def by_investor = @by_investor ||= everyone(investors).group_by { |person| person.investor.id }

  # user id => name, for whoever gave the access
  def givers = @givers ||= names_of(::User, people.filter_map(&:given_by_id))

  # company id => name, for the advisers' own firms
  def firms = @firms ||= ::Entity.where(id: people.select(&:advisor).filter_map(&:firm_id).uniq).pluck(:id, :name).to_h

  private

  def names_of(klass, ids) = klass.where(id: ids.uniq).pluck(:id, :first_name, :last_name).to_h { |id, first, last| [id, "#{first} #{last}".strip] }
  def named_person?(person) = person.name.downcase.include?(@person_name.downcase)

  def asked_investors
    scope = Pundit.policy_scope!(@user, ::Investor).unscope(:order)
    scope = scope.where(id: @investor_id) if @investor_id
    scope = scope.where(id: fund_ids.keys) if @fund_id
    rows = scope.distinct.pluck(:id, :investor_name, :category, :investor_entity_id)
    rows = rows.select { |_id, name, *| name.to_s.downcase.include?(@investor_name.downcase) } if @investor_name
    rows.sort_by { |_id, name, *| name.to_s }.to_h { |id, name, category, company| [id, Investor.new(id:, name: name.to_s, category:, company_id: company, fund_ids: fund_ids.fetch(id, []))] }
  end

  # investor id => the funds it has a commitment in, of those the user may see
  def fund_ids
    @fund_ids ||= begin
      seen = CapitalCommitment.where(id: Pundit.policy_scope!(@user, CapitalCommitment).unscope(:order).reselect(CapitalCommitment.arel_table[:id]))
      seen = seen.where(fund_id: @fund_id) if @fund_id
      seen.distinct.pluck(:investor_id, :fund_id).group_by(&:first).transform_values { |pairs| pairs.map(&:last) }
    end
  end

  COLUMNS = %w[investor_accesses.investor_id investor_accesses.user_id investor_accesses.first_name investor_accesses.last_name investor_accesses.is_investor_advisor
               investor_accesses.approved investor_accesses.email_enabled investor_accesses.tag_list investor_accesses.cc investor_accesses.whatsapp_enabled
               investor_accesses.created_at investor_accesses.granted_by investor_accesses.json_fields users.active users.locked_at users.sign_in_count
               users.advisor_entity_id users.whatsapp_enabled users.phone].freeze
  private_constant :COLUMNS

  # The one read of everybody's access, for the investors asked about
  def everyone(asked)
    @everyone ||= Pundit.policy_scope!(@user, InvestorAccess).unscope(:order).where(investor_id: asked.keys).left_joins(:user).pluck(*COLUMNS)
                        .map { |row| person_of(asked[row.first], row) }.sort_by { |person| [person.investor.name, person.advisor ? 1 : 0, person.name] }
    @everyone.select { |person| asked.key?(person.investor.id) }
  end

  def person_of(investor, row)
    _investor, user_id, first, last, advisor, approved, email, topics, copied, whatsapp, added, giver, custom, active, locked, sign_ins, firm, own_whatsapp, phone = row
    Person.new(investor:, user_id:, name: "#{first} #{last}".strip, advisor: advisor ? true : false, approved: approved ? true : false, email_enabled: email ? true : false,
               topics: topics.to_s.strip, copied: copied.present?, whatsapp: [whatsapp, own_whatsapp, phone].all?(&:present?), added_on: added.to_date, given_by_id: giver,
               custom: custom.is_a?(Hash) ? custom : {}, active: active ? true : false, locked: locked.present? && locked > ::User.unlock_in.ago, signed_in: sign_ins.to_i.positive?, firm_id: firm)
  end
end
