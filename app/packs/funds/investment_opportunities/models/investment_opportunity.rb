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
    "Valuation" => "valuation",
    "EOI Amount" => "eoi_amount"
  }.freeze
  LIST_COLUMNS = STANDARD_COLUMNS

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

  def notify_open_for_interests
    investors.each do |investor|
      investor.notification_users(with_tag: 'InvestmentOpportunity').each do |user|
        InvestmentOpportunityNotifier.with(record: self, investor_id: investor.id, entity_id: entity_id, email_method: :notify_open_for_interests, msg: "New Investment Opportunity: #{name}").deliver_later(user)
      end
    end
  end

  def notify_allocation
    investors.each do |investor|
      investor.notification_users(with_tag: 'InvestmentOpportunity').each do |user|
        InvestmentOpportunityNotifier.with(record: self, investor_id: investor.id, entity_id: entity_id, email_method: :notify_allocation, msg: "Allocation completed for Investment Opportunity: #{name}").deliver_later(user)
      end
    end
  end

  # Whether investors may still send or resize an EOI: not locked, and the last date (inclusive) not passed
  def accepting_eois?
    !lock_eoi && !eoi_deadline_passed?
  end

  def eoi_deadline_passed?
    last_date.present? && last_date < Time.zone.today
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
