class FolderPolicy < ApplicationPolicy
  include WorkflowablePolicyMethods # journey?, assign_workflow?

  def index?
    true
  end

  def data_rooms?
    true
  end

  def show?
    if user.investor_advisor?
      belongs_to_entity?(user, record) && record.owner && Pundit.policy(user, record.owner).show?
    else
      belongs_to_entity?(user, record)
    end
  end

  def download?
    create? && user.has_cached_role?(:company_admin)
  end

  def create?
    # D: the parent is in one of the user's firms (funds_api_security_policy_plan.md)
    # parent_for_callbacks: a parent already handed in (Folder.preload_parents on the index), else ancestry's
    # #parent as before, so a list of folders doesn't run one parent query per row here
    belongs_to_entity?(user, record) && parent_in_users_firms?(record.parent_for_callbacks)
  end

  def new?
    create?
  end

  def update?
    # Support only in firms it may act in (SUP-4)
    (create? || support_for?(record)) && !record.system?
  end

  def generate_report?
    update? && user.enable_user_llm_chat
  end

  def edit?
    update?
  end

  def destroy?
    false
  end

  def send_for_esign?
    user.entity_id == record.entity_id
  end

  # H1: bulk-approving the generated documents of one folder tree. The folder must be the user's own
  # firm's - the approval job only ever looks inside the user's firm - and the user must be allowed to
  # bulk-approve at all (DocumentPolicy#bulk_approve?: an approver employee, or support).
  # Worked examples H1-2, H1-3 — docs/security/security_review_2026_10.md#h1--bulk-document-approval
  def approve_documents?
    user.entity_id == record.entity_id && new_policy(Document).bulk_approve?
  end
end
