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

  # PE1 — support sees a user only in a firm it is mapped to (support_mapped_to_target?), never
  # through a bare support? that was true for every support user and every acting session.
  def show?
    user.id == record.id || (admin_of_records_company? && user.has_cached_role?(:company_admin)) ||
      support_mapped_to_target? || super_viewing_staff?
  end

  # PE1 step 4 — support creates users only in a firm it is mapped to
  def create?
    (belongs_to_entity?(user, record) && user.has_cached_role?(:company_admin)) || support_mapped_to_target?
  end

  # The "New User" button checks the User class; the controller then builds the user in the
  # actor's current firm, so the class check is judged against that firm (PE1 step 4).
  def new?
    user.has_cached_role?(:company_admin) || support_mapped_to_target?
  end

  # PE1 — the user themselves, a company admin of their firm, or support mapped to their firm.
  # CapHive staff (support / super) are edited only by themselves or a super user (PE1-X3).
  # Worked example PE1 — docs/security/privilege_login_as_signed_links_fixes.md
  def update?
    # Everyone may edit their own profile
    return true if user.id == record.id
    # PE1-X3 — a staff target: never a client's company admin, never another support user
    return super_user? if staff_target?

    # PE1-X1 / PE1-X2 — company admin of the record's firm, or support mapped to it (PE1-H1)
    (admin_of_records_company? && user.has_cached_role?(:company_admin)) || support_mapped_to_target?
  end

  # LA2 — creating and editing users from the /admin panel (Admin::UsersController) is for super
  # users only: the admin form sets fields the app's own form never offers, and a support user who
  # could set them would take over the account without the Login as allowlist or its audit event.
  # Support keeps the read-only index and show pages (and Click To Login, which re-checks
  # login_as?). The admin scope already limits super users to their mapped firms.
  def admin_update?
    # Super only, and the app's own edit rule still holds (a mapped firm's user, or staff)
    super_user? && update?
  end

  # LA2 — see admin_update?
  def admin_create?
    super_user?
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

    # PE1 — an acting session (support as a plain employee) no longer counts as support here
    record.entity_id == user.entity_id && (user.company_admin? || support_mapped_to_target?)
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
    # PE1 — support only for a mapped firm's user; a super user for CapHive staff
    user.id == record.id || (admin_of_records_company? && user.has_cached_role?(:company_admin)) ||
      support_mapped_to_target? || super_viewing_staff?
  end

  # Changing an EXISTING mobile number (PhoneChangeStart / PhoneChangeConfirm). Whoever may
  # edit the user may start it; the emailed code to the user is what actually gates it.
  # A user with no number adds one from the edit form instead.
  def change_phone?
    record.phone.present? && update?
  end

  # Who may clear a user's two-factor METHOD back to "none" (TwoFactorReset). The user
  # themselves (they re-prove their password inside the operation), a company admin of the
  # same entity, or support mapped to the user's firm. Only meaningful once a method has actually
  # been chosen — before that the user is already headed for the mode-selection screen, so the
  # button is hidden. The reset itself writes a two_factor.method_reset security event naming the
  # actor (User#record_security_method_change).
  def reset_two_factor?
    return false unless record.two_factor_enabled? && record.two_factor_mode.present?
    # The user themselves (TwoFactorReset re-checks their password)
    return true if user.id == record.id
    # PE2-X2 — a support / super user's method is reset only by a super user
    return super_user? if staff_target?

    # PE2-X1 — a company admin of the firm, or support mapped to it; never support's acting
    # session (support_mapped_to_target? needs the support role on the real actor)
    (admin_of_records_company? && user.has_cached_role?(:company_admin)) || support_mapped_to_target?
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
  #   4. (LA1, PE3) the target is someone support may become: not the actor, not CapHive staff,
  #      and they have not switched "Enable support" off.
  def login_as?
    return false unless user.has_cached_role?(:support) || user.has_cached_role?(:super)
    # LA1 — the target's own roles, before anything about the actor's mapping
    return false unless login_as_target?
    # D7 — the actor's own second factor, checked before the mapping lookup
    return false if login_as_needs_two_factor?

    # R5: an advisor is mapped by their home company, not the client they are switched into, so
    # support for one client cannot impersonate the advisor and reach their other clients.
    mapping = SupportClientMapping.find_by(user_id: user.id, entity_id: target_firm_id, enabled: true)
    mapping&.allow_login_as(user.email) || false
  end

  # LA1 / PE3 — whether the target is someone Login as may ever become, whatever the mapping says.
  # A support or super colleague switched into a client firm carries that firm's entity_id, so the
  # mapping lookup alone would let one support user become another — and with a super target,
  # inherit /admin and mapping management. Login as also skips the target's two-factor, so the
  # rule has to sit on the target. Used by the admin user page to hide "Click To Login" (LA1-X1, X2).
  #
  # @return [Boolean]
  def login_as_target?
    # LA1 — never yourself: there is nothing to become
    return false if record.id == user.id

    # LA1-X1 / LA1-X2 — never CapHive staff (super or support), switched in or not
    return false if staff_target?

    # PE3-X2 — the user's own "Enable support" switch: off means support may not become them.
    # Was only a hidden button before; a direct POST still signed in. It is an opt-OUT: only an
    # explicit false refuses. A user nobody has set (nil — the column has no default, and users
    # created after their firm's mapping was enabled start there) keeps Login as, as before.
    record.enable_support != false
  end

  # PE3 — who may change a user's "Enable support" switch (their opt-out of Login as): the user
  # themselves, and not while support is signed in as them — otherwise support, or a company admin
  # (a switched-in support user is one), could switch a refusal back on (PE3-X1, PE3-H1).
  def change_enable_support?
    user.id == record.id && user.support_user_id.blank?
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

  # The target is CapHive staff: holds the super or support role (LA1, PE1, PE2)
  def staff_target?
    record.is_a?(User) && (record.has_cached_role?(:super) || record.has_cached_role?(:support))
  end

  # PE1-X3 / PE2-X2 — a super user is the one who edits and resets CapHive staff (support / super),
  # so may open their user page wherever they are: without it the Reset 2FA button a super user is
  # allowed to press would sit on a page they cannot see (H11).
  def super_viewing_staff?
    super_user? && staff_target?
  end

  # The firm a support mapping must name for this target. R5: an advisor by their HOME company
  # (advisor_entity_id), not the client they are switched into. The User class (the "New User"
  # button) stands for a user built in the actor's current firm (UsersController#new).
  def target_firm_id
    return user.entity_id unless record.is_a?(User)
    return record.advisor_entity_id if record.has_cached_role?(:investor_advisor) && record.advisor_entity_id.present?

    record.entity_id
  end

  # PE1 — the actor is support (or super) in their OWN right, with an enabled mapping to the
  # target's firm, and that firm has switched support on: the same test BaseScope#resolve_admin
  # uses for the admin panel. Replaces the bare `support?`, which was true for every support user
  # whatever the firm, and for every acting session (support_user_id set) too.
  #
  # An acting session is support signed in AS a client: current_user is the client, who holds
  # neither role, so it gets the client's own rights only (PE1 step 2, PE1-X2).
  def support_mapped_to_target?
    # The real actor's own role; an acting session never has it (LA1 keeps staff out of Login as)
    return false unless user.has_cached_role?(:support) || user.has_cached_role?(:super)
    # Belt and braces: whatever roles the acted-as user holds, an acting session is not support
    return false if user.support_user_id.present?

    firm_id = target_firm_id
    return false if firm_id.blank?

    # PE1-X1 — an enabled mapping to this firm, and the firm allows support (PE1-H1)
    SupportClientMapping.joins(:entity).where(user_id: user.id, entity_id: firm_id, enabled: true)
                        .merge(Entity.where_permissions(:enable_support)).exists?
  end

  # D7 — the acting support / super user has no verified method (required from day one)
  def login_as_needs_two_factor?
    # Off in development unless REQUIRE_2FA_IN_DEV is set (RequiredTwoFactor.enforced?)
    RequiredTwoFactor.enforced? && !user.two_factor_verified?
  end
end
