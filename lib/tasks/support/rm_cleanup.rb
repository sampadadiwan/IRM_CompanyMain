# Clean-up of the existing relationship managers (RMs), between the two releases of docs/rm_removal_plan.md.
#
# Why the contact links close FIRST: once a user stops being an RM, the ordinary investor rules apply to them. Those
# would show an RM firm's people whatever the "RM" stakeholder category was granted. With no approved contact link
# (InvestorAccess) the investor rules show them nothing, so losing the role never widens what they see. Approving such a
# contact again is refused while the RM's grants are there (InvestorAccess#rm_grants_are_reviewed).
#
# Why some interests must be settled BEFORE it runs: an interest an RM sent for a client they typed in is treated as the
# client's only while the sender has the RM role (EoiApprove, SpvConversionPlan). Without it the commitment would go to the
# RM's own firm. So while there is one, nothing at all is changed.
#
# Nothing is deleted: links are switched off, the role is removed, and mappings, stakeholders and grants stay as they are.
# Run through lib/tasks/rm_cleanup.rake.
class RmCleanup
  # Asked to make the changes while interests still depend on the RM role
  class Blocked < StandardError; end

  def initialize(execute: false, out: $stdout)
    @execute = execute
    @out = out
  end

  # Returns how many RM users are left, which must be 0 before the second release goes out
  def run
    @out.puts(@execute ? "RM clean-up: making the changes" : "RM clean-up: DRY RUN, nothing is changed (EXECUTE=1 to run)")
    blocking = list_blocking_interests
    raise Blocked, "RM clean-up REFUSED, nothing was changed: settle the #{blocking} interest(s) listed above, then run it again" if @execute && blocking.positive?

    clean_users
    clean_advisor_roles
    list_left_in_place
    @out.puts "RM users left: #{rm_users.count}"
    rm_users.count
  end

  private

  # Interests that would become the RM firm's own once nobody has the RM role. Ones the firm's staff typed a client name
  # on are not among them: they never went through the RM steps.
  def list_blocking_interests
    senders = rm_users.pluck(:id) | advisor_grants.map(&:user_id) | advisor_homes.map(&:id)
    named = ExpressionOfInterest.where(user_id: senders).where.not(investor_name: [nil, ""]).includes(:investment_opportunity, :entity)
    blocking = named.find_each.filter_map do |eoi|
      what_to_do = blocking_reason(eoi)
      next unless what_to_do

      @out.puts "  SETTLE FIRST interest #{eoi.id} (company #{eoi.entity_id}, opportunity #{eoi.investment_opportunity_id}, sent by user #{eoi.user_id}): #{what_to_do}"
      eoi.id
    end
    @out.puts "Interests of RMs' named clients to settle first: #{blocking.size}"
    blocking.size
  end

  # What the firm has to do about this interest, or nil when it no longer depends on the role
  def blocking_reason(eoi)
    return "not approved. Approve it, which makes the client a stakeholder, or delete it" unless eoi.approved
    # Approved: the client exists. Only making the SPV still looks the client up through the role, and only without a KYC
    return if eoi.investor_kyc_id.present? || !eoi.entity.permissions.enable_spv? || eoi.investment_opportunity.spv_converted?

    "approved, but has no KYC. Link the client's KYC to it, or create the SPV"
  end

  # Active or not: a switched-off RM login could be switched on again later
  def rm_users
    User.joins(:roles).where(roles: { name: "rm" }).distinct
  end

  # An advisor's rm role comes from the grant they are switched into, or is one of their own firm's roles. Closing their
  # links would cut them off from clients, so a person decides about those. The role itself cannot come back once
  # #clean_advisor_roles has run: their next switch drops it.
  def advisor?(user)
    user.advisor_entity_id.present? || user.has_role?(:investor_advisor)
  end

  def clean_users
    # The ids first: removing the role takes a user out of the scope being walked
    rm_users.pluck(:id).each do |id|
      user = User.find(id)
      if advisor?(user)
        @out.puts "  REVIEW BY HAND user #{user.id} (company #{user.entity_id}): an advisor who also has the RM role"
        next
      end

      approved = InvestorAccess.where(user_id: user.id, approved: true)
      # Only their links as an RM. As a contact of any other stakeholder they are an ordinary investor, and stay one
      accesses = approved.where(investor_id: Investor.where(category: "RM").select(:id))
      kept = approved.where.not(id: accesses.select(:id)).pluck(:id)
      @out.puts "  user #{user.id} (company #{user.entity_id}): #{@execute ? 'closing' : 'would close'} " \
                "#{accesses.count} contact link(s), then #{@execute ? 'removing' : 'would remove'} the RM role"
      @out.puts "    CHECK: they stay a contact of stakeholders that are not RMs, as an ordinary investor (links #{kept.join(', ')})" if kept.any?
      close_and_remove(user, accesses) if @execute
    end
  end

  # One transaction per person: never the role gone while a link is still open
  def close_and_remove(user, accesses)
    ActiveRecord::Base.transaction do
      # save!, not update_all: the audit trail and the stakeholder's contact counts follow. Without validation, because
      # its callback looks the user up by email again and would make a new login for a link whose email has changed.
      accesses.find_each do |access|
        access.approved = false
        access.save!(validate: false)
      end
      user.remove_role(:rm)
    end
  end

  # Switching into a client gives an advisor the roles listed on their grant, and going home the ones listed for their own
  # firm. The RM role is taken off both lists, or it would come back. Their other roles stay.
  def clean_advisor_roles
    grants = advisor_grants
    grants.each do |grant|
      @out.puts "  advisor grant #{grant.id} (company #{grant.entity_id}, user #{grant.user_id}): #{@execute ? 'taking' : 'would take'} the RM role off its list"
      next unless @execute

      grant.allowed_roles = Array(grant.allowed_roles).reject { |role| role.to_s == "rm" }
      # Without validation: an old grant may break a rule added since. Saved, not update_all, for the audit trail
      grant.save!(validate: false)
    end
    homes = advisor_homes
    homes.each do |user|
      @out.puts "  user #{user.id}: #{@execute ? 'taking' : 'would take'} the RM role off their own firm's roles"
      next unless @execute

      user.advisor_entity_roles = role_names(user).without("rm").join(",")
      user.save!(validate: false)
    end
    @out.puts "Advisor grants listing the RM role: #{grants.size}, own-firm lists: #{homes.size}"
  end

  # allowed_roles is a serialized list, so the role is matched in Ruby after a rough SQL filter. Deleted grants too: one
  # that is restored later must not bring the role back
  def advisor_grants
    InvestorAdvisor.with_deleted.where("allowed_roles LIKE ?", "%rm%").select { |grant| Array(grant.allowed_roles).map(&:to_s).include?("rm") }
  end

  def advisor_homes
    User.where("advisor_entity_roles LIKE ?", "%rm%").select { |user| role_names(user).include?("rm") }
  end

  def role_names(user)
    user.advisor_entity_roles.to_s.split(",").map(&:strip)
  end

  # Kept as they are: they give nothing once nobody holds the role
  def list_left_in_place
    @out.puts "Left in place (no access without the role):"
    @out.puts "  stakeholders with category RM: #{Investor.where(category: 'RM').count}"
    @out.puts "  RM mappings: #{RmMapping.count}"
    @out.puts "  access rights for category RM: #{AccessRight.where(access_to_category: 'RM').count}"
    @out.puts "  access rights labelled RM: #{AccessRight.where(metadata: 'RM').count}"
  end
end
