class InvestorKycPolicy < ApplicationPolicy
  include WorkflowablePolicyMethods # journey?, assign_workflow?

  class Scope < Scope
    def resolve
      if user.investor_advisor? && user.curr_role == "investor"
        scope.for_investor_advisor(user)
      elsif user.curr_role == "investor"
        # Give access to all the KYCs for the investor, where he has investor_accesses approved
        scope.for_investor(user)
      elsif user.entity_type == "Group Company" || user.has_cached_role?(:company_admin)
        scope.for_company_admin(user)
      elsif user.has_cached_role?(:employee)
        # enable_kycs is the one condition every staff path needs (V6) - without it the
        # employee sees no KYCs at all, whatever else they hold.
        return scope.none unless user.enable_kycs

        # get_extended_permissions, not extended_permissions: for an advisor switched into this
        # entity it reads their grant's toggles, which is what applies to them here.
        InvestorKycPolicy.staff_visible_kycs(scope, entity_id: user.entity_id, user_id: user.id,
                                                    extended_permissions: user.get_extended_permissions)
      else
        scope.none
      end
    end
  end

  # The KYC visibility rule for an entity's own staff - its employees, and investor advisors
  # acting through a staff grant on it. One rule for the KYC list (Scope above), the KYC page
  # (show?) and the KYC notification emails (InvestorKyc#notify_kyc gates on show?), so nobody is
  # emailed a KYC they cannot open, and nobody can open a KYC their list hides.
  # Worked examples V1-V11: openspec/changes/kyc-advisor-notification-delivery-fix/design.md#worked-examples
  #
  # Takes the entity, user and toggles explicitly (rather than reading them off a user) because a
  # switched-out advisor is checked against their grant on the KYC's entity, not against whatever
  # entity and persona they are currently in.
  def self.staff_visible_kycs(scope, entity_id:, user_id:, extended_permissions:)
    kycs = scope.where(entity_id:)

    # Investor Kyc Read or Investor Kyc Update: every KYC in the entity, whatever the fund (V1, V2).
    # Before this rule these toggles only applied on top of fund access, so on their own they
    # showed nothing.
    return kycs if extended_permissions.set?(:investor_kyc_read) || extended_permissions.set?(:investor_kyc_update)

    # Otherwise: only KYCs committed to a fund the user holds an access right on (V3, V4). A KYC
    # with no commitment yet has no fund to check, so it stays hidden here (V5) - only the toggles
    # above (or company admin) reveal it, and so only those users get its emails. Subquery rather
    # than a join, so a KYC with several commitments is not returned once per commitment.
    my_fund_ids = AccessRight.where(entity_id:, user_id:, owner_type: "Fund").select(:owner_id)
    on_my_funds = CapitalCommitment.where(entity_id:, fund_id: my_fund_ids).select(:investor_kyc_id)

    # The same for an opportunity, deal or sale the user holds an access right on
    KycLinkedRecords.for_staff(entity_id:, user_id:).reduce(kycs.where(id: on_my_funds)) { |seen, linked| seen.or(kycs.where(id: linked)) }
  end

  def index?
    user.enable_kycs
  end

  def analytics?
    index?
  end

  # H6 step 2 — every KYC bulk action (verify, links, reminders, AML, bank verification, AI checks) is a
  # fund-side action: investor personas are refused outright; InvestorKycsBulkActionJob re-checks each
  # KYC against its single-record predicate. Test H6-5 — features/security/bulk_actions_authorization.feature
  def bulk_actions?
    index? && !user.curr_role_investor?
  end

  # Each path below is additive (return true if ...), never an exclusive elsif: failing one path
  # must not stop a user who qualifies by another, e.g. a fund-of-funds LP whose users carry the
  # :employee role still reaches the investor-owns-this-KYC check at the end (V10).
  def show?(across_all_entities: false)
    # 1. The entity's own staff, while in it: the KYC must be in their KYC list (Scope), which is
    #    where staff_visible_kycs is applied - so the page and the list can never disagree.
    return true if entity_staff_can_see?

    # 2. A staff grant on the KYC's entity, judged by the grant itself - covers an advisor who is
    #    switched out of the entity, which is what lets their KYC emails reach them (V7, V8, V9).
    return true if advisor_grant_can_see?

    # 3. Pre-existing investor-side paths, unchanged.
    if user.has_cached_role?(:investor_advisor)
      InvestorKyc.for_investor_advisor(user, across_all_entities:).exists?(id: record.id) ||
        # At home an advisor is also a plain investor: their OWN investor's KYC opens exactly as it
        # does for any other contact (the KYC list, Scope above, already shows it). for_investor_advisor
        # only reaches a KYC through a commitment on a permissioned fund, so a KYC with no
        # commitment yet was denied, and its KYC-form email skipped them.
        # Worked example E15 — openspec/changes/fix-advisor-own-investor-access/report.md#verification
        (advisor_at_home? && user.entity_id == record.investor&.investor_entity_id && !former_rm?)
    else
      # Investor viewing their own KYC.
      user.entity_id == record.investor&.investor_entity_id && !former_rm?
    end
  end

  # Emails filed on this KYC, and its address: the firm's own staff who can see it (smart-email-filing, D6).
  # Never the investor, who passes show? for their own KYC.
  def file_mail?
    belongs_to_entity?(user, record) && !user.curr_role_investor? && show?
  end

  # E: the fields this user may send. M28 (Test M28-7): user_id and kyc_data_id are not KYC columns (sending them
  # only raised a 500); kyc_data_id is read directly by investor_kycs#assign_kyc_data. investor_id is create-only
  # (attr_readonly + same firm).
  # M14 (bank-detail-change-controls D12, D13):
  #   - X2–X4 — the bank / PAN check results (bank_verification_status/response, pan_verification_status/response) are
  #     written only by VerifyBankJob / VerifyPanJob, never accepted from anyone (an investor could make a bad account
  #     look checked);
  #   - E11, E12 — verified and bank_verified are accepted only from a KYC approver of this KYC (Verify / Bank
  #     Verified tick); anyone else's value is dropped and the rest of the save goes through. pan_verified keeps
  #     today's rule (fund side or support, never a magic link).
  def permitted_attributes
    fields = %i[id investor_id entity_id kyc_type full_name birth_date PAN pan_card signature
                address corr_address bank_account_number ifsc_code bank_branch bank_account_type bank_name type
                expiry_date esign_emails comments completed_by_investor phone form_type_id send_kyc_form_to_user
                agreement_unit_type agreement_committed_amount]
    # kyc-aba-routing-number — the ABA routing number only where the screens offer it (US); India's saves drop it
    fields << :aba_routing_number if InvestorKyc.aba_routing_enabled?
    # us-spv-investor-onboarding — on the US site the form sends tax_id, another name for PAN (H8). PAN itself is still
    # taken: a client's own system may save KYCs with it (E41)
    fields << :tax_id if InvestorKyc.us_tax_id?
    # The residence only for a member of a US SPV, on every site (E26, E40)
    fields |= %i[country_code us_state_code] if record.is_a?(InvestorKyc) && record.residency_fields?
    fields << :pan_verified if (user.curr_role == "employee" || support?) && !signed_id_access?
    # E12 — Verify by a KYC save only for whoever may press Verify on this KYC
    fields << :verified if may_send_verification_flag?(:toggle_verified?)
    # E11 — the Bank Verified tick only for whoever may tick it (confirm_bank_details?)
    fields << :bank_verified if may_send_verification_flag?(:confirm_bank_details?)
    # The KYC type and its form are picked once, on the new KYC screen: an existing KYC's update drops them (the
    # edit screen shows them greyed out; InvestorKyc refuses a change from anywhere else). record is the class
    # (no KYC loaded yet) on create
    fields -= %i[kyc_type type form_type_id] if record.is_a?(InvestorKyc) && record.persisted?
    # An investor can't move their saved KYC to another investor or firm
    fields -= %i[investor_id entity_id] if record.is_a?(InvestorKyc) && record.persisted? && user&.curr_role_investor?
    fields + [{ documents_attributes: Document::NESTED_ATTRIBUTES, properties: {} }]
  end

  def create?(emp_perm = :investor_kyc_create)
    permissioned_employee?(emp_perm) || investor_owns_kyc?
  end

  # The investor-side "it's our own KYC" test behind create? / update? / edit? / extract_docs_data? /
  # send_notification?. For an advisor switched into a client, a KYC already committed to funds
  # follows the same rule as show? (InvestorKyc.for_investor_advisor: a commitment in a fund they
  # were granted), so they can no longer edit a client KYC tied only to funds they were NOT given
  # (B4-2). A KYC with no commitment yet is the client's onboarding, which the advisor may fill in
  # (the doc-first wizard saves, then continues on edit) (B4-2-H). Plain investors, advisors at
  # home and magic links (signed_id_access?) are unchanged.
  # Worked examples B4-2, B4-2-H — openspec/changes/fix-tenant-isolation-batch2/report.md#verification
  def investor_owns_kyc?
    return false if user.entity_id != record.investor&.investor_entity_id || former_rm?
    return true unless user.has_cached_role?(:investor_advisor) && !advisor_at_home? && record.persisted?
    # Onboarding: linked to nothing yet, so no grant to judge it by.
    return true if record.capital_commitments.none? && !KycLinkedRecords.linked?(record)

    InvestorKyc.for_investor_advisor(user).exists?(id: record.id)
  end

  def generate_docs?
    permissioned_employee?(:investor_kyc_update)
  end

  def new?
    create?
  end

  # M14 D15 — today's approver test: an employee of the KYC's firm with Investor KYC Approve (or a company admin) who
  # can see the KYC. AML buttons and the Audit Trail menu ask this, so a maker of a bank change keeps them.
  def kyc_approver?
    permissioned_employee?(:investor_kyc_approve)
  end

  # Verify / UnVerify (page button, bulk, import, JSON). M14 D15 — direction-aware: UnVerify (the KYC is verified) is
  # open to every KYC approver (E36); Verify is refused to the maker of an awaiting bank change while another KYC
  # approver who can see the KYC exists (E32, X7), and allowed to the only approver (H11).
  def toggle_verified?
    kyc_approver? && (record.verified || !bank_change_maker_blocked?)
  end

  # M14 — may tick Bank Verified (KYC form box, JSON bank_verified): any KYC approver (H4) except a blocked maker of
  # an awaiting bank change (E44, X9)
  def confirm_bank_details?
    kyc_approver? && !bank_change_maker_blocked?
  end

  # E32, X7 — this user made the KYC's awaiting bank change and another KYC approver can verify it instead
  def bank_change_maker_blocked?
    made_awaiting_bank_change? && other_kyc_approver?
  end

  # H11, E39 — this user made the awaiting change, and nobody else at the firm could verify it: Verify is allowed
  # after the popup's warning card and recorded as "only approver"
  def bank_change_only_approver?
    made_awaiting_bank_change? && !other_kyc_approver?
  end

  # E38, E39 — another active user of the KYC's firm who is a KYC approver and can see this KYC (an approver with no
  # access to the KYC can't open it, so would strand the maker). Memoised; stops at the first one found.
  def other_kyc_approver?
    return @other_kyc_approver if defined?(@other_kyc_approver)

    candidates = record.entity.employees.active.where.not(id: user.id).includes(:roles)
    @other_kyc_approver = candidates.find_each.any? do |candidate|
      # Company admins approve by role; employees need the Investor KYC Approve permission
      next false unless candidate.has_cached_role?(:company_admin) || candidate.extended_permissions.set?(:investor_kyc_approve)

      other = InvestorKycPolicy.new(candidate, record)
      other.kyc_approver? && other.show?
    end
  end

  # The KYC form's Bank Verified box (E11, E44): shown exactly when the tick would be accepted — on a new KYC by the
  # user-level approve flag, on a saved one by confirm_bank_details?
  def tick_bank_verified?
    may_send_verification_flag?(:confirm_bank_details?)
  end

  def send_kyc_reminder?
    permissioned_employee?
  end

  def notify_kyc_required?
    permissioned_employee?
  end

  def send_kyc_reminder_to_all?
    user.enable_kycs && user.curr_role == "employee"
  end

  def import?
    user.enable_kycs && user.curr_role == "employee"
  end

  def ckyc_or_kra_enabled?
    record.entity.ckyc_or_kra_enabled?
  end

  # D15 — kyc_approver?, not toggle_verified?: a maker blocked from Verify keeps the AML buttons
  def generate_new_aml_report?
    kyc_approver? && user.entity.entity_setting.aml_enabled
  end

  def override_aml_status?
    kyc_approver? && user.entity.entity_setting.aml_enabled
  end

  # Copying CKYC/KRA data writes the KYC's name and addresses, so it needs the same right as editing the
  # KYC: a verified KYC can't be changed this way. (It was create?(:investor_kyc_update), which let the
  # data be written onto a verified KYC and then bounced the user off the edit page with "access denied".)
  def assign_kyc_data?
    update?
  end

  def compare_kyc_datas?
    create?(:investor_kyc_update)
  end

  def create_and_send_kyc_to_investor?
    create?(:investor_kyc_create)
  end

  def generate_new_kyc_data?
    create?(:investor_kyc_update)
  end

  def extract_docs_data?
    # Investor filling their own KYC via magic link or logged-in investor, plus fund employees
    return true if signed_id_access?

    create?(:investor_kyc_update) || investor_owns_kyc?
  end

  def download_kra_data?
    create?(:investor_kyc_update) && record.entity.permissions.enable_kra?
  end

  # Starting a CKYC fetch needs KYC create rights, the same as the OTP download that finishes it
  # (KycDataPolicy), so nobody starts a paid CKYC / OTP flow they can't complete (security review 2026-10, C7 follow-up)
  def fetch_ckyc_data?
    create? && record.entity.permissions.enable_ckyc?
  end

  # CKYC 2.0 predicates below are dark unless CKYC_VERSION=2 (restore-ckyc-1-0, X10).
  # CKYC 2.0 registration details (phase 5): the fund's own team with the KYC update right; never the
  # investor, since the officer and KYC mode are the fund's statements
  def ckyc_details?
    Ckyc.v2? && permissioned_employee?(:investor_kyc_update) && record.entity.permissions.enable_ckyc?
  end

  def update_ckyc_details?
    ckyc_details?
  end

  # CKYC 2.0 register / update / resubmit (design ⑨): fund users who can verify the KYC (X25), never
  # the investor (X28)
  def ckyc_register?
    Ckyc.v2? && user.present? && !user.curr_role_investor? && kyc_approver? && record.entity.permissions.enable_ckyc?
  end

  def ckyc_update?
    ckyc_register?
  end

  # District list for the CKYC 2.0 address fields (class-level, like index?)
  def ckyc_districts?
    Ckyc.v2? && index?
  end

  def update?
    return true if signed_id_investor?

    # Support only in firms it may act in (SUP-4); an LP's own KYC goes through investor_owns_kyc?
    (create?(:investor_kyc_update) || support_for?(record)) && !record.verified
  end

  # Used to send notification to fund that kyc needs updates
  def send_notification?
    # the user should see the updates requires button when the record is verified (synched with submission_verified) or submission completed
    investor_owns_kyc? && (record.verified || record.submission_completed?)
  end

  def preview?
    permissioned_employee?(:investor_kyc_read)
  end

  # The Workflow tab, loaded when opened: shown to whoever may assign a workflow (WorkflowablePolicyMethods)
  def workflow_tab?
    assign_workflow?
  end

  def esign_emails?
    permissioned_employee?(:investor_kyc_read)
  end

  # The KYC form's Form select and its ?form_type_id= reload (which of the firm's form types, i.e. which custom
  # fields, this KYC uses): the firm's staff who may create (new KYC) or edit it. Never LPs or magic links - the
  # GP decides which form applies, an LP must not be able to pick a shorter one.
  def change_form_type?
    # Picked once, on a new KYC: an existing KYC's form is frozen (see view_form_type? for the greyed-out display)
    view_form_type? && record.new_record? && create?
  end

  # The KYC form's Form field, greyed out on an existing KYC: the firm's staff see which form the KYC is on; LPs and
  # magic links never see it
  def view_form_type?
    !(user.nil? || signed_id_access? || user.curr_role_investor?)
  end

  def edit?
    # Allow signed-id investors to view the form even after completion (for the locked-state page).
    signed_id_access? || update?
  end

  def processing?
    edit?
  end

  def doc_first_upload?
    update?
  end

  # same as edit except doesnt check verified
  def edit_reporting_fields?
    update_reporting_fields?
  end

  # same as update except doesnt check verified
  def update_reporting_fields?
    (create?(:investor_kyc_update) && !user.curr_role_investor?) || support_for?(record)
  end

  def destroy?
    create?(:investor_kyc_delete) && !record.verified
  end

  def request_updates?
    permissioned_employee?(:investor_kyc_update) && !record.verified
  end

  # Taking the investor's request for changes off the KYC page without re-opening the KYC
  def dismiss_update_request?
    permissioned_employee?(:investor_kyc_update)
  end

  # Verify on Save / Send To Fund (docs/kyc_doc_extractor/extract_before_form_verify_on_save.md).
  # Sending is a status change of the KYC: whoever may update it — the investor (login or magic link) or the
  # fund's staff, who see the same button labelled "Mark as Submitted".
  def send_to_fund?
    update?
  end

  # Running the document check again: whoever may save the KYC, until it is sent. After that there is nothing left
  # to fix before sending, and each run costs AI calls (a fund staff Save still re-checks a sent KYC, R10)
  def check_again?
    update? && !record.submission_completed? && !record.submission_verified?
  end

  # Re-open KYC: a submitted or verified KYC goes back to the investor to edit. On a verified KYC it also unverifies,
  # so it needs a KYC approver, as UnVerify does.
  def reopen?
    locked = record.verified || record.submission_completed? || record.submission_verified?
    permissioned_employee?(:investor_kyc_update) && locked && (!record.verified || kyc_approver?)
  end

  # Who is emailed the investor's request to change this KYC (InvestorKyc#notify_kyc): whoever can re-open it. An
  # advisor who is switched out of the firm is judged by their grant on it, as for the other KYC emails (V7, V8).
  def receives_update_request?
    reopen? || advisor_grant_can_reopen?
  end

  # The status bar of the document check: whoever may see the KYC page it sits on
  def verification_status?
    show?
  end

  def investor_pending?
    user.curr_role == "investor"
  end

  def permissioned_employee?(perm = nil)
    extended_permissioned_employee?(perm)
  end

  private

  # The KYCs filed under a relationship manager (RM) firm are its clients'. Its people see them only through an approved
  # contact link, which the RM clean-up closes (lib/tasks/support/rm_cleanup.rb): belonging to the firm is not enough, as
  # it is for an investor's own KYC. Emailed links name no user and are left as they are.
  def former_rm?
    return false if signed_id_access? || record.investor&.category != "RM"

    !InvestorAccess.approved.exists?(investor_id: record.investor_id, user_id: user.id)
  end

  # Did this user make the KYC's awaiting bank change? (System- and investor-made changes are nobody's here: any
  # approver may confirm them, H10, E45)
  def made_awaiting_bank_change?
    return false unless record.respond_to?(:awaiting_bank_change)

    change = record.awaiting_bank_change
    change.present? && change.changed_by_id.present? && change.changed_by_id == user.id
  end

  # E11, E12 — may this user send verified / bank_verified? On a KYC: the record-level predicate. On the class (a
  # create, or InvestorKycsController before a record is loaded): the user-level approve flag — a fund-side user of
  # the current firm who is a company admin or holds Investor KYC Approve — never through a magic link.
  def may_send_verification_flag?(record_predicate)
    return false if signed_id_access?
    return public_send(record_predicate) if record.is_a?(InvestorKyc) && record.persisted?

    user.curr_role == "employee" &&
      (user.has_cached_role?(:company_admin) || user.get_extended_permissions.set?(:investor_kyc_approve))
  end

  # show? path 1: a user currently in the KYC's entity (or its Group Company parent).
  def entity_staff_can_see?
    return false unless belongs_to_entity?(user, record)

    # The same list the KYC index shows them: every KYC for a company admin or Group Company user,
    # staff_visible_kycs (with its enable_kycs gate) for an employee. No investor_kyc_read check
    # here any more - under the visibility rule fund access alone is enough to open a KYC (V3).
    # Scoped from the base class, not record.class (ApplicationPolicy#policy_scope): KYCs are STI,
    # and for an IndividualKyc the company-admin scope (ForInvestor.for_company_admin) derives its
    # table name from the class name - "individual_kycs.entity_id", a table that does not exist.
    Pundit.policy_scope!(user, InvestorKyc).exists?(id: record.id)
  end

  # show? path 2: the user holds a staff grant on the KYC's entity. Everything is read off the
  # grant and the KYC's entity - never user.enable_kycs or user.get_extended_permissions, which
  # follow whichever entity the advisor is switched into right now. Reading those made a
  # switched-out advisor's KYC emails depend on an unrelated entity's settings (V7).
  def advisor_grant_can_see?
    grant = record.entity.investor_advisors.find_by(user_id: user.id)
    # A grant with only investor-side roles is not a staff grant; path 3 handles those users.
    return false unless grant && (grant.is_employee? || grant.is_company_admin?)

    # enable_kycs on both the grant and the KYC's entity - the switched-out equivalent of the
    # user.enable_kycs gate staff get in Scope (V9).
    return false unless grant.permissions.enable_kycs? && record.entity.permissions.enable_kycs?

    # A company_admin grant sees every KYC in the entity, as a company admin does when switched
    # in, without needing fund access rights (V8).
    return true if grant.is_company_admin?

    # Otherwise the same rule as the entity's employees, applied to the grant's toggles.
    InvestorKycPolicy.staff_visible_kycs(InvestorKyc.all, entity_id: record.entity_id, user_id: user.id,
                                                          extended_permissions: grant.extended_permissions)
                     .exists?(id: record.id)
  end

  # reopen? for an advisor who is not in the KYC's firm right now, from their grant on it
  def advisor_grant_can_reopen?
    return false unless advisor_grant_can_see?

    grant = record.entity.investor_advisors.find_by(user_id: user.id)
    return true if grant.is_company_admin?

    grant.extended_permissions.set?(:investor_kyc_update) &&
      (!record.verified || grant.extended_permissions.set?(:investor_kyc_approve))
  end

  # Returns true when access was granted via a signed magic link token and
  # the KYC is not yet completed or verified (investor can still edit it).
  def signed_id_investor?
    signed_id_access? &&
      !record.submission_completed? &&
      !record.submission_verified?
  end
end
