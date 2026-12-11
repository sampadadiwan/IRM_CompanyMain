class CommitmentAdjustment < ApplicationRecord
  include WithExchangeRate
  include ForInvestor
  include Trackable.new(associated_with: :owner)
  include RansackerAmounts.new(fields: %w[amount])
  include CommitmentAdjustmentShared

  STANDARD_COLUMNS = {
    "Adjustment Type" => "adjustment_type",
    "Pre Adjustment" => "pre_adjustment",
    "Amount" => "amount",
    "Post Adjustment" => "post_adjustment",
    "Reason" => "reason",
    "As Of" => "as_of"
  }.freeze

  # Filterable fields offered as optional grid columns (not shown by default)
  ADDITIONAL_COLUMNS = { "Transfer Date" => "transfer_date" }.freeze

  # Grid-only: tracking_amount is the money reader of the filterable tracking_amount_cents, so it stays out of
  # the report builder (which reads STANDARD/ADDITIONAL as queryable columns)
  GRID_COLUMNS = { "Tracking Amount" => "tracking_amount" }.freeze

  belongs_to :entity
  belongs_to :fund
  attr_readonly :fund_id # never moves to another fund (funds_api_security_policy_plan.md, B)
  belongs_to :capital_commitment
  belongs_to :owner, polymorphic: true, optional: true
  # Exposes investor for policy entity-scoping (permissioned_investor? checks record.investor)
  delegate :investor, to: :capital_commitment

  # Dedicated association for counting
  belongs_to :capital_remittance,
             class_name: "CapitalRemittance",
             foreign_key: :owner_id,
             optional: true

  validates :reason, :as_of, :folio_amount_cents, :adjustment_type, presence: true
  validate :validate_as_of
  validates :adjustment_type, length: { maximum: 20 }
  validates :adjustment_type, inclusion: { in: ADJUSTMENT_TYPES }

  # Roll up tracking adjustment amount to capital commitment for "Top Up" and "Exchange Rate" types
  counter_culture :capital_commitment, column_name: proc { |r| r.update_committed_amounts? ? 'tracking_adjustment_amount_cents' : nil },
                                       delta_column: 'tracking_amount_cents',
                                       column_names: {
                                         ["commitment_adjustments.adjustment_type in (?)", ADJUST_COMMITMENT_TYPES] => 'tracking_adjustment_amount_cents'
                                       }

  # Roll up adjustment amount to capital commitment for "Top Up" and "Exchange Rate" types
  counter_culture :capital_commitment, column_name: proc { |r| r.update_committed_amounts? ? 'adjustment_amount_cents' : nil },
                                       delta_column: 'amount_cents',
                                       column_names: {
                                         ["commitment_adjustments.adjustment_type in (?)", ADJUST_COMMITMENT_TYPES] => 'adjustment_amount_cents'
                                       }

  # Roll up adjustment folio amount to capital commitment for "Top Up" and "Exchange Rate" types
  counter_culture :capital_commitment, column_name: proc { |r| r.update_committed_amounts? ? 'adjustment_folio_amount_cents' : nil },
                                       delta_column: 'folio_amount_cents',
                                       column_names: {
                                         ["commitment_adjustments.adjustment_type in (?)", ADJUST_COMMITMENT_TYPES] => 'adjustment_folio_amount_cents'
                                       }

  # Roll up arrear amount to capital commitment for "Arrear" type
  counter_culture :capital_commitment, column_name: proc { |r| r.update_arrear_amounts? ? 'arrear_amount_cents' : nil },
                                       delta_column: 'amount_cents',
                                       column_names: {
                                         ["commitment_adjustments.adjustment_type in (?)", ADJUST_ARREAR_TYPES] => 'arrear_amount_cents'
                                       }

  # Roll up arrear folio amount to capital commitment for "Arrear" type
  counter_culture :capital_commitment, column_name: proc { |r| r.update_arrear_amounts? ? 'arrear_folio_amount_cents' : nil },
                                       delta_column: 'folio_amount_cents',
                                       column_names: {
                                         ["commitment_adjustments.adjustment_type in (?)", ADJUST_ARREAR_TYPES] => 'arrear_folio_amount_cents'
                                       }

  # Roll up arrear amount to owner for "Arrear" type
  counter_culture :capital_remittance, column_name: proc { |r| r.update_arrear_amounts? && r.owner_type == "CapitalRemittance" ? 'arrear_amount_cents' : nil },
                                       delta_column: 'amount_cents',
                                       column_names: {
                                         ["commitment_adjustments.owner_type=? and commitment_adjustments.adjustment_type in (?)", "CapitalRemittance", ADJUST_ARREAR_TYPES] => 'arrear_amount_cents'
                                       }

  # Roll up arrear folio amount to owner for "Arrear" type
  counter_culture :capital_remittance, column_name: proc { |r| r.update_arrear_amounts? && r.owner_type == "CapitalRemittance" ? 'arrear_folio_amount_cents' : nil },
                                       delta_column: 'folio_amount_cents',
                                       column_names: {
                                         ["commitment_adjustments.owner_type=? and commitment_adjustments.adjustment_type in (?)", "CapitalRemittance", ADJUST_ARREAR_TYPES] => 'arrear_folio_amount_cents'
                                       }

  def update_committed_amounts
    logger.debug "Updating committed amounts for #{capital_commitment.folio_id}"
    # Convert
    if folio_amount_cents != 0
      self.amount_cents = convert_currency(capital_commitment.folio_currency, fund.currency,
                                           folio_amount_cents, as_of)
    end
    # Update Pre/Post
    self.pre_adjustment_cents = capital_commitment.committed_amount_cents
    self.post_adjustment_cents = amount_cents + pre_adjustment_cents
  end

  def update_arrear_amounts
    logger.debug "Updating arrear amounts for #{capital_commitment.folio_id}"
    # Convert
    if folio_amount_cents != 0
      self.amount_cents = convert_currency(capital_commitment.folio_currency, fund.currency,
                                           folio_amount_cents, as_of)
    end
    # Update Pre/Post
    self.pre_adjustment_cents = capital_commitment.arrear_amount_cents
    self.post_adjustment_cents = amount_cents + pre_adjustment_cents
  end

  after_destroy -> { CapitalCommitmentUpdate.call(capital_commitment: capital_commitment.reload) }

  def validate_as_of
    errors.add(:as_of, "must be on or after the commitment date") if as_of < capital_commitment.commitment_date
  end

  def tracking_exchange_rate_date
    as_of
  end

  def self.ransackable_attributes(_auth_object = nil)
    %w[amount as_of adjustment_type created_at updated_at tracking_amount_cents transfer_date reason]
  end

  def self.ransackable_associations(_auth_object = nil)
    %w[capital_commitment fund]
  end
end
