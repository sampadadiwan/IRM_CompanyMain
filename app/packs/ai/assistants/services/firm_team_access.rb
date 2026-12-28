# frozen_string_literal: true

# The firm's own team: who has ever signed in, who may approve an investor's access, who holds the Approver role and who uses two-factor sign-in
# (investor_people, view our_team). The last two were allowed by the owner on 28 December 2026, for company admins, who alone get this view.
class FirmTeamAccess
  # @param user [User] a company admin (InvestorPeople checks it)
  def initialize(user:)
    @user = user
    @staff = EntityStaff.for(user.entity)
  end

  # @return [Hash] a row for each person, with the counts beside them
  def call
    rows = members.map { |member| row(member) }
    { people: rows.size, may_approve_access: rows.count { |row| row[:may_approve_access] == "yes" },
      holds_approver_role: names_of(rows, :approver_role), uses_two_factor: names_of(rows, :two_factor), never_signed_in: InvestorPeople.names(rows.select { |row| row[:ever_signed_in] == "no" }.pluck(:person)) || "nobody",
      **InvestorPeople.cut(rows) }
  end

  private

  def names_of(rows, field) = InvestorPeople.names(rows.select { |row| row[field] == "yes" }.pluck(:person)) || "nobody"

  def members = @members ||= @staff.users.includes(:roles, :entity).to_a.sort_by(&:full_name)

  def row(member)
    { person: member.full_name, company_admin: InvestorPeople.yes_no(@staff.role?(member, :company_admin)),
      approver_role: InvestorPeople.yes_no(@staff.role?(member, :approver)), two_factor: InvestorPeople.yes_no(member.two_factor_applies?), may_approve_access: may_approve(member), ever_signed_in: InvestorPeople.yes_no(member.sign_in_count.to_i.positive?),
      account: member.active ? "active" : "switched off", account_made_on: member.created_at.to_date.iso8601 }
  end

  # The screen's own rule (InvestorAccessPolicy#approve?), asked of one investor. Only those whose permissions could allow it are asked, so
  # the queries do not grow with the team
  def may_approve(member)
    return "no" unless member.active
    return "yes" if could?(member) && a_contact && Pundit.policy(@staff.as_staff(member), a_contact).approve?

    shared_with.include?(member.id) && member.enable_investors ? "only for investors shared with them" : "no"
  end

  def could?(member) = @staff.role?(member, :company_admin) || member.get_extended_permissions.set?(:investor_update)

  # Any one investor of the firm: what a company admin or an investor_update permission allows is the same for all of them
  def a_contact
    return @a_contact if defined?(@a_contact)

    investor = Pundit.policy_scope!(@user, Investor).unscope(:order).first
    @a_contact = investor && InvestorAccess.new(investor:, entity_id: investor.entity_id)
  end

  # Staff given one investor at a time, with the right to change it
  def shared_with
    @shared_with ||= AccessRight.where(owner_type: "Investor", entity_id: @user.entity_id, user_id: members.map(&:id)).where_permissions(:update).distinct.pluck(:user_id).to_set
  end
end
