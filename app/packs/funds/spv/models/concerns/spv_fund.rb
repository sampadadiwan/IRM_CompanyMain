# What makes a fund an SPV (openspec/changes/us-spv-vehicle-and-conversion, D1). A fund with no vehicle_type -
# every fund before this change - validates and behaves exactly as before.
module SpvFund
  extend ActiveSupport::Concern

  VEHICLE_TYPES = %w[spv].freeze
  MARKETS = %w[us].freeze

  included do
    validates :vehicle_type, inclusion: { in: VEHICLE_TYPES }, allow_nil: true
    validates :market, inclusion: { in: MARKETS }, allow_nil: true
    has_one :spv_setting, dependent: :destroy
  end

  def spv?
    vehicle_type == "spv"
  end
end
