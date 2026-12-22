class IncomingEmailPolicy < ApplicationPolicy
  # The firm's emails. Wider than show? on purpose: the mail add-ins look an email up here and then check its
  # record themselves, so screens must not list from this scope alone.
  class Scope < Scope
    def resolve
      # E36 — a group company's staff also work on its child firms' records, as #users_firm? allows
      firm_ids = [user.entity_id]
      firm_ids += user.entity.child_ids if user.entity_type == "Group Company"
      scope.where(entity_id: firm_ids)
    end
  end

  # Fund staff of the record's firm who can see the record: they may read its emails, file to it and use its
  # address. Never an investor or their advisor, whose own KYC and commitments would otherwise pass show?.
  # E22, X7, X9 — openspec/changes/smart-email-filing/business-rules.md
  def self.staff_may_file?(user, owner)
    policy = new(user, IncomingEmail)
    owner.present? && policy.staff_of?(owner.entity_id) && Pundit.policy!(user, owner).file_mail?
  end

  # Waiting emails for the Needs Filing list: a company admin's whole firm, anyone else's own (E10)
  class NeedsFilingScope < Scope
    def resolve
      waiting = super.needs_filing
      user.has_cached_role?(:company_admin) ? waiting : waiting.where(sender_user_id: user.id)
    end
  end

  # The same list outside a controller (the page's count, redrawn after filing one)
  def self.needs_filing(user)
    NeedsFilingScope.new(user, IncomingEmail).resolve
  end

  # Signed in as fund staff of that firm; not through a one-off link
  def staff_of?(entity_id)
    users_firm?(user, entity_id) && !user.curr_role_investor? && !signed_id_access?
  end

  def index?
    user.has_cached_role?(:company_admin) || super_user?
  end

  # The Needs Filing page sits under Stakeholders and follows its switch
  def needs_filing?
    user.enable_investors && !user.curr_role_investor?
  end

  # Waiting: company admins and whoever sent it in (X8). Filed: whoever can see the record it is on.
  def show?
    return false unless staff_of?(record.entity_id)
    return true if user.has_cached_role?(:company_admin)
    return record.sender_user_id == user.id if record.waiting?

    # A record deleted since is for admins only
    record.owner.present? && owner_policy.show?
  end

  # M22 — a filed email is attached to its owner's record, so it must be in the user's firms, its owner
  # too, and the user must be allowed to update that owner (filing against a record changes it). An
  # email without an owner needs only the firm check. SendGrid and the mail add-ins don't come here.
  # Worked examples M22-1, M22-2, M22-H — docs/security/security_review_2026_10.md#core--misc--medium-and-low
  def create?
    # 1. The email and its owner are the user's firms' (M22-1)
    return false unless belongs_to_entity?(user, record) && parent_in_users_firms?(record.owner)
    # 2. No owner: nothing more to check
    return true if record.owner.nil?

    # 3. The user may update the owner (M22-H)
    owner_policy&.update? || false
  end

  def new?
    create?
  end

  def update?
    show?
  end

  def edit?
    update?
  end

  # Open the "File" / "Move" popup
  def move?
    show?
  end

  def move_form?
    move?
  end

  # X6, X7 — file this email on that record: same firm, and a record the user can see
  def file_to?(owner)
    move? && owner.entity_id == record.entity_id && self.class.staff_may_file?(user, owner)
  end

  def destroy?
    update? || support?
  end
end
