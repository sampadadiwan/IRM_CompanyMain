# One assumption in a FundScenario. `kind` picks the lever class (FundScenarioLevers.for) and
# `params` holds that lever's inputs, always in MAJOR currency units (e.g. price per share 412.5).
class FundScenarioAssumption < ApplicationRecord
  belongs_to :entity
  belongs_to :fund
  attr_readonly :fund_id
  belongs_to :fund_scenario, inverse_of: :assumptions
  belongs_to :portfolio_company, class_name: "Investor", optional: true
  belongs_to :investment_instrument, optional: true

  KINDS = {
    "revalue" => "Revalue",
    "exit" => "Exit",
    "follow_on" => "Follow-on",
    "write_off" => "Write-off",
    "distribute" => "Distribute"
  }.freeze
  COMPANY_KINDS = %w[revalue exit follow_on write_off].freeze

  # Allowed params per kind, with the type each is coerced to
  PARAM_SPECS = {
    "revalue" => { "mode" => :string, "percent" => :decimal, "price_per_share" => :decimal },
    "exit" => { "portion_pct" => :decimal, "price_basis" => :string, "price_value" => :decimal },
    "follow_on" => { "amount" => :decimal, "price_per_share" => :decimal, "funding" => :string, "markup_pct" => :decimal },
    "write_off" => {},
    "distribute" => { "pct_of_proceeds" => :decimal, "lag_days" => :integer }
  }.freeze

  PARAM_KEYS = PARAM_SPECS.values.flat_map(&:keys).uniq.freeze
  # Form object for f.fields_for :params
  ParamsView = Struct.new(*PARAM_KEYS.map(&:to_sym), keyword_init: true)

  validates :kind, inclusion: { in: KINDS.keys }
  validates :effective_date, presence: true
  validates :notes, length: { maximum: 1000 }
  validates :portfolio_company_id, presence: true, if: -> { COMPANY_KINDS.include?(kind) }
  validate :date_not_before_as_of
  validate :company_held_by_fund
  validate :instrument_held_by_fund
  validate :params_valid

  before_validation :normalize_params
  before_validation :inherit_scenario_scope, on: :create
  before_create :set_position

  scope :enabled, -> { where(enabled: true) }

  def kind_label
    KINDS[kind] || kind.to_s.humanize
  end

  def param(key)
    (params || {})[key.to_s]
  end

  def decimal_param(key)
    v = param(key)
    v.nil? || v.to_s.strip.empty? ? nil : BigDecimal(v.to_s)
  end

  def params_view
    ParamsView.new(**(params || {}).slice(*PARAM_KEYS).transform_keys(&:to_sym))
  end

  def target_label
    portfolio_company&.investor_name || "Fund"
  end

  # Plain-language summary for lists and the bridge, e.g. "Sell 100% at 3.2× cost"
  def summary
    FundScenarioLevers.for(self).summary
  rescue StandardError
    kind_label
  end

  def digest_payload
    { id:, kind:, position:, enabled:, portfolio_company_id:, investment_instrument_id:, effective_date: effective_date.to_s, params: params || {} }
  end

  private

  def normalize_params
    spec = PARAM_SPECS[kind] || {}
    raw = (params || {}).to_h.stringify_keys.slice(*spec.keys)
    self.params = raw.each_with_object({}) do |(k, v), h|
      next if v.nil? || v.to_s.strip.empty?

      h[k] = case spec[k]
             when :decimal then v.to_s.strip.delete(",")
             when :integer then v.to_s.strip.to_i
             else v.to_s.strip
             end
    end
  end

  def inherit_scenario_scope
    return unless fund_scenario

    self.entity_id ||= fund_scenario.entity_id
    self.fund_id ||= fund_scenario.fund_id
  end

  def set_position
    self.position = (fund_scenario.assumptions.maximum(:position) || 0) + 1 if position.to_i.zero?
  end

  def date_not_before_as_of
    return unless effective_date && fund_scenario&.as_of_date
    return if effective_date >= fund_scenario.as_of_date

    errors.add(:effective_date, "must be on or after the scenario's as-of date (#{I18n.l(fund_scenario.as_of_date)})")
  end

  def company_held_by_fund
    return unless portfolio_company_id && fund_id
    return if PortfolioInvestment.exists?(fund_id:, portfolio_company_id:)

    errors.add(:portfolio_company_id, "is not in this fund's portfolio")
  end

  # The instrument must be one this fund holds in this company - an id from another fund or firm
  # would otherwise show that instrument's name on the assumption list
  def instrument_held_by_fund
    return if investment_instrument_id.blank?
    return if AggregatePortfolioInvestment.exists?(fund_id:, portfolio_company_id:, investment_instrument_id:)

    errors.add(:investment_instrument_id, "isn't held by this fund in this company")
  end

  def params_valid
    PARAM_SPECS.fetch(kind, {}).each do |key, type|
      next unless %i[decimal integer].include?(type) && param(key).present?

      BigDecimal(param(key).to_s)
    rescue ArgumentError
      errors.add(:base, "#{key.humanize} must be a number")
    end
    FundScenarioLevers.validate(self) if errors.empty? && KINDS.key?(kind)
  end
end
