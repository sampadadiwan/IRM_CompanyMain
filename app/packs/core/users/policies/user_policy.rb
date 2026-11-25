class UserPolicy < ApplicationPolicy
  class Scope < BaseScope
    def resolve
      scope.where(entity_id: user.entity_id)
    end
  end

  def index?
    !user.investor_advisor?
  end

  def welcome?
    true
  end

  def chat?
    user.enable_user_llm_chat
  end

  def whatsapp_webhook?
    true
  end

  def search_by_email?
    true
  end

  def show?
    user.id == record.id || (admin_of_records_company? && user.has_cached_role?(:company_admin)) || support?
  end

  def create?
    (belongs_to_entity?(user, record) && user.has_cached_role?(:company_admin)) || support?
  end

  def new?
    user.has_cached_role?(:company_admin) || support?
  end

  def update?
    user.id == record.id ||
      (admin_of_records_company? && user.has_cached_role?(:company_admin)) || support?
  end

  # Whether the acting user is in the company the target user belongs to. For an advisor that is
  # their HOME (advisor_entity_id), not the client they happen to be switched into: judged by
  # users.entity_id, a client's company admin could edit a switched-in advisor's email or 2FA and
  # take over the account - and with it every other client of the advisor (R5). The advisor's own
  # firm's admins keep editing them wherever they are switched.
  # Worked example R5 — openspec/changes/fix-tenant-isolation-batch1/report.md#verification
  def admin_of_records_company?
    return belongs_to_entity?(user, record) unless record.is_a?(User) && record.advisor_entity_id.present? &&
                                                   record.has_cached_role?(:investor_advisor)

    user.entity_id == record.advisor_entity_id ||
      (user.entity_type == "Group Company" && user.entity.child_ids.include?(record.advisor_entity_id))
  end

  def edit?
    update?
  end

  # The "Fund Access" screen (Users::FundAccessesController): a company admin grants one of their
  # own employees access to many funds at once. Advisors are excluded - their fund access also
  # needs an InvestorAccess / advisor grant and goes through their own flows. Each AccessRight the
  # screen creates is still authorized on its own (AccessRightPolicy#create? -> FundPolicy#update?).
  def manage_fund_access?
    return false unless record.is_a?(User) && user.enable_funds
    return false if record.advisor_entity_id.present? || record.has_cached_role?(:investor_advisor)

    record.entity_id == user.entity_id && (user.company_admin? || support?)
  end

  def destroy?
    # Only make user flag inactive, never destroy the user, else we loose associated data.
    false
  end

  # Who may mint a cross-region hand-off credential, and FOR WHICH region.
  #
  # This used to be `user.regions.present?` - "does the requester have any region access at
  # all" - and the controller then signed a credential for whatever `params[:site]` said. A
  # user whose profile listed only IN could therefore hand-craft `?site=US` and be signed in on
  # a region they have no access to. The requested destination is now the thing being
  # authorised, not just the requester.
  #
  # `site` is nil only when something calls the policy without a destination; that is not a
  # request we can authorise, so it is refused.
  def cross_site_link?(site: nil)
    code = SiteRegistry.normalize(site)
    return false if code.nil?

    record.switchable_region_codes.include?(code)
  end

  # Who may see the two-factor row on the user page (status + method badge). Widened from
  # "self only" so an administrator can see WHICH method a user is on before resetting it.
  def view_two_factor?
    user.id == record.id || (admin_of_records_company? && user.has_cached_role?(:company_admin)) || support?
  end

  # Changing an EXISTING mobile number (PhoneChangeStart / PhoneChangeConfirm). Whoever may
  # edit the user may start it; the emailed code to the user is what actually gates it.
  # A user with no number adds one from the edit form instead.
  def change_phone?
    record.phone.present? && update?
  end

  # Who may clear a user's two-factor METHOD back to "none" (TwoFactorReset). The user
  # themselves (they re-prove their password inside the operation), a company admin of the
  # same entity, or support. Only meaningful once a method has actually been chosen — before
  # that the user is already headed for the mode-selection screen, so the button is hidden.
  def reset_two_factor?
    return false unless record.two_factor_enabled? && record.two_factor_mode.present?

    user.id == record.id || (admin_of_records_company? && user.has_cached_role?(:company_admin)) || support?
  end

  # Authorizes admin/support impersonation ("login as"). The acting user (`user`) may impersonate
  # the target (`record`) only if:
  #   1. they hold the :support or :super role, AND
  #   2. they hold an enabled SupportClientMapping for the target's entity whose login-as
  #      whitelist includes their OWN email (allow_login_as checks the support user's email).
  # This is enforced server-side against the authenticated acting user, which is why the new
  # login_as flow cannot be redeemed by an anonymous party holding a leaked URL (unlike the old
  # signed-link flow — see UsersController#login_as and docs/security/security_review_2026_07.md H2).
  #   3. (M8, require-2fa-privileged-roles D7) once the region's date is reached, they themselves
  #      have a verified two-factor method — a support session that began before the date may be
  #      password-only, and Login as skips the target's own code (H6; X6, X7 refused; E26 before
  #      the date unchanged).
  def login_as?
    return false unless user.has_cached_role?(:support) || user.has_cached_role?(:super)
    # D7 — the actor's own second factor, checked before the mapping lookup
    return false if login_as_needs_two_factor?

    # R5: an advisor is mapped by their home company, not the client they are switched into, so
    # support for one client cannot impersonate the advisor and reach their other clients.
    mapped_entity_id = record.has_cached_role?(:investor_advisor) && record.advisor_entity_id.present? ? record.advisor_entity_id : record.entity_id
    mapping = SupportClientMapping.find_by(user_id: user.id, entity_id: mapped_entity_id, enabled: true)
    mapping&.allow_login_as(user.email) || false
  end

  # Why login_as? refused, when the reason is one the support user can fix themselves; nil for
  # every other refusal (no mapping, not allowed), which keeps the generic "Access Denied".
  # UsersController#login_as shows it as the alert (X6).
  #
  # @return [String, nil]
  def login_as_refusal_message
    # Only for a support / super actor: anyone else is refused for their role, not their 2FA
    return nil unless user.has_cached_role?(:support) || user.has_cached_role?(:super)
    return nil unless login_as_needs_two_factor?

    "Set up two-factor authentication before using Login as. Login as opens a client's account, " \
      "so support and super users need a second factor on their own account first."
  end

  # Turning two-factor OFF (TwoFactorDisable): only the user themselves, from a website session that
  # is not support acting as them, and only while it is on. Every user, not just required roles —
  # a stolen session must not remove anyone's 2FA (design D5, D12). No administrator may switch it
  # off for someone else: the Reset 2FA Method covers recovery (X16, X17, X22, X24). Whether a
  # required role may turn it off is the operation's rule (X15), so the refusal can say why.
  def disable_two_factor?
    user.id == record.id && user.support_user_id.blank? && record.two_factor_enabled?
  end

  # "Set up now" on the required-2FA banner and the user page (UsersController#start_two_factor_setup):
  # the support / super user themselves, not while acting as a client, and only while they have no
  # verified method (H5; X8 someone else, X9 acting as a client, X10 a company admin — refused).
  def start_two_factor_setup?
    user.id == record.id && user.support_user_id.blank? &&
      record.two_factor_required_role? && !record.two_factor_verified?
  end

  private

  # D7 — the acting support / super user has no verified method (required from day one)
  def login_as_needs_two_factor?
    # Off in development unless REQUIRE_2FA_IN_DEV is set (RequiredTwoFactor.enforced?)
    RequiredTwoFactor.enforced? && !user.two_factor_verified?
  end
end
