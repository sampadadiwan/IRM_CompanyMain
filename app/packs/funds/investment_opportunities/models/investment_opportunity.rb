class InvestmentOpportunity < ApplicationRecord
  include ForInvestor
  include WithFolder
  include WithDataRoom
  include WithCustomField
  include InvestorsGrantedAccess
  include SpvSource # spv_conversions / spv_converted? (openspec/changes/us-spv-vehicle-and-conversion ③)

  NOTIFICATION_METHODS = %w[notify_open_for_interests notify_allocation].freeze

  update_index('investment_opportunity') { self if index_record? }

  belongs_to :entity, touch: true
  has_many :access_rights, as: :owner, dependent: :destroy
  has_many :expression_of_interests, dependent: :destroy

  has_many :ci_track_records, as: :owner, dependent: :destroy
  has_many :ci_widgets, as: :owner, dependent: :destroy

  has_many :noticed_events, as: :record, dependent: :destroy, class_name: "Noticed::Event"

  has_rich_text :details

  # "Ask for KYC": an investor onboarded into this opportunity gets a blank KYC to fill in (InvestorOnboarding#asks_for_kyc?).
  # Declared, not only a column, so the screens work before its migration has run.
  attribute :ask_for_kyc, :boolean, default: false

  validates :company_name, :fund_raise_amount_cents, :min_ticket_size_cents,
            :currency, :last_date, presence: true

  validates :fund_raise_amount, :min_ticket_size, numericality: { greater_than: 0 }
  validates :company_name, length: { maximum: 100 }
  validates :currency, length: { maximum: 10 }
  validates :tag_list, length: { maximum: 120 }

  include FileUploader::Attachment(:logo)
  include FileUploader::Attachment(:video)

  before_validation :set_currency
  def set_currency
    self.currency ||= entity.currency
  end

  # Grid columns (openspec/changes/grid-columns-inline-settings — D21): what the Investment Opportunities row view
  # (?view=row) showed when it was a hand-built table — all plain attributes, so they are also the list's own.
  STANDARD_COLUMNS = {
    "Company Name" => "company_name",
    "Tags" => "tag_list",
    "Fund Raise Amount" => "fund_raise_amount",
    "Min Ticket Size" => "min_ticket_size",
    "Last Date" => "last_date",
    "Currency" => "currency"
  }.freeze

  # Filterable fields offered as optional grid columns (not shown by default)
  ADDITIONAL_COLUMNS = {
    "Lock Allocations" => "lock_allocations",
    "Lock EOI" => "lock_eoi",
    "Shareable" => "shareable"
  }.freeze

  # Grid-only: the money readers of the filterable valuation_cents / eoi_amount_cents, kept out of the report
  # builder (which reads STANDARD/ADDITIONAL as queryable columns)
  GRID_COLUMNS = {
    "Status" => "status_badge",
    "Valuation" => "valuation",
    "EOI Amount" => "eoi_amount"
  }.freeze
  LIST_COLUMNS = {
    "Company Name" => "company_name",
    "Status" => "status_badge",
    "Tags" => "tag_list",
    "Fund Raise Amount" => "fund_raise_amount",
    "Approved" => "eoi_amount",
    "Min Ticket Size" => "min_ticket_size",
    "Last Date" => "last_date",
    "Currency" => "currency"
  }.freeze

  # Closing soon: the last date is this near
  CLOSING_SOON_DAYS = 7

  # Taking interests or not, as #accepting_eois?
  scope :open_to_eois, -> { where(lock_eoi: [false, nil]).where(last_date: Time.zone.today..) }
  scope :closed_to_eois, -> { where(lock_eoi: true).or(where(last_date: ...Time.zone.today)) }
  scope :allocations_locked, -> { where(lock_allocations: true) }
  scope :converted_to_spv, -> { where(id: SpvConversion.live.select(:investment_opportunity_id)) }

  # The list's quick filters (?filter=). An unknown one shows everything
  QUICK_FILTERS = { "open" => :open_to_eois, "closed" => :closed_to_eois, "locked" => :allocations_locked,
                    "converted" => :converted_to_spv }.freeze
  def self.quick_filter(key)
    QUICK_FILTERS.key?(key) ? public_send(QUICK_FILTERS[key]) : all
  end

  def self.search_text(text)
    return all if text.blank?

    where("investment_opportunities.company_name LIKE :like OR investment_opportunities.tag_list LIKE :like",
          like: "%#{sanitize_sql_like(text.to_s.strip)}%")
  end

  monetize :fund_raise_amount_cents, :valuation_cents,
           :min_ticket_size_cents, :eoi_amount_cents, with_model_currency: :currency

  def name
    company_name
  end

  def folder_path
    "/InvestmentOpportunity/#{company_name.delete('/')}"
  end

  def document_tags
    %w[Template Document]
  end

  def document_list
    nil
  end

  def investors
    Investor.owner_access_rights(self, nil)
  end

  # Who the notices below go to
  def contacts
    OpportunityContacts.new(self)
  end

  def notify_open_for_interests
    notify_contacts(email_method: :notify_open_for_interests, msg: "New Investment Opportunity: #{name}")
  end

  def notify_allocation
    notify_contacts(email_method: :notify_allocation, msg: "Allocation completed for Investment Opportunity: #{name}")
  end

  # One notice for each contact of each investor with access
  def notify_contacts(**params)
    contacts.each do |investor, user|
      InvestmentOpportunityNotifier.with(record: self, investor_id: investor.id, entity_id:, **params).deliver_later(user)
    end
  end

  # Whether investors may still send or resize an EOI: not locked, and the last date (inclusive) not passed
  def accepting_eois?
    !lock_eoi && !eoi_deadline_passed?
  end

  def eoi_deadline_passed?
    last_date.present? && last_date < Time.zone.today
  end

  def closing_soon?
    accepting_eois? && last_date <= Time.zone.today + CLOSING_SOON_DAYS
  end

  # An investor sees their allocation only once it is locked, where the firm can lock allocations (the SPV feature).
  # The other firms cannot, so their investors see it as soon as it is worked out
  def allocations_shown_to_investors?
    lock_allocations || !entity.permissions.enable_spv?
  end

  # What people set by hand, approved or not: kept, and taken off the raise, when the allocation is run (H11)
  def manual_allocation_cents
    expression_of_interests.manually_allocated.sum(:allocation_amount_cents)
  end

  def percentage_raised
    ((eoi_amount_cents * 100.0) / fund_raise_amount_cents).round(2)
  end

  def to_s
    company_name
  end

  after_commit :update_investor_entity
  # This is to bust any cached dashboards showing the commitments
  def update_investor_entity
    investors.each do |i|
      i.investor_entity&.touch
    end
  end
  # rubocop:enable Rails/SkipsModelValidations

  def default_currency_units
    currency == "INR" ? "Crores" : "Million"
  end
end
