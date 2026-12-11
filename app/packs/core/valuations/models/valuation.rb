class Valuation < ApplicationRecord
  include WithValidationRules
  include Trackable.new
  include WithCustomField
  include WithExchangeRate

  include RansackerAmounts.new(fields: %w[per_share_value])

  STANDARD_COLUMNS = {
    "Name; text-col" => "name; text-col",
    "Valuation Date; date-col" => "valuation_date; date-col",
    "Per Share Value; num-col" => "per_share_value; num-col",
    "Currency; text-col" => "currency; text-col",
    # Where the price came from — fund-market-data, card ④
    "Source; text-col" => "source; text-col",
    "Price Type; text-col" => "price_type; text-col"
  }.freeze

  # Filterable fields offered as optional grid columns (not shown by default)
  ADDITIONAL_COLUMNS = {
    "Provider; text-col" => "provider; text-col",
    "Synthetic; text-col" => "synthetic; text-col"
  }.freeze

  ADDITIONAL_COLUMNS_FROM = ["investment_instrument"].freeze

  validates :category, length: { maximum: 10 }, allow_blank: true
  validates :sub_category, length: { maximum: 100 }, allow_blank: true

  COMPUTE_VAL_BRIDGE_CF = "compute_value_bridge".freeze

  belongs_to :entity
  belongs_to :owner, polymorphic: true, optional: true, touch: true
  attr_readonly :owner_id, :owner_type # never moves to another owner (funds_api_security_policy_plan.md, B)

  # A *typed* association for when the owner is specifically an Investor
  belongs_to :portfolio_company,
             class_name: "Investor",
             foreign_key: :owner_id,
             optional: true

  # Now you can safely go through a non-polymorphic association
  has_many :portfolio_kpis, through: :portfolio_company

  belongs_to :investment_instrument # , optional: true
  attr_readonly :investment_instrument_id # never moves to another instrument (funds_api_security_policy_plan.md, B)
  include FileUploader::Attachment(:report)

  monetize :valuation_cents, :per_share_value_cents,
           with_currency: ->(s) { s.currency }

  scope :by_instrument, lambda { |instrument_name|
    joins(:investment_instrument).where(investment_instrument: { name: instrument_name })
  }

  scope :for_portfolio_companies, lambda {
    joins("INNER JOIN investors ON valuations.owner_id = investors.id AND valuations.owner_type = 'Investor'")
  }

  # Ransacker to search by investor name
  ransacker :portfolio_company_name do |_parent|
    # Only works when owner_type is 'Investor'
    Arel.sql <<~SQL.squish
      (
        CASE
          WHEN valuations.owner_type = 'Investor'
          THEN (
            SELECT investors.investor_name
            FROM investors
            WHERE investors.id = valuations.owner_id
            LIMIT 1
          )
        END
      )
    SQL
  end

  default_scope { where(synthetic: false) }

  # return all, but keep other default conditions (e.g., deleted_at: nil)
  scope :with_synthetic, -> { unscope(where: :synthetic) }

  # Validations
  validates :per_share_value, numericality: { greater_than_or_equal_to: 0 }
  validates :valuation_date, presence: true
  # One valuation per instrument, owner, date and source (X14). Sources: manual (typed/uploaded),
  # market (price feed), cost (recorded by a purchase). openspec fund-market-data — card ④.
  SOURCES = %w[manual market cost].freeze
  PRICE_TYPES = %w[close bid mid].freeze
  validates :valuation_date, uniqueness: { scope: %i[investment_instrument_id entity_id owner_id owner_type source] }
  validates :source, inclusion: { in: SOURCES }
  validates :price_type, inclusion: { in: PRICE_TYPES }

  # The price feed saves many valuations, then recomputes each holding once (E43)
  attr_accessor :skip_owner_update

  validates :name, length: { maximum: 255 }, allow_blank: true

  # Ensure callback to the owner
  after_save :update_owner
  # A price written or removed during a PriceResolver.with_cache run (fund ratios, tracking rebuild) must be seen
  after_save { PriceResolver.clear_cache }
  after_destroy { PriceResolver.clear_cache }
  after_rollback { PriceResolver.clear_cache }

  def update_owner
    return if skip_owner_update

    if ((!synthetic && saved_change_to_valuation_cents?) ||
       saved_change_to_per_share_value_cents? ||
       saved_change_to_valuation_date?) && owner.respond_to?(:valuation_updated) && latest?
      owner.valuation_updated(self)
    end
  end

  before_save :set_name
  def set_name
    if investment_instrument.present?
      self.name = "#{investment_instrument.to_s.truncate(242)} - #{valuation_date}" if name.blank?
    elsif name.blank?
      self.name = "#{entity.to_s.truncate(242)} - #{valuation_date}"
    end
  end

  # Check if this is the latest valuation
  # TODO - move to an attribute
  # Latest for its own source: a new Market price recomputes holdings even when a newer Manual or
  # Cost row exists, because funds choose which sources they use (PriceResolver).
  def latest?
    if synthetic
      false
    elsif owner.present?
      investment_instrument.valuations.where(owner: owner, source:).exists?(["valuation_date > ?", valuation_date]) == false
    else
      investment_instrument.valuations.where(source:).exists?(["valuation_date > ?", valuation_date]) == false
    end
  end

  # "Manual · User", "Market · NSE", "Cost · Purchase"
  def source_label
    [source&.capitalize, provider].compact_blank.join(" · ")
  end

  def to_s
    name
  end

  def to_extended_s
    if synthetic
      "#{owner} - #{investment_instrument} - #{valuation_date} (Synthetic)"
    else
      "#{owner} - #{investment_instrument} - #{valuation_date}"
    end
  end

  def currency
    if investment_instrument
      investment_instrument.currency
    elsif owner.respond_to?(:currency) && owner.currency.present?
      owner.currency
    else
      entity.currency
    end
  end

  # Converted with the rate the given fund accepts (a valuation has no fund of its own).
  # Without a fund, the entity's default sources apply. H5 — openspec fund-market-data.
  def per_share_value_in(to_currency, as_of, fund: nil)
    convert_currency(currency, to_currency, per_share_value_cents, as_of, policy: fund && SourcePolicy.for(fund))
  end

  # This method is used to add custom fields to the Valuation form, to enable value bridge
  def self.add_value_bridge_custom_fields(entity)
    fields = [
      ["net_debt", "", "NumberField"],
      ["revenue", "", "NumberField"],
      ["ebitda_margin", "", "NumberField"],
      ["ebitda", "json_fields[\"revenue\"].to_f *  json_fields[\"ebitda_margin\"].to_f / 100", "Calculation"],
      ["valuation_multiple", "", "NumberField"],
      ["enterprise_value", "json_fields[\"ebitda\"].to_f * json_fields[\"valuation_multiple\"].to_f", "Calculation"],
      ["equity_value", "json_fields[\"enterprise_value\"].to_f  - json_fields[\"net_debt\"].to_f", "Calculation"],
      ["debt_ratio", "(json_fields[\"net_debt\"].to_f  / json_fields[\"enterprise_value\"].to_f).round(2)", "Calculation"],
      ["equity_ratio", "( json_fields[\"equity_value\"].to_f  / json_fields[\"enterprise_value\"].to_f).round(2)", "Calculation"]
    ]

    ft = entity.form_types.where(name: "Valuation").first
    ft ||= entity.form_types.create(name: "Valuation", entity: entity)

    fields.each do |field|
      ft.form_custom_fields.create(name: field[0], meta_data: field[1], field_type: field[2])
    end
  end

  def self.ransackable_attributes(_auth_object = nil)
    %w[portfolio_company_name per_share_value owner_id owner_type price_type provider source synthetic valuation_date].sort
  end

  def self.ransackable_associations(_auth_object = nil)
    %w[investment_instrument]
  end
end
