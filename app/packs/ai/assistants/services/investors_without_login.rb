# frozen_string_literal: true

# The investors with a commitment who cannot sign in to CapHive, and why (investors_without_login).
#
# Why not list_investors: its investor_access_count counts everybody with access, and an investor's advisor is one of them. Once an advisor is added,
# an investor that nobody at the investor can sign in for reads as having a login. Here only the investor's own people count, and the advisor is
# said beside it. Nobody's email address is returned.
class InvestorsWithoutLogin
  NOT_APPROVED = "login not approved"
  SWITCHED_OFF = "login switched off"
  NO_LOGIN = "no login"

  # @param user [User] fund staff; investors and commitments come through their Pundit scopes
  def initialize(user:, fund_id: nil, investor_name: nil)
    @user = user
    @fund_id = fund_id
    @investor_name = investor_name.presence
  end

  # @return [Array<Hash>, Hash] one row an investor, or { error: }
  def call
    return { error: "That fund was not found." } if @fund_id && Pundit.policy_scope(@user, Fund).unscope(:order).where(id: @fund_id).none?

    people = accesses.group_by(&:first)
    rows = investors.filter_map do |id, name, category|
      own, advisors = people.fetch(id, []).partition { |_id, _approved, advisor, _active| !advisor }
      # Somebody there can sign in: not on this list
      next unless (reason = reason_for(own))

      { investor: name, category:, reason:, logins_waiting_for_approval: own.count { |_id, approved, *| !approved }, advisor_can_sign_in: can_sign_in?(advisors),
        funds: funds_of[id].to_a.uniq.sort.join("; ").presence, view_link: "/investors/#{id}" }
    end
    # What the fund can put right with one click comes first
    rows.sort_by { |row| [[NOT_APPROVED, SWITCHED_OFF, NO_LOGIN].index(row[:reason]), row[:investor]] }
  end

  private

  # Approved by the fund, and the person's own account is active
  def can_sign_in?(people) = people.any? { |_id, approved, _advisor, active| approved && active }

  def reason_for(own)
    return if can_sign_in?(own)
    return NO_LOGIN if own.empty?

    own.any? { |_id, approved, *| !approved } ? NOT_APPROVED : SWITCHED_OFF
  end

  # [investor id, fund name] of every folio the user may see, as a sub-select: a scope may give a record several times
  def funds_of
    @funds_of ||= begin
      seen = CapitalCommitment.where(id: Pundit.policy_scope!(@user, CapitalCommitment).unscope(:order).reselect(CapitalCommitment.arel_table[:id]))
      seen = seen.where(fund_id: @fund_id) if @fund_id
      seen.joins(:fund).distinct.pluck(:investor_id, "funds.name").group_by(&:first).transform_values { |pairs| pairs.map(&:last) }
    end
  end

  def investors
    @investors ||= Pundit.policy_scope(@user, Investor).unscope(:order).where(id: funds_of.keys).distinct.pluck(:id, :investor_name, :category)
                         .select { |_id, name, _category| @investor_name.nil? || name.to_s.downcase.include?(@investor_name.downcase) }
  end

  # One query for everybody's access: whose, approved, an advisor's, and whether the account is active
  def accesses
    InvestorAccess.where(investor_id: investors.map(&:first)).left_joins(:user).pluck(:investor_id, :approved, :is_investor_advisor, "users.active")
  end
end
