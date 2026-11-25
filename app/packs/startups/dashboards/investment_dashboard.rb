require "administrate/base_dashboard"

class InvestmentDashboard < Administrate::BaseDashboard
  # ATTRIBUTE_TYPES
  # a hash that describes the type of each of the model's fields.
  #
  # Each different type represents an Administrate::Field object,
  # which determines how the attribute is displayed
  # on pages throughout the dashboard.
  # Investment is now a cap-table entry: the investor is a name (investor_name) on a portfolio
  # company, and status/investor_type/investment_instrument and auditing are gone.
  ATTRIBUTE_TYPES = {
    portfolio_company: Field::BelongsTo,
    entity: Field::BelongsTo,
    id: Field::Number,
    category: Field::String,
    investor_name: Field::String,
    investment_type: Field::String,
    funding_round: Field::String,
    instrument_name: Field::String,
    investment_date: Field::Date,
    currency: Field::String,
    quantity: ObfuscatedField,
    price_cents: ObfuscatedField,
    amount_cents: ObfuscatedField,
    notes: Field::Text,
    created_at: Field::DateTime,
    updated_at: Field::DateTime
  }.freeze

  # COLLECTION_ATTRIBUTES
  # an array of attributes that will be displayed on the model's index page.
  COLLECTION_ATTRIBUTES = %i[
    id
    portfolio_company
    investor_name
    investment_type
    instrument_name
    quantity
  ].freeze

  # SHOW_PAGE_ATTRIBUTES
  # an array of attributes that will be displayed on the model's show page.
  SHOW_PAGE_ATTRIBUTES = %i[
    id
    entity
    portfolio_company
    category
    investor_name
    investment_type
    funding_round
    instrument_name
    investment_date
    currency
    quantity
    price_cents
    amount_cents
    notes
    created_at
    updated_at
  ].freeze

  # FORM_ATTRIBUTES
  # an array of attributes that will be displayed
  # on the model's form (`new` and `edit`) pages.
  # Descriptive fields only (the old form edited `status`, which no longer exists); amounts and
  # the portfolio company stay with the app's own screens.
  FORM_ATTRIBUTES = %i[
    category
    investment_type
    notes
  ].freeze

  # COLLECTION_FILTERS
  # a hash that defines filters that can be used while searching via the search
  # field of the dashboard.
  #
  # For example to add an options to search for open resources by typing "open:"
  # in the search field:
  #
  #   COLLECTION_FILTERS = {
  #     open: ->(resources) { resources.where(open: true) }
  #   }.freeze
  COLLECTION_FILTERS = {}.freeze

  # Overwrite this method to customize how investments are displayed
  # across all pages of the admin dashboard.
  #
  # def display_resource(investment)
  #   "Investment ##{investment.id}"
  # end
end
