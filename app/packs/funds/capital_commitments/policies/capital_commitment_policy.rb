class CapitalCommitmentPolicy < FundBasePolicy
  include WorkflowablePolicyMethods # journey?, assign_workflow?

  COMMITMENT_TEMPLATE_TAGS = "Commitment Template".freeze
  STATEMENT_TEMPLATE_TAGS = ["SOA Template", "Investor Statement Template"].freeze

  def index?
    user.enable_funds
  end

  def create?
    permissioned_employee?(:create)
  end

  def report?
    update?
  end

  # funds-json-api-hardening ⑦ H9 X22: a folio's statement is the commitment page's own data — same access
  def statement?
    show?
  end

  def show?
    permissioned_employee? ||
      permissioned_investor?
  end

  # Emails filed on this commitment, and its address: the firm's own staff who can see it (smart-email-filing, D6).
  # Never the investor, who passes show? for their own commitment.
  def file_mail?
    belongs_to_entity?(user, record) && !user.curr_role_investor? && show?
  end

  # Account Entries Period Report, folio-level - mirrors show? (own folio is visible
  # to the investor it belongs to). Not an alias of report?, which maps to update?.
  def period_report?
    show?
  end

  def performance_chart?
    show?
  end

  def documents?
    true
  end

  def new?
    create?
  end

  # New Commitment from a stakeholder's Commitments tab opens the form with no fund: the form's
  # Fund select asks for one. Allowed when there is a fund the user may create commitments in.
  def new_without_fund?
    creatable_funds.any?
  end

  # The funds of the record's entity the user may create a commitment in: the new commitment
  # form's Fund select
  def creatable_funds
    Pundit.policy_scope!(user, Fund).where(entity_id: record.entity_id).order(:name).select do |fund|
      self.class.new(user, CapitalCommitment.new(fund:, entity_id: fund.entity_id)).create?
    end
  end

  def update?
    permissioned_employee?(:update)
  end

  def transfer_fund_units?
    update?
  end

  # The Workflow tab, loaded when opened: shown to whoever may assign a workflow (WorkflowablePolicyMethods)
  def workflow_tab?
    assign_workflow?
  end

  def preview?
    update?
  end

  # A verified KYC: as before (E9 even with no templates, the job then says "No templates found"). An unverified KYC:
  # only when a commitment template is set to generate without verified KYC (template-kyc-verification-toggle H4, E5)
  def generate_documentation?
    update? && !record.esign_completed && kyc_may_generate?(COMMITMENT_TEMPLATE_TAGS)
  end

  def generate_soa_form?
    generate_soa?
  end

  # As generate_documentation?, for statement templates (template-kyc-verification-toggle E6)
  def generate_soa?
    update? && kyc_may_generate?(STATEMENT_TEMPLATE_TAGS)
  end

  def edit?
    update?
  end

  def destroy?
    permissioned_employee?(:destroy)
  end

  private

  # Verified KYC: yes, without a template query. Unverified: an unticked template of these tags exists. No KYC: no.
  def kyc_may_generate?(owner_tags)
    kyc = record.investor_kyc
    return false if kyc.blank?
    return true if kyc.verified

    record.generatable_templates(owner_tags).any?
  end
end
