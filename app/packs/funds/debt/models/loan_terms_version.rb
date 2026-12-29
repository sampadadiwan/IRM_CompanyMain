# ② One version of a loan's agreed terms. draft → submitted → active → superseded; a rejection returns it to draft.
# Anyone with the Approver role approves, the preparer included (H16). WithApprovalMakers keeps the log of who prepared
# it, for the page and the audit trail. State changes go through LoanTermsAction.
# Worked examples H6, H7, H9, H16, X4 — openspec/changes/debt-fund-management/business-rules.md#1-terms-schedule-and-draws--phase-1
class LoanTermsVersion < ApplicationRecord
  include WithApprovalMakers

  STATUSES = { "draft" => "Draft", "submitted" => "Waiting for approval", "active" => "Active", "superseded" => "Replaced" }.freeze
  SENIORITIES = ["Senior secured", "Senior unsecured", "Mezzanine", "Subordinated"].freeze

  audited associated_with: :investment_instrument

  belongs_to :entity
  belongs_to :investment_instrument
  belongs_to :source_document, class_name: "Document", optional: true
  belongs_to :approved_by, class_name: "User", optional: true
  # The description the terms were filled in from, if any
  belongs_to :loan_terms_draft, optional: true
  attr_readonly :entity_id, :investment_instrument_id, :version_no

  before_validation :copy_list_columns

  validates :status, inclusion: { in: STATUSES.keys }
  validates :schedule_source, inclusion: { in: %w[built uploaded] }
  validates :version_no, uniqueness: { scope: :investment_instrument_id }
  validates :rating, length: { maximum: 20 }
  validates :seniority, inclusion: { in: SENIORITIES }, allow_blank: true
  validates :security_note, :source_reference, length: { maximum: 250 }
  validates :rejection_reason, length: { maximum: 500 }
  # Approved terms never change; a change is a new version (H6)
  validate :approved_terms_locked, on: :update

  # { version id => "Meera Iyer and Rahul Rao" } for a page that lists versions: two queries however many there are.
  # LoanTermsAction logs everyone who saves, so the log alone is complete
  def self.preparer_names(ids)
    logged = ApprovalMaker.where(approvable_type: polymorphic_name, approvable_id: ids).order(:id).pluck(:approvable_id, :user_id)
    # Deactivated people still prepared it
    people = User.with_deleted.where(id: logged.map(&:last).uniq).index_by(&:id)
    logged.group_by(&:first).transform_values { |rows| rows.filter_map { |_, user_id| people[user_id]&.full_name }.uniq.to_sentence }
  end

  def editable? = status == "draft"
  def submitted? = status == "submitted"
  def status_label = STATUSES[status]
  def uploaded? = schedule_source == "uploaded"

  # Something agreed isn't calculated: a term that is only recorded, or a sentence of the description (E38)
  def partly_modelled? = LoanTerms.partly_modelled?(terms) || (!uploaded? && loan_terms_draft&.cash_not_modelled?) || false

  # Read by WithApprovalMakers, as FundLedgerJournal does
  def approved = status.in?(%w[active superseded])
  def approved_by_user_id = approved_by_id
  def skip_journey? = false

  private

  # Columns lists and reports filter on, always copied from the terms
  def copy_list_columns
    t = terms || {}
    self.maturity_on = LoanTerms.date(t["maturity_on"])
    self.rate_type = uploaded? ? nil : t.dig("interest", "type").presence
  end

  def approved_terms_locked
    return unless status_was.in?(%w[active superseded])

    errors.add(:base, "Approved terms can't be changed. Create a new version") if terms_changed? || effective_from_changed? || schedule_source_changed?
  end
end
