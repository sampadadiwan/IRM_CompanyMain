class ExpressionOfInterestPolicy < IoBasePolicy
  include SpvFreeze

  # H19: what an investor (or their RM) fills in on the EOI form: who it is for, the amount, the KYC,
  # the signatory, the details and documents
  PARTICIPANT_ATTRIBUTES = %i[investment_opportunity_id investor_id investor_kyc_id investor_name investor_email
                              amount investor_signatory_id details].freeze
  # H19: the opportunity firm's workflow fields - verification, Data Room access and the
  # allocation - plus who the EOI belongs to
  FIRM_ATTRIBUTES = %i[entity_id user_id eoi_entity_id verified show_data_room allocation_percentage
                       allocation_amount comment].freeze

  def index?
    user.enable_inv_opportunities
  end

  def show?
    permissioned_employee? ||
      permissioned_investor? ||
      permissioned_rm?
  end

  def create?
    return false unless open_to_new_eoi?

    # D: the parent is in one of the user's firms (funds_api_security_policy_plan.md)
    allowed = (belongs_to_entity?(user, record) && parent_in_users_firms?(record.investment_opportunity)) ||
              permissioned_employee?(:create) ||
              permissioned_rm? || permissioned_investor?
    # X16 — no new EOI once the opportunity has an SPV
    unless_spv_frozen(allowed)
  end

  # An EOI's amount can be resized by the opportunity firm at any time, by everyone else only while it is open
  def change_amount?
    firm_side? || record.investment_opportunity.accepting_eois?
  end

  def new?
    create?
  end

  def update?
    unless_withdrawn(unless_spv_frozen(!record.approved && (permissioned_employee?(:update) || permissioned_investor?)))
  end

  def edit?
    update?
  end

  # "Lock EOIs" stops every new EOI, as its confirmation says. After the last date only the firm's own staff
  # may still record one (a deliberate late entry). Asked with the class (no opportunity yet): nothing to check.
  def open_to_new_eoi?
    opportunity = record.try(:investment_opportunity)
    return true if opportunity.nil? || opportunity.accepting_eois?

    !opportunity.lock_eoi && permissioned_employee?(:create)
  end

  # An investor takes back their own interest: only until it is approved, and while the opportunity still takes them
  def withdraw?
    unless_withdrawn(unless_spv_frozen(!record.approved && permissioned_investor? && record.investment_opportunity.accepting_eois?))
  end

  # X31 — whose interest it is, and which KYC pays for it, come from the request. Asked once they are assigned: an
  # investor may name only themselves and one of their own KYCs. The firm's staff may name any of the firm's investors.
  # Judged on the record, so a support session acting as an investor is held to the investor's rule
  def own_links?
    return true if belongs_to_entity?(user, record) || permissioned_employee?

    investor = record.investor
    return false unless investor && investor.entity_id == record.entity_id && own_investor?(investor)

    record.investor_kyc_id.nil? || record.linkable_kycs.exists?(id: record.investor_kyc_id)
  end

  # The firm's own marks on an interest. Not update?, which also admits the investor and stops at approval
  def data_room?
    unless_withdrawn(unless_spv_frozen(permissioned_employee?(:update)))
  end

  def verify?
    data_room?
  end

  def link_kyc?
    data_room?
  end

  # Staff of the opportunity's firm, read-only ones too: they see what is kept from investors (Verified, Comment,
  # who set an allocation)
  def firm_viewer?
    !signed_id_access? && permissioned_employee?
  end

  # An investor sees their allocation once the firm has settled it (InvestmentOpportunity#allocations_shown_to_investors?)
  def see_allocation?
    record.investment_opportunity.allocations_shown_to_investors? || firm_viewer?
  end

  # For now we are disabling this
  def generate_documentation?
    false && update? && !record.esign_completed
  end

  def destroy?
    unless_spv_frozen(permissioned_employee?(:destroy))
  end

  # Approving an EOI is the opportunity firm's decision: an approver there (or support, via
  # permissioned_employee?). LP-side approvers no longer approve EOIs, including their own
  # (security review 2026-10, H19 follow-up).
  # X16 — approve and unapprove are one toggle action, so this refuses both on a frozen opportunity
  def approve?
    unless_withdrawn(unless_spv_frozen(permissioned_employee?(:update) && user.has_cached_role?(:approver)))
  end

  # H19: allocating an EOI is the opportunity firm's decision. Was update?, which also admits the
  # investor, so an LP could allocate (and approve / verify) their own EOI.
  # Approved ones too: only they share the raise, and unapproving to set an amount sent the approval email again.
  # Tests H19-5, H19-H3 — features/security/eoi_workflow_flags.feature
  def allocate?
    unless_withdrawn(unless_allocations_locked(unless_spv_frozen(permissioned_employee?(:update))))
  end

  # Handing a hand-set allocation back to the calculation (H12)
  def clear_manual_allocation?
    unless_allocations_locked(unless_spv_frozen(permissioned_employee?(:update)))
  end

  def allocation_form?
    allocate?
  end

  # H19: the fields this user may send, in the InvestorKycPolicy pattern. Investors and RMs send the
  # participant fields only, so approval, allocation and Data Room flags they post are dropped.
  # Tests H19-4, H19-H3 — features/security/eoi_workflow_flags.feature
  def permitted_attributes
    fields = PARTICIPANT_ATTRIBUTES.dup
    # The firm's workflow flags
    fields += FIRM_ATTRIBUTES if firm_side?
    # Approving takes the Approver role wherever the flag is sent from, as the Approve button does (approve?)
    fields << :approved if firm_side? && user.has_cached_role?(:approver)
    fields + [{ documents_attributes: Document::NESTED_ATTRIBUTES, properties: {} }]
  end

  # Staff of the opportunity's firm, never through a signed shared link
  def firm_side?
    return false if signed_id_access?

    # A saved EOI: update rights on its opportunity (support falls back inside permissioned_employee?)
    return permissioned_employee?(:update) if record.is_a?(ExpressionOfInterest) && record.persisted?

    # A new EOI (asked with the class): a fund-side user; create? then checks it is their opportunity. A support
    # session acting as an investor sees and sends what that investor may
    !rm? && !user.curr_role_investor? && (user.curr_role == "employee" || support?)
  end

  private

  # The user's own investor record, or for a relationship manager one mapped to them
  def own_investor?(investor)
    investor.investor_entity_id == user.entity_id || (rm? && investor.rm_mappings.exists?(rm_entity_id: user.entity_id))
  end

  # E28 — a withdrawn interest can be read, noted on and deleted, nothing else
  def unless_withdrawn(allowed)
    return allowed unless allowed && record.try(:withdrawn?)

    @denial_message = "This interest was withdrawn by the investor."
    false
  end
end
