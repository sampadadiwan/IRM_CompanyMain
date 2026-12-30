class Allocation < ApplicationRecord
  include ForInvestor
  include WithFolder
  include WithCustomField
  include RansackerAmounts.new(fields: %w[amount])
  include Trackable.new(on: %i[create update])

  belongs_to :offer
  belongs_to :interest
  belongs_to :secondary_sale
  attr_readonly :secondary_sale_id # never moves to another sale (funds_api_security_policy_plan.md, B)
  belongs_to :entity

  validates :quantity, presence: true
  validate :valid_match?
  validate :buyer_kyc_verified, on: :create
  # The offer and the interest it matches must both belong to this allocation's own sale (C)
  validate do
    sale_id = secondary_sale_id_in_database || secondary_sale_id
    errors.add(:offer, "must be in this allocation's sale") if offer && offer.secondary_sale_id != sale_id
    errors.add(:interest, "must be in this allocation's sale") if interest && interest.secondary_sale_id != sale_id
  end

  monetize :amount_cents, with_currency: ->(s) { s.entity.currency }

  # The Allocations list's columns before a firm chooses its own (openspec/changes/grid-columns-inline-settings —
  # D21). Plain attributes only, so the report builder can query them.
  STANDARD_COLUMNS = {
    "Allocation Quantity" => "quantity",
    "Allocation Price" => "price",
    "Allocation Amount" => "amount",
    "Notes" => "notes",
    "Verified" => "verified"
  }.freeze
  # Exactly what the list showed when it was a hand-built table. The offer / interest cells are AllocationDecorator
  # methods named after the Ransack sort attributes the list sorted by, so the heading sort links keep working.
  LIST_COLUMNS = {
    "Offer" => "offer_full_name",
    "Offer Investor" => "offer_investor_investor_name",
    "Offer Price" => "offer_price",
    "Offer Quantity" => "offer_quantity",
    "Interest" => "interest_buyer_entity_name",
    "Interest Investor" => "interest_investor_investor_name",
    "Interest Price" => "interest_price",
    "Interest Quantity" => "interest_quantity"
  }.merge(STANDARD_COLUMNS).freeze
  # List-only cells the columns editor offers (never the report builder)
  GRID_COLUMNS = LIST_COLUMNS.except(*STANDARD_COLUMNS.keys).freeze

  scope :verified, -> { where(verified: true) }
  scope :unverified, -> { where(verified: false) }

  counter_culture :offer, column_name: proc { |r| r.verified ? 'allocation_quantity' : nil },
                          delta_column: 'quantity',
                          column_names: {
                            ["allocations.verified = ?", true] => 'allocation_quantity'
                          },
                          execute_after_commit: true

  counter_culture :offer, column_name: proc { |r| r.verified ? 'allocation_amount_cents' : nil },
                          delta_column: 'amount_cents',
                          column_names: {
                            ["allocations.verified = ?", true] => 'allocation_amount_cents'
                          },
                          execute_after_commit: true

  counter_culture :interest, column_name: proc { |r| r.verified ? 'allocation_quantity' : nil },
                             delta_column: 'quantity',
                             column_names: {
                               ["allocations.verified = ?", true] => 'allocation_quantity'
                             },
                             execute_after_commit: true

  counter_culture :interest, column_name: proc { |r| r.verified ? 'allocation_amount_cents' : nil },
                             delta_column: 'amount_cents',
                             column_names: {
                               ["allocations.verified = ?", true] => 'allocation_amount_cents'
                             },
                             execute_after_commit: true

  counter_culture :secondary_sale, column_name: proc { |r| r.verified ? 'allocation_amount_cents' : nil },
                                   delta_column: 'amount_cents',
                                   column_names: {
                                     ["allocations.verified = ?", true] => 'allocation_amount_cents'
                                   },
                                   execute_after_commit: true

  counter_culture :secondary_sale, column_name: proc { |r| r.verified ? 'allocation_quantity' : nil },
                                   delta_column: 'quantity',
                                   column_names: {
                                     ["allocations.verified = ?", true] => 'allocation_quantity'
                                   },
                                   execute_after_commit: true

  def self.ransackable_attributes(_auth_object = nil)
    %w[amount notes quantity created_at updated_at verified offer_id interest_id].sort.freeze
  end

  def self.ransackable_associations(_auth_object = nil)
    %w[interest offer secondary_sale]
  end

  def folder_path
    "#{secondary_sale.folder_path}/Allocations/#{id_or_random_int}"
  end

  def to_s
    if offer && interest
      "#{offer.full_name} : #{interest.buyer_entity_name}"
    else
      ""
    end
  end

  def valid_match?
    errors.add(:offer, "sell price #{offer.price} must be less than or equal to the interest buy price #{interest.price}") if offer.price > interest.price
  end

  # offer: The offer to allocate to
  # interest: The interest to allocate to
  # allocated_quantity: The quantity to allocate
  # price: The price to allocate at
  # An import can name an interest that was never short-listed. Where the sale asks for a KYC, that needs a verified one
  def buyer_kyc_verified
    errors.add(:interest, interest.kyc_wait_message) if interest && !interest.short_listed && interest.waiting_for_kyc?
  end

  def self.build_from(offer, interest, allocated_quantity, price)
    Rails.logger.debug { "Creating allocation between Offer ##{offer.id} and Interest ##{interest.id}" }
    allocation = Allocation.build(
      entity: offer.entity,
      secondary_sale: offer.secondary_sale,
      offer:,
      avail_offer_quantity: offer.quantity - offer.allocation_quantity,
      interest:,
      avail_interest_quantity: interest.quantity - interest.allocation_quantity,
      quantity: allocated_quantity,
      price:,
      amount_cents: allocated_quantity * price * 100
    )
    Rails.logger.debug { "Allocated #{allocated_quantity}  between Offer ##{offer.id} and Interest ##{interest.id}" }
    allocation
  end

  after_save :update_verified
  def update_verified
    Allocation.transaction do
      interest.update_column(:verified, verified)
      offer.update_column(:verified, verified)
    end
  end
  # rubocop:enable Rails/SkipsModelValidations
end
