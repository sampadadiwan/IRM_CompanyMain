# EOIs are used to express interest in an investment opportunity. They can be created by investors and are associated with a specific investment opportunity. The EOI includes details such as the amount, allocation percentage, and whether it has been approved.

# The EOI can be created by RMs for their clients. The difference is when the EOI is approved the RMs client will be converted to the Funds investor, and the KYC associated with the EOI will be repointed to the new Investor. See EoiApprove

class ExpressionOfInterest < ApplicationRecord
  include WithFolder
  include ForInvestor
  include WithCustomField
  include WaitsForKyc # not approved until its KYC is verified, where the opportunity asks for one

  kyc_settings_from :investment_opportunity

  # === Associations ===
  belongs_to :entity
  belongs_to :user
  belongs_to :investor # Can be an end investor or RM
  belongs_to :eoi_entity, class_name: "Entity"
  belongs_to :investment_opportunity
  attr_readonly :investment_opportunity_id # never moves to another opportunity (funds_api_security_policy_plan.md, B)
  belongs_to :investor_signatory, class_name: "User", optional: true

  has_many :noticed_events, as: :record, dependent: :destroy, class_name: "Noticed::Event"
  # The firm's own notes on this interest, never the investor's to see (NotePolicy keeps them to the firm)
  has_many :notes, as: :owner, dependent: :destroy

  # === Rich Text ===
  has_rich_text :details

  # === Validations ===
  validates :investor_name, length: { maximum: 100 }
  validates :investor_email, length: { maximum: 255 }
  validates_format_of :investor_email, with: URI::MailTo::EMAIL_REGEXP, multiline: true, if: -> { investor_email.present? }

  validate :check_amount
  # X32, X33 — set by the controller when an investor sends or changes their own interest; staff and RMs are not limited
  attr_accessor :sent_by_investor

  validate :check_one_interest_per_kyc, if: -> { sent_by_investor && (new_record? || investor_kyc_id_changed?) }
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
    "Investor" => "investor_cell",
    "Status" => "status_badge; eoi_status",
    "KYC" => "kyc_badge",
    "Verified" => "verified_status",
    "Asked; amount-col" => "amount; amount-col",
    "Allocated; amount-col" => "allocated_cell; amount-col",
    "Share; text-end" => "share_label; text-end",
    "Data room" => "data_room_status"
  }.freeze
  # Shown to the firm only, whatever columns it chose
  FIRM_ONLY_COLUMNS = %w[comment verified verified_badge verified_status].freeze
  # Info icons in the list's header
  COLUMN_HELP = {
    "status_badge" => "Waiting: needs approval. Approved: shares the raise.",
    "kyc_badge" => "The KYC linked to this interest",
    "verified_status" => "Your firm's own check of this interest. Investors never see it",
    "allocated_cell" => "What the investor gets once allocations are worked out",
    "share_label" => "Allocated as a share of what they asked for",
    "data_room_status" => "Whether this investor can open the data room"
  }.freeze
  GRID_COLUMNS = {
    "Investor (with who added it)" => "investor_cell",
    "Status" => "status_badge; eoi_status",
    "KYC" => "kyc_badge",
    "Verified" => "verified_status",
    "Allocated" => "allocated_cell; text-end",
    "Share" => "share_label; text-end",
    "Data room" => "data_room_status",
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
  # A withdrawn interest stays on file, with the firm's notes, documents and tasks on it, but no longer takes part (E28).
  # The time is kept in json_fields; JSON_EXTRACT reads it on MySQL and on the tests' SQLite.
  WITHDRAWN_SQL = "JSON_EXTRACT(expression_of_interests.json_fields, '$.withdrawn_at') IS NOT NULL".freeze
  scope :withdrawn, -> { where(WITHDRAWN_SQL) }
  scope :active, -> { where("NOT (#{WITHDRAWN_SQL})") }
  scope :unapproved, -> { active.where(approved: false) }
  scope :verified, -> { where(verified: true) }
  scope :unverified, -> { where(verified: false) }
  scope :allocated, -> { where("expression_of_interests.allocation_amount_cents > 0") }

  # The lists' quick filters (?filter=). An unknown one shows everything still taking part
  QUICK_FILTERS = { "waiting" => "Awaiting approval", "approved" => "Approved", "allocated" => "Allocated",
                    "manual" => "Set by hand", "withdrawn" => "Withdrawn" }.freeze
  def self.quick_filter(key)
    { "waiting" => :unapproved, "approved" => :approved, "allocated" => :allocated, "manual" => :manually_allocated,
      "withdrawn" => :withdrawn }.fetch(key, :active).then { |name| public_send(name) }
  end

  def self.search_investor(text)
    return all if text.blank?

    # The name typed on the interest (an RM's client), or the investor's own
    like = "%#{sanitize_sql_like(text.to_s.strip)}%"
    where("expression_of_interests.investor_name LIKE :like OR expression_of_interests.investor_id IN (:ids)",
          like:, ids: Investor.where("investors.investor_name LIKE ?", like).select(:id))
  end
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
    errors.add(:amount, "must be at least #{investment_opportunity.min_ticket_size}") if amount < investment_opportunity.min_ticket_size

    errors.add(:amount, "must be at most #{investment_opportunity.fund_raise_amount}") if amount > investment_opportunity.fund_raise_amount
  end

  # X21, X22 — a hand-set allocation must fit in the raise together with the other hand-set ones, and allocations
  # must be unlocked
  def check_manual_allocation
    return errors.add(:allocation_amount, "cannot be changed: allocations are locked") if investment_opportunity.lock_allocations
    return errors.add(:allocation_amount, "should be zero or more") if allocation_amount_cents.nil? || allocation_amount_cents.negative?

    return if allocation_amount_cents <= free_to_allocate_cents

    errors.add(:allocation_amount, "must be at most #{Money.new([free_to_allocate_cents, 0].max, investment_opportunity.currency)}: what the other allocations set by hand leave of the raise")
  end

  # The most that can be set by hand here: the raise less what is set by hand on the others
  def free_to_allocate_cents
    others = investment_opportunity.expression_of_interests.manually_allocated.where.not(id:).sum(:allocation_amount_cents)
    investment_opportunity.fund_raise_amount_cents - others
  end

  # Sent by a relationship manager for a client they name, not for themselves (EoiApprove)
  def for_rm_client?
    investor_name.present? && user&.has_cached_role?(:rm)
  end

  # WaitsForKyc. A changed amount resets the approval (update_approval), so that is no approval
  def moves_forward?
    approved && will_save_change_to_approved? && !amount_cents_changed?
  end

  # WaitsForKyc: where a KYC is asked for, a verified one of somebody else must not open the way to approval. An interest
  # a relationship manager sent may name their client's KYC too: it moves to the client on approval (EoiApprove)
  def another_investors_kyc?
    return false unless investment_opportunity&.asks_for_kyc? && will_save_change_to_investor_kyc_id? && investor_kyc_id
    return true if investor_kyc.nil? || investor_kyc.entity_id != entity_id

    client_id = entity.investors.where(investor_name:, primary_email: investor_email).pick(:id) if for_rm_client?
    [investor_id, client_id].compact.exclude?(investor_kyc.investor_id)
  end

  # Whose KYC pays for this interest: the client once an RM's interest is approved, else the investor
  def kyc_investor_id
    return investor_id unless approved && for_rm_client?

    entity.investors.find_by(investor_name:, primary_email: investor_email)&.id || investor_id
  end

  # The KYCs the firm may link: that investor's own, never another's
  def linkable_kycs
    investment_opportunity.kycs_on_our_form(InvestorKyc.where(entity_id:, investor_id: kyc_investor_id))
  end

  # The investor's other interests here that still take part
  def other_interests
    self.class.active.where(investment_opportunity_id:, investor_id:).where.not(id:)
  end

  # X32, X33 — a second interest is for another of the investor's KYCs, so each must name its own
  def check_one_interest_per_kyc
    # One query: at most a few rows
    used = other_interests.pluck(:investor_kyc_id)
    return if used.empty?

    if investor_kyc_id.nil?
      errors.add(:investor_kyc, "must be chosen: you already have an interest in this opportunity")
    elsif used.include?(investor_kyc_id)
      errors.add(:investor_kyc, "is already used by another of your interests in this opportunity")
    elsif new_record? && used.include?(nil)
      errors.add(:base, "Choose a KYC for your first interest before you send another")
    end
  end

  def withdrawn_at
    Time.zone.parse(json_fields["withdrawn_at"].to_s)
  end

  def withdrawn?
    json_fields["withdrawn_at"].present?
  end

  # E28 — taken back by the investor: it gets nothing and opens nothing, but the record and all filed on it stay.
  # Without validation: an interest below a minimum ticket raised since must still be withdrawable
  def withdraw!
    self.json_fields = json_fields.merge("withdrawn_at" => Time.current.iso8601)
    assign_attributes(show_data_room: false, allocation_amount_cents: 0, allocation_manual: false)
    save!(validate: false)
  end

  # Called by the screens after a person's changes are assigned. Only a changed amount counts: the allocation form
  # always sends it, also when just Approved or Verified was ticked (E19)
  def mark_manual_allocation
    self.allocation_manual = true if allocation_amount_cents_changed?
  end

  # auth_object :investor: without what the firm keeps to itself, which a filter would otherwise give away
  def self.ransackable_attributes(auth_object = nil)
    fields = %w[allocation_amount allocation_percentage amount approved comment esign_completed investor_email investor_name show_data_room verified]
    auth_object == :investor ? fields - %w[allocation_amount allocation_percentage comment verified] : fields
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
  # Its name where another screen links to it: a note, a task, the Quick add popup
  def to_s
    "#{investor_name.presence || investor&.investor_name}'s interest"
  end

  # Path for storing EOI-related documents. A later interest of the same investor has its own folder, so deleting one
  # never takes the other's documents (H17)
  def folder_path
    path = "#{investment_opportunity.folder_path}/EOI/#{eoi_entity.name.delete('/')}"
    own_folder? ? "#{path} (#{id_or_random_int})" : path
  end

  # Interests that already share a folder keep it: only a new one gets its own
  def own_folder?
    earlier = self.class.where(investment_opportunity_id:, eoi_entity_id:)
    earlier = earlier.where(id: ...id) if id
    return false unless earlier.exists?

    document_folder_id.nil? || self.class.where(document_folder_id:).where.not(id:).none?
  end

  # List of documents investor needs to submit
  def document_list
    investment_opportunity.buyer_docs_list&.split(",")
  end

  ################# eSign stuff follows ###################
end
