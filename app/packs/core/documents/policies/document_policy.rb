class DocumentPolicy < ApplicationPolicy
  def index?
    user.enable_documents || support?
  end

  def bulk_actions?
    index?
  end

  def show?
    # Stray import zips are for the fund's audit trail only - never shown outside the owning entity
    return false if record.import_archive? && !belongs_to_entity?(user, record) && !user.support?

    record.public_visibility ||
      (
        user.enable_documents && belongs_to_entity?(user, record) &&
        (user.has_cached_role?(:company_admin) || (owner_visible? && !record.folder.private))
      ) ||
      # Cheap checks first: show_investor? runs a multi-join query that is discarded for a
      # switched-in advisor anyway.
      (user.enable_documents && !user.investor_advisor? && show_investor?) ||
      (owner_visible? && !record.folder.private && not_generated_or_approved)
  end

  # Optional per-request memo of "can this user see that owner?", keyed by [owner_type, owner_id].
  # A list of a client's documents has many documents per owner (one commitment, one fund), so
  # DocumentPolicy.ids_a_switched_advisor_can_open shares one memo across the whole list.
  attr_writer :owner_visibility

  def owner_visible?
    return false if record.owner.blank?

    key = [record.owner_type, record.owner_id]
    return @owner_visibility[key] if @owner_visibility&.key?(key)

    visible = owner_policy.show?
    @owner_visibility[key] = visible if @owner_visibility
    visible
  end

  # B3 (b), "documents follow funds": the ids, out of `relation`, that an advisor switched into a
  # client can actually OPEN. Their list (Document.for_investor) used to show everything shared
  # with the client investor - with a 7-day download link per row - while show? (above) only lets
  # a switched advisor open a document whose owner they can see (e.g. a commitment in a fund they
  # were given) or a public one. Filtering the list through show? makes the two the same rule, by
  # construction. Runs only for switched advisors; the candidate set is one client's documents.
  # Worked examples B3-1, B3-H — openspec/changes/fix-tenant-isolation-batch2/report.md#verification
  def self.ids_a_switched_advisor_can_open(user, relation)
    ids_user_can_open(user, relation)
  end

  # The ids, out of `relation`, that show? lets `user` open - the list then shows exactly what a
  # click would open, by construction. Loads and checks every document, so it is only for small
  # candidate sets: a switched advisor's view of one client (above), and an LP without document
  # access (DocumentsController#only_documents_user_can_open). Fund staff, whose candidates are a
  # whole folder tree, go through openable_by_firm_staff instead.
  # Each owner is checked once per call (owner_visibility memo), not once per document.
  def self.ids_user_can_open(user, relation)
    candidate_ids = relation.unscope(:order, :select).select("documents.id")
    # Memoised on the user object (current_user lives for one request): a folder page builds this
    # list more than once (the folder gate, then the documents).
    cache = user.instance_variable_get(:@openable_document_ids) ||
            user.instance_variable_set(:@openable_document_ids, {})
    cache_key = [user.entity_id, candidate_ids.to_sql]
    return cache[cache_key] if cache.key?(cache_key)

    owner_visibility = {}
    # Full rows: Document's after_initialize reads columns beyond what show? needs, so a narrowed
    # select raises MissingAttributeError. Fine for the small sets this is used for, in batches.
    cache[cache_key] = Document.where(id: candidate_ids)
                               .includes(:folder, :owner).find_each.filter_map do |document|
      policy = new(user, document)
      policy.owner_visibility = owner_visibility
      document.id if policy.show?
    end
  end

  # show?, restated in SQL for a whole list: the documents of `relation` that `user` can open, as a
  # relation. For fund-side staff who are not company admins, whose folder panel spans a whole
  # folder tree of their own firm - thousands of documents - so loading each one through show?
  # (ids_user_can_open) is too heavy. Only the owners are checked in Ruby, once each, through the
  # same owner policy show? uses. Clause by clause, against show?:
  #   import archive  - not openable outside the user's firms (support excepted)
  #   1 public_visibility                                     -> public
  #   2 enable_documents, user's firm, owner visible, folder not private (non-admin staff)
  #   3 enable_documents, not an advisor, show_investor?      -> for_investor + not_pending_approval
  #   4 owner visible, folder not private, not pending approval
  def self.openable_by_firm_staff(user, relation)
    base = relation.unscope(:order, :select, :includes)
    firm_ids = [user.entity_id]
    firm_ids += user.entity.child_ids if user.entity_type == "Group Company"
    non_private = Folder.where(private: [false, nil]).select(:id)

    openable = base.where(public_visibility: true)

    owned = visible_owners_condition(user, base)
    if owned
      owned_in_open_folder = base.where(owned).where(folder_id: non_private)
      openable = openable.or(owned_in_open_folder.not_pending_approval)
      openable = openable.or(owned_in_open_folder.where(entity_id: firm_ids)) if user.enable_documents
    end

    if user.enable_documents && !user.investor_advisor?
      base.distinct.pluck(:entity_id).each do |entity_id|
        shared = Document.for_investor(user, entity_id).not_pending_approval.select("documents.id")
        openable = openable.or(base.where(id: shared))
      end
    end

    openable = openable.where(entity_id: firm_ids).or(openable.not_import_archive) unless user.support?
    openable
  end

  # SQL condition matching the documents of `base` whose owner `user` can see (owner_policy.show?,
  # as owner_visible? asks it), or nil when there are none. One policy check per distinct owner.
  def self.visible_owners_condition(user, base)
    visible = base.where.not(owner_id: nil).distinct.pluck(:owner_type, :owner_id)
                  .group_by(&:first).filter_map do |owner_type, pairs|
      klass = owner_type.safe_constantize
      next unless klass

      ids = []
      klass.where(id: pairs.map(&:last)).find_each { |owner| ids << owner.id if Pundit.policy(user, owner).show? }
      [owner_type, ids] if ids.any?
    end
    return nil if visible.empty?

    clauses = visible.map do |owner_type, ids|
      Document.sanitize_sql_array(["(documents.owner_type = ? AND documents.owner_id IN (?))", owner_type, ids])
    end
    "(#{clauses.join(' OR ')})"
  end

  def not_generated_or_approved
    # Signed docs (completed esign flow) are never "pending approval" even though they have from_template_id set.
    # Use subject_to_approval? which already excludes signed docs, instead of checking from_template_id directly.
    !record.subject_to_approval? || record.approved
  end

  def create?
    # D: a document lands in its folder's firm, so the folder must be the user's firm's (employees) or the
    # owner's firm's (uploads through an owner, including an outside deal investor)
    (user.enable_documents && permissioned_employee?(:update) && parent_in_users_firms?(record.folder)) ||
      (record.owner && owner_policy.update? && folder_in_owners_firm?) ||
      # The DealInvestor/CapitalCommitment are cases where other users can attach documents to the document owner which is not created by them
      (record.owner && record.owner_type == "DealInvestor" && owner_policy.show? && folder_in_owners_firm?)
    # || (record.owner && record.owner_type == "CapitalCommitment" && owner_policy.show?)
  end

  def new?
    create?
  end

  def download?
    index?
  end

  def update?
    (
      permissioned_employee?(:update) ||
      (record.owner && owner_policy.update?) ||
      allow_external?(:write)
    ) && !record.locked # Ensure locked documents cannot be changed
  end

  # remove user check in next iteration - only check email
  def send_for_esign?
    update? && !record.sent_for_esign && record.e_signatures.all? { |esign| esign.email.present? } && !record.esign_expired? && record.approved && esign_refusal.nil?
  end

  # X6, X7 — why this document may not go out for signature: its US SPV member is not eligible yet. nil for every other
  # document. Asked last above, so only a document that is otherwise ready costs its queries
  # openspec/changes/us-spv-investor-onboarding/business-rules.md#3-screening-and-gate--phase-3
  def esign_refusal
    return @esign_refusal if defined?(@esign_refusal)

    @esign_refusal = SpvEligibility.esign_refusal(record)
  end

  def resend_for_esign?
    update? && record.resend_for_esign? && esign_refusal.nil?
  end

  def force_send_for_esign?
    update? && record.sent_for_esign && record.e_signatures.all? { |esign| esign.email.present? } && user.has_cached_role?(:company_admin) && esign_refusal.nil?
  end

  def send_all_for_esign?
    user.enable_documents && user.has_cached_role?(:company_admin)
  end

  def cancel_esign?
    update? && user.has_cached_role?(:company_admin) && record.sent_for_esign && !record.esign_expired? && !record.esign_failed? && !record.esign_voided?
  end

  def extend_esign_expiry?
    update? && record.entity.entity_setting.esign_supports?(:extend_expiry) && record.sent_for_esign && !record.esign_expired? && !record.esign_failed? && !record.esign_voided? && !record.esign_completed?
  end

  def send_esign_reminder?
    update? && record.entity.entity_setting.esign_supports?(:reminders) && record.sent_for_esign && !record.esign_expired? && !record.esign_failed? && !record.esign_voided? && !record.esign_completed?
  end

  def fetch_esign_updates?
    res = update? && record.sent_for_esign && !record.esign_expired? && !record.esign_failed? && !record.esign_voided?
    if record.entity.entity_setting.esign_provider == "Docusign" && !Rails.env.test?
      # hit the docusign api every 15 minutes
      eligible_for_update = record.last_status_updated_at.nil? || record.last_status_updated_at < 900.seconds.ago
      res && eligible_for_update
    else
      res
    end
  end

  def edit?
    update?
  end

  def approve?
    update? && record.to_be_approved? && user.has_cached_role?(:approver)
  end

  def unapprove?
    update? && record.approved && user.has_cached_role?(:approver)
  end

  # H1: the "Approve Generated Documents" page (approve by date range, and "Approve KYC Docs" on the
  # KYC list) approves every unapproved generated document of the user's firm in one go - and can
  # email them to LPs. It needs what approving one document needs, the approver role, held by an
  # employee of the firm with documents enabled; or support. Company admin alone is not enough here,
  # as it is not enough for approve? - keep the two in step if that ever changes.
  # The record is the Document class: there is no single document to check.
  # Worked examples H1-1, H1-H, H1-H2, H1-X, H1-X2 — docs/security/security_review_2026_10.md#h1--bulk-document-approval
  def bulk_approve?
    (user.enable_documents && user.curr_role_employee? && user.has_cached_role?(:approver)) || support?
  end

  # SECURITY (finding H7): publishing a document (public_visibility makes show? return true for
  # any user, beyond the owning entity) is a privileged action limited to company admins — not
  # every user who can edit the document. Enforced server-side in DocumentsController on both
  # create and update, so it cannot be flipped via mass assignment.
  def set_public_visibility?
    update? && user.has_cached_role?(:company_admin)
  end

  def destroy?
    (permissioned_employee?(:destroy) &&
    !record.signed? && # cannot delete signed documents
    (!record.sent_for_esign || record.esign_expired? || record.esign_failed? || record.esign_voided?)) ||
      support_for?(record) # support only in firms it may act in (SUP-4)
  end

  # The owning firm's staff reading their own document: an employee of the document's firm (or of its
  # parent group company) who can open it. The ONE rule behind review comments, the reading notice
  # and the Viewed By tab (pdf-viewer-enhancements D1). Cheap tests first, so an LP costs no queries.
  # Worked examples E29, E33, E47, X8, X10 - openspec/changes/pdf-viewer-enhancements/business-rules.md
  def fund_side?
    user.present? && user.curr_role_employee? && belongs_to_entity?(user, record) && show?
  end

  # A document that belongs to ONE stakeholder's own record (their commitment, a remittance or distribution
  # payment of it, their KYC) is shared only with that stakeholder, whatever access right reaches it. Folder
  # grants cascade onto every document below the folder (FolderAccessJob, Folder#set_parent_permissions,
  # Document#setup_access_rights), so a grant on a fund's own folder also landed on every other LP's
  # commitment documents. Fund-wide documents (owner Fund, CapitalCall, Folder, none, ...) are not affected.
  # Worked example DOCUMENTS-COV-1/2 — features/security/fund_root_folder_grant.feature
  LP_OWNED_DOCUMENT_TABLES = {
    "CapitalCommitment" => "capital_commitments",
    "CapitalRemittance" => "capital_remittances",
    "CapitalDistributionPayment" => "capital_distribution_payments",
    # KYC owner_type is the STI base class; the subclasses cover legacy rows
    "InvestorKyc" => "investor_kycs", "IndividualKyc" => "investor_kycs", "NonIndividualKyc" => "investor_kycs"
  }.freeze

  # US eligibility evidence and tax forms (us-spv-investor-onboarding, Security item 8) sit in the KYC's folder tree, so a
  # folder grant could reach them too. No access right ever shares them: an investor opens their own through the KYC's
  # policy (owner_visible?). By owner type alone, so no new table is read here
  KYC_EVIDENCE_OWNERS = %w[InvestorEligibilityDeclaration InvestorTaxForm].freeze

  # SQL for Document.for_investor: keep a document unless it is LP-owned and its owner's investor is not the
  # viewer's stakeholder row (the `investors` row for_investor joins). One primary-key lookup per LP-owned row.
  LP_OWNED_DOCUMENT_CONDITION = begin
    types = LP_OWNED_DOCUMENT_TABLES.keys.map { |t| "'#{t}'" }.join(", ")
    own = LP_OWNED_DOCUMENT_TABLES.map do |type, table|
      "(documents.owner_type = '#{type}' AND EXISTS (SELECT 1 FROM #{table} lp_owner " \
        "WHERE lp_owner.id = documents.owner_id AND lp_owner.investor_id = investors.id))"
    end
    evidence = KYC_EVIDENCE_OWNERS.map { |t| "'#{t}'" }.join(", ")
    "(documents.owner_type IS NULL OR documents.owner_type NOT IN (#{types}, #{evidence}) OR #{own.join(' OR ')})"
  end.freeze

  def show_investor?
    not_generated_or_approved && Document.for_investor(user, record.entity)
                                         .where("documents.id=?", record.id).first.present?
  end

  def send_document_notification?
    update?
  end

  # The list row's Actions menu (DocumentsController#row_actions): opening it needs only show?;
  # the items in it are each gated on their own rule (update?, destroy?)
  def row_actions?
    show?
  end

  # One Documents-list row (DocumentsController#list_row), fetched by the "document generated" toast
  def list_row?
    show?
  end

  def show_email_list?
    update?
  end

  def verify_accessibility?
    show?
  end

  # AI "Fix Me" on a template: gated to company admins (the same tier who
  # manages templates) since it edits legal document templates, even though
  # the result is always a new draft — the source template is never overwritten.
  # Named to match the DocumentsController#run_fix action (Pundit infers the
  # policy method from the action name via the bare `authorize @document` in
  # set_document).
  def run_fix?
    update? && record.template? && user.has_cached_role?(:company_admin)
  end

  # Template check card's "Check now": anyone who may edit the template (X5, X7). Seeing the card
  # needs only show? (add-sablon-template-check, card ⑤ Access).
  def check_template?
    update? && record.template?
  end

  private

  # A document uploaded through its owner lands in the owner's firm: a folder of any other firm is refused
  def folder_in_owners_firm?
    owner_firm = record.owner.is_a?(Entity) ? record.owner.id : record.owner.try(:entity_id)
    # No folder named (it is set from the owner on save), or an owner with no firm: nothing to compare
    return true if record.folder.nil? || owner_firm.nil?

    record.folder.entity_id == owner_firm
  end
end
