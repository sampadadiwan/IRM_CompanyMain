# EOIs are used to express interest in an investment opportunity. They can be created by investors and are associated with a specific investment opportunity. The EOI includes details such as the amount, allocation percentage, and whether it has been approved.

# The EOI can be created by RMs for their clients. The difference is when the EOI is approved the RMs client will be converted to the Funds investor, and the KYC associated with the EOI will be repointed to the new Investor. See EoiApprove

class ExpressionOfInterest < ApplicationRecord
  include WithFolder
  include ForInvestor
  include WithCustomField

  # === Associations ===
  belongs_to :entity
  belongs_to :user
  belongs_to :investor # Can be an end investor or RM
  belongs_to :eoi_entity, class_name: "Entity"
  belongs_to :investment_opportunity
  attr_readonly :investment_opportunity_id # never moves to another opportunity (funds_api_security_policy_plan.md, B)
  belongs_to :investor_kyc, optional: true
  belongs_to :investor_signatory, class_name: "User", optional: true

  has_many :noticed_events, as: :record, dependent: :destroy, class_name: "Noticed::Event"

  # === Rich Text ===
  has_rich_text :details

  # === Serialized Fields ===
  serialize :properties, type: Hash

  # === Validations ===
  validates :investor_name, length: { maximum: 100 }
  validates :investor_email, length: { maximum: 255 }
  validates_format_of :investor_email, with: URI::MailTo::EMAIL_REGEXP, multiline: true, if: -> { investor_email.present? }

  validate :check_amount
  validate :check_manual_allocation, if: -> { allocation_manual && allocation_amount_cents_changed? }

  # Set by hand, so InvestmentOpportunityJob keeps it (H11). Declared, not only a column, so the screens that show
  # it work before its migration has run.
  attribute :allocation_manual, :boolean, default: false

  # === Counter Cache for approved EOIs only ===
  counter_culture :investment_opportunity,
                  column_name: ->(eoi) { eoi.approved ? 'eoi_amount_cents' : nil },
                  delta_column: 'amount_cents',
                  column_names: {
                    ["expression_of_interests.approved = ?", true] => 'eoi_amount_cents'
                  }

  # === Monetize ===
  # Grid columns (openspec/changes/grid-columns-inline-settings — D21). STANDARD_COLUMNS: plain attributes, so the
  # report builder can query them. LIST_COLUMNS: what the Expressions of Interest list showed when it was a
  # hand-built table (rich cells are ExpressionOfInterestDecorator methods; "eoi_approved" stays on the Approved
  # cell, which features look inside). GRID_COLUMNS: list-only cells the columns editor offers, never reports.
  STANDARD_COLUMNS = {
    "Stakeholder" => "investor_name",
    "Amount" => "amount",
    "Approved" => "approved",
    "Verified" => "verified",
    "Data Room Access" => "show_data_room",
    "Allocation Percentage; text-end" => "allocation_percentage; text-end",
    "Allocation Amount; text-end" => "allocation_amount; text-end"
  }.freeze

  # Filterable fields offered as optional grid columns (not shown by default)
  ADDITIONAL_COLUMNS = {
    "Investor Email" => "investor_email",
    "eSign Completed" => "esign_completed",
    "Comment" => "comment"
  }.freeze
  LIST_COLUMNS = {
    "Created By" => "created_by_name",
    "Stakeholder" => "stakeholder_name",
    "Amount" => "amount",
    "Approved" => "approved_badge; eoi_approved",
    "Verified" => "verified_badge",
    "Data Room Access" => "data_room_badge",
    "Allocation Percentage" => "allocation_percentage_label; text-end",
    "Allocation Amount" => "allocation_amount; text-end"
  }.freeze
  GRID_COLUMNS = {
    "Created By" => "created_by_name",
    "Stakeholder (name)" => "stakeholder_name",
    "Approved (badge)" => "approved_badge; eoi_approved",
    "Verified (badge)" => "verified_badge",
    "Data Room Access (badge)" => "data_room_badge",
    "Allocation Percentage (%)" => "allocation_percentage_label; text-end"
  }.freeze

  monetize :amount_cents, :allocation_amount_cents,
           with_currency: ->(eoi) { eoi.investment_opportunity.currency }

  # === Scopes ===
  scope :approved, -> { where(approved: true) }
  scope :unapproved, -> { where(approved: false) }
  scope :verified, -> { where(verified: true) }
  scope :unverified, -> { where(verified: false) }
  # none until the column's migration has run, so the opportunity page and Allocate work as before until then
  scope :manually_allocated, -> { column_names.include?("allocation_manual") ? where(allocation_manual: true) : none }

  # === Callbacks ===
  before_save :update_approval
  before_save :release_manual_allocation
  before_save :update_percentage
  before_save :notify_approved
  after_create_commit :give_access_rights

  # === Validation Methods ===

  # Ensure amount is within the allowed range for the opportunity
  def check_amount
    errors.add(:amount, "Should be greater than #{investment_opportunity.min_ticket_size}") if amount < investment_opportunity.min_ticket_size

    errors.add(:amount, "Should be less than #{investment_opportunity.fund_raise_amount}") if amount > investment_opportunity.fund_raise_amount
  end

  # X21, X22 — a hand-set allocation must fit in the raise together with the other hand-set ones, and allocations
  # must be unlocked
  def check_manual_allocation
    return errors.add(:allocation_amount, "cannot be changed: allocations are locked") if investment_opportunity.lock_allocations
    return errors.add(:allocation_amount, "should be zero or more") if allocation_amount_cents.nil? || allocation_amount_cents.negative?

    others = investment_opportunity.expression_of_interests.manually_allocated.where.not(id:).sum(:allocation_amount_cents)
    available = investment_opportunity.fund_raise_amount_cents - others
    return if allocation_amount_cents <= available

    errors.add(:allocation_amount, "should be at most #{Money.new([available, 0].max, investment_opportunity.currency)}: what the other allocations set by hand leave of the raise")
  end

  # Called by the screens after a person's changes are assigned. Only a changed amount counts: the allocation form
  # always sends it, also when just Approved or Verified was ticked (E19)
  def mark_manual_allocation
    self.allocation_manual = true if allocation_amount_cents_changed?
  end

  def self.ransackable_attributes(_auth_object = nil)
    %w[allocation_amount allocation_percentage amount approved comment esign_completed investor_email investor_name show_data_room verified]
  end

  def self.ransackable_associations(_auth_object = nil)
    %w[investor investment_opportunity]
  end

  # === Callback Methods ===

  # Reset approval if the amount changes
  def update_approval
    self.approved = false if amount_cents_changed?
  end

  # E20 — resized below its hand-set allocation: that figure was for the old amount, so the next run works it out
  def release_manual_allocation
    self.allocation_manual = false if amount_cents_changed? && !allocation_amount_cents_changed? && allocation_amount_cents > amount_cents
  end

  # Calculate percentage allocated based on approved amount
  def update_percentage
    self.allocation_percentage = (100.0 * allocation_amount_cents / amount_cents)
  end

  # Notify users if EOI has just been approved
  def notify_approved
    return unless approved && approved_changed?

    investor.notification_users(with_tag: 'InvestmentOpportunity').each do |user|
      ExpressionOfInterestNotifier.with(record: self, entity_id:).deliver_later(user)
    end
  end

  # Grant investor access rights to the investment opportunity after EOI creation
  def give_access_rights
    AccessRight.create(
      entity_id:,
      owner: investment_opportunity,
      investor:,
      access_type: "InvestmentOpportunity",
      metadata: "Investor"
    )
  end

  # === Helper Methods ===

  # Path for storing EOI-related documents
  def folder_path
    "#{investment_opportunity.folder_path}/EOI/#{eoi_entity.name.delete('/')}"
  end

  # List of documents investor needs to submit
  def document_list
    investment_opportunity.buyer_docs_list&.split(",")
  end

  ################# eSign stuff follows ###################
end
