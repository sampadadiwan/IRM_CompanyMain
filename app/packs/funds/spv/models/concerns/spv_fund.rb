# What makes a fund an SPV (openspec/changes/us-spv-vehicle-and-conversion, D1). A fund with no vehicle_type -
# every fund before this change - validates and behaves exactly as before.
module SpvFund
  extend ActiveSupport::Concern

  VEHICLE_TYPES = %w[spv].freeze
  MARKETS = %w[us].freeze

  # What a new SPV template starts with: the site's own market where there is one, else none (user, 30 Dec 2026)
  def self.default_market
    site = ENV.fetch("CURRENT_SITE", "").strip.downcase
    site if MARKETS.include?(site)
  end

  included do
    validates :vehicle_type, inclusion: { in: VEHICLE_TYPES }, allow_nil: true
    validates :market, inclusion: { in: MARKETS }, allow_nil: true
    has_one :spv_setting, dependent: :destroy
    # openspec/changes/us-spv-filings: what a US SPV owes the SEC and the states
    has_one :spv_offering
    has_many :spv_sales
    has_many :spv_filings
  end

  def spv?
    vehicle_type == "spv"
  end

  # Files a Form D and state notices. A snapshot is a copy of a fund and owes nothing
  def us_spv?
    spv? && market == "us" && !snapshot
  end
end
