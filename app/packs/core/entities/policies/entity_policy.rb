class EntityPolicy < ApplicationPolicy
  class Scope < Scope
    def resolve
      if user.curr_role.to_sym == :investor
        scope.for_investor(user)
      else
        scope.none
      end
    end

    def resolve_admin
      if user.has_cached_role?(:super)
        scope
      elsif user.has_cached_role?(:support)
        scope.joins(:support_client_mappings).where(support_client_mappings: { user_id: user.id, enabled: true }).merge(Entity.where_permissions(:enable_support))
      end
    end
  end

  def index?
    true
  end

  def merge?
    user.has_cached_role?(:support)
  end

  def dashboard?
    true
  end

  # L12 — the stakeholder-name autocomplete is a fund-side tool: employees only (results are limited
  # to the firm's own linked stakeholders in EntitiesController#search). Test L12-7
  def search?
    user.curr_role_employee?
  end

  # Any signed-in user may open a company's page (B1). Investors land on their GP's page after
  # requesting access, and advisors and LPs open it from their portal. What they see there is
  # decided by full_details?: an unrelated user gets only the public profile (name, logo, type,
  # website). The old body read "own entity or not own entity", i.e. always true, and the page
  # showed every visitor the company's tax id and primary email.
  # Worked examples B1-X, B1-H — openspec/changes/fix-tenant-isolation-batch2/report.md#verification
  def show?
    true
  end

  # Tax id, primary email and the other non-public fields: the company's own users (and a group
  # parent), support, anyone who is a stakeholder user AT this company (its LPs' contacts), an
  # advisor holding a grant on it, and staff of a company that has it as a stakeholder (a GP
  # looking at its LP).
  def full_details?
    # Support in firms it may act in (SUP-3)
    return true if user.entity_id == record.id || support_for?(record)
    return true if user.entity_type == "Group Company" && user.entity&.child_ids&.include?(record.id)
    return true if InvestorAccess.exists?(user_id: user.id, entity_id: record.id)
    return true if InvestorAdvisor.exists?(user_id: user.id, entity_id: record.id)

    Investor.exists?(entity_id: user.entity_id, investor_entity_id: record.id)
  end

  def create?
    support?
  end

  # The New Entity form: whoever may create one (update? on a record with no id was support? alone)
  def new?
    create?
  end

  # Firm settings: the firm's own admin, or support in a firm it is mapped to (decided 2026-12-08:
  # mapped only, even for a firm the support user just created) (SUP-2)
  def update?
    ((user.entity_id == record.id) && user.has_cached_role?(:company_admin) && !user.investor_advisor?) || support_for?(record)
  end

  ENTITY_SETTING_ATTRIBUTES = [:id, :mailbox, :individual_kyc_doc_list, :non_individual_kyc_doc_list, :sandbox, :sandbox_emails, :cc,
                               :sandbox_numbers, :kyc_docs_note, :kyc_doc_first_wizard, :entity_bcc, :kyc_bank_account_types,
                               :db_dumps_enable, :db_dumps_retention_period, :db_dumps_email_enabled, :db_dumps_frequency,
                               :db_dumps_interval, :db_dumps_custom_days, :document_colors, :mcp_enabled, :mcp_allowed_roles,
                               :mcp_allowed_clients, :weekly_task_digest_enabled,
                               # M13 (OWASP 2026-11) K2 — the firm's maker–checker switch: company admins (update?) only
                               :approval_maker_checker,
                               { evergreen_labels: ["unit", *EvergreenLabels::OVERRIDABLE] },
                               { custom_flags: [], kpi_doc_list: [], mcp_allowed_roles_list: [], mcp_allowed_clients_list: [] }].freeze

  # E: the fields this user may send. permissions switches a firm's product features on and off, so only
  # support may set it (a company admin's edit form only shows them)
  def permitted_attributes
    fields = [:name, :url, :category, :founded, :entity_type, :pan, :custom_css, :funding_amount, :funding_unit, :details,
              :logo_url, :primary_email, :investor_categories, :instrument_types, :sub_domain, :enable_support, :currency,
              :units, :logo, { entity_setting_attributes: ENTITY_SETTING_ATTRIBUTES }]
    fields << { permissions: [] } if user.support?
    fields
  end

  def edit?
    update?
  end

  def destroy?
    false
  end

  # Off-boarding a client is a CapHive support action only — company admins must never be able to
  # switch off their own entity. Hidden once the entity is already deactivated.
  def deactivate?
    user.has_cached_role?(:support) && record.active?
  end

  def view_investments?
    user.entity_id == record.id || investment_access?
  end

  def investment_access?
    investor = Investor.for(user, record).first
    record.access_rights.investments.exists?(access_to_investor_id: investor.id)
  end

  def kpi_reminder?
    Entity.for_investor(user).collect(&:id).include?(record.id)
  end

  def db_dump?
    update? && record.entity_setting.db_dumps_enable
  end

  def permissioned_employee?(perm = nil)
    if perm.nil? || perm == :read
      user.entity_id == record.id
    else
      user.entity_id == record.id && user.has_cached_role?(:company_admin)
    end
  end
end
