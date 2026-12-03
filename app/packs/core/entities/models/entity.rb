class Entity < ApplicationRecord
  include Trackable.new
  include EntityMerge
  include EntityEnabled
  include WithCustomNotifications
  include EntityScopes

  # Make all models searchable
  update_index('entity') { self if index_record? }

  validates :name, :entity_type, presence: true
  validates_uniqueness_of :sub_domain, scope: :parent_entity_id, allow_blank: true, allow_nil: true

  # H3 (OWASP 2026-11): one DNS label. sub_domain is put in front of our domain in sign-in links, so a company
  # admin who typed "evil.example?" sent the magic-link token to evil.example
  # ("https://evil.example?.caphive.com/users/no_password_login?signed_id=…").
  # Underscore kept: two production sub_domains use one and browsers accept it; it cannot change the host
  SAFE_SUB_DOMAIN = /\A[a-z0-9_-]{1,63}\z/i
  # Only when a person changes it: thousands of stored values (generated from names before this rule, e.g.
  # "a.a.films-pvt-ltd466") don't match, and those entities must keep saving. Generated values are set in
  # before_save (scrub_defaults), after validation, so they never meet this rule.
  validate :sub_domain_is_hostname_label, if: -> { sub_domain.present? && will_save_change_to_sub_domain? }
  def sub_domain_is_hostname_label
    errors.add(:sub_domain, "may only contain letters, digits, hyphens and underscores (up to 63)") unless sub_domain.match?(SAFE_SUB_DOMAIN)
  end

  # H3 — the sub_domain only when it is a single DNS label, else nil (callers then use the main site). Every
  # link built from a sub_domain in a sign-in flow goes through this. A stored value that is not one label
  # already made a link to a host our certificate does not cover, so the main site is no worse for it.
  # @return [String, nil]
  def safe_sub_domain
    sub_domain if sub_domain.to_s.match?(SAFE_SUB_DOMAIN)
  end
  validates_uniqueness_of :pan, allow_blank: true, allow_nil: true

  validates :primary_email, presence: true, if: proc { |e| e.new_record? }

  validates_uniqueness_of :name, scope: :primary_email

  validates :name, length: { maximum: 255 }
  normalizes :name, with: ->(name) { name.strip.squeeze(" ") }

  validates :entity_type, length: { maximum: 25 }
  validates :currency, length: { maximum: 10 }
  validates :pan, length: { maximum: 40 }
  validates :custom_css, length: { maximum: 20 }
  normalizes :pan, with: ->(pan) { pan.strip.squeeze(" ") }

  has_rich_text :details
  belongs_to :root_folder, class_name: "Folder", optional: true
  belongs_to :parent_entity, class_name: "Entity", optional: true
  has_many :children, class_name: "Entity", foreign_key: "parent_entity_id", dependent: :destroy

  has_many :dashboard_widgets, dependent: :destroy
  # entity-level-favorites: favorites made in this firm, mine and pinned for everyone
  has_many :favorites, dependent: :destroy
  has_many :support_client_mappings, dependent: :destroy
  has_one :entity_setting, dependent: :destroy
  # CKYC 2.0: the fund's CapHive-hosted Digio CKYC service (openspec/changes/ckyc-2-0-digio, ①)
  has_one :ckyc_connection, dependent: :destroy
  # update_only (funds-json-api-hardening P5 — H24): a PATCH of entity_setting_attributes without an id
  # updates the entity's settings row; it used to build a second row beside it, and has_one then read
  # either one (sandbox on or off) at random
  accepts_nested_attributes_for :entity_setting, allow_destroy: true, update_only: true

  has_many :agents, class_name: "SupportAgent", dependent: :destroy
  has_many :kpi_reports, dependent: :destroy
  has_many :kpis, dependent: :destroy
  has_many :investor_kpi_mappings, dependent: :destroy

  has_many :deals, dependent: :destroy
  has_many :ratio_formulas, dependent: :destroy
  has_many :deal_investors, dependent: :destroy
  has_many :deal_activities, dependent: :destroy

  has_many :secondary_sales, dependent: :destroy
  has_many :interests_shown, class_name: "Interest", foreign_key: "interest_entity_id", dependent: :destroy
  has_many :offers, dependent: :destroy

  has_many :valuations, dependent: :destroy
  has_many :investor_notices, dependent: :destroy

  has_many :documents, dependent: :destroy
  has_many :doc_checks, dependent: :destroy
  has_many :tasks, dependent: :destroy
  has_many :form_types, dependent: :destroy
  has_many :approvals, dependent: :destroy
  has_many :approval_responses, dependent: :destroy

  # List of investors who are invested in this entity
  has_many :investors, dependent: :destroy
  has_many :rm_mappings, dependent: :destroy
  has_many :investor_advisors, dependent: :destroy
  has_many :investor_entities, through: :investors

  # List of investors where this entity is an investor
  has_many :investees, foreign_key: "investor_entity_id", class_name: "Investor", dependent: :destroy
  has_many :investee_entities, through: :investees, source: :entity

  has_many :notes, dependent: :destroy
  has_many :folders, dependent: :destroy
  has_many :exchange_rates, dependent: :destroy
  has_many :fees, dependent: :destroy
  has_many :import_uploads, dependent: :destroy

  has_many :access_rights, dependent: :destroy
  has_many :investments, dependent: :destroy

  # Declared before :funds on purpose: templates restrict fund deletion, so groups (which
  # restrict template deletion), run history and templates must go before the funds do.
  has_many :allocation_run_template_groups, dependent: :destroy
  has_many :allocation_group_runs, dependent: :destroy
  has_many :allocation_run_templates, dependent: :destroy
  has_many :funds, dependent: :destroy, inverse_of: :entity
  has_many :account_entries, dependent: :destroy
  has_many :capital_calls, dependent: :destroy
  has_many :call_fees, dependent: :destroy
  has_many :capital_commitments, dependent: :destroy
  has_many :capital_remittances, dependent: :destroy
  has_many :capital_remittance_payments, dependent: :destroy
  has_many :capital_distributions, dependent: :destroy
  has_many :capital_distribution_payments, dependent: :destroy
  has_many :commitment_adjustments, dependent: :destroy
  has_many :fund_ratios, dependent: :destroy
  has_many :fund_units, dependent: :destroy
  has_many :fund_reports, dependent: :destroy
  has_many :fund_formulas, dependent: :destroy
  has_many :shareholder_positions, dependent: :destroy

  has_many :investor_accesses, dependent: :destroy
  has_many :investor_kycs, dependent: :destroy

  has_many :investment_opportunities, dependent: :destroy
  has_many :expression_of_interests, dependent: :destroy
  has_many :portfolio_investments
  has_many :stock_conversions
  has_many :portfolio_reports, dependent: :destroy
  has_many :investment_instruments
  has_many :portfolio_cashflows
  has_many :aggregate_portfolio_investments

  has_many :ai_rules, dependent: :destroy
  has_many :ai_checks, dependent: :destroy
  has_many :investment_criteria_templates, dependent: :destroy

  # Noticed gem
  has_many :noticed_events, class_name: "Noticed::Event", dependent: :destroy
  has_many :notifications, class_name: "Noticed::Notification", through: :noticed_events
  has_many :employees, class_name: "User", dependent: :destroy

  include FileUploader::Attachment(:logo)

  monetize :total_investments, as: "total", with_model_currency: :currency

  # The headline share price comes from the entity's own valuations. It used to be read from
  # `entities.per_share_value_cents`, a denormalised copy written by a Valuation after_save --
  # but that hook only fired for valuations with a blank `owner_type` (15 of 3,793 rows) and
  # used a silent `save`, so the column is 0.0 for every entity in production. The column is
  # now unread; dropping it is a separate migration.
  # Valuation's `default_scope` already excludes synthetic rows, and paranoia excludes deleted ones.
  def latest_valuation
    valuations.order(valuation_date: :desc).first
  end

  TYPES = ["Investor", "Investor Advisor", "Company", "Holding", "Investment Advisor", "Family Office", "Investment Fund", "Angel Fund", "Group Company"].freeze
  SECONDARY_BUYERS = ["Investor", "Investment Advisor", "Family Office"].freeze

  FUNDING_UNITS = %w[Lakhs Crores].freeze

  before_save :check_url, :scrub_defaults, :update_kanban_permissions
  def check_url
    self.url = "http://#{url}" if url.present? &&
                                  !(url.starts_with?("http") || url.starts_with?("https"))
    self.logo_url = "http://#{logo_url}" if logo_url.present? &&
                                            !(logo_url.starts_with?("http") || logo_url.starts_with?("https"))
  end

  after_save :run_post_process, if: :saved_change_to_entity_type?

  # Off-boarding cascade. Fires wherever `active` flips (support UI, /admin, console) so the
  # cascade can never be bypassed by editing the entity from another screen.
  # NOTE: this replaces an older hook on `saved_change_to_enabled?` which never ran — entities
  # have no `enabled` attribute and EntityEnabled#method_missing swallows unknown predicates,
  # so the condition silently evaluated to nil on every commit.
  # `on: :update` plus the !active? guard keeps this to the one transition that matters: an
  # existing entity being switched off. Creating a row with active: false, or re-activating one,
  # must not enqueue a cascade.
  after_commit :cascade_deactivation, on: :update, if: -> { saved_change_to_active? && !active? }

  # Set by EntitiesController#deactivate so the cascade job can alert the support user who
  # triggered it once the (backgrounded) revocation finishes.
  attr_accessor :deactivated_by_id

  def run_post_process
    result = SetupCompany.call(entity: self)
    if result.success?
      # Ensure users entity_type is saved
      employees.each do |user|
        user.entity_type = entity_type
        user.save
      end
    else
      Rails.logger.error "Error in SetupStartup for #{name}"
      raise result[:errors]
    end
  end

  # Deactivating an entity switches off its staff logins and un-approves every investor access
  # it granted. Both can span thousands of rows for a large client, so the work is backgrounded.
  # Re-activating the entity deliberately does NOT restore anything — access has to be re-granted.
  def cascade_deactivation
    Rails.logger.info "Entity #{id} - #{name} deactivated; cascading to employees and investor accesses"
    EntityDeactivationJob.perform_later(entity_id: id, user_id: deactivated_by_id)
  end

  def update_kanban_permissions
    permissions.set(:enable_kanban) if permissions.enable_deals?
  end

  def to_s
    name
  end

  def ckyc_or_kra_enabled?
    permissions.enable_ckyc? || permissions.enable_kra?
  end

  def scrub_defaults
    self.investor_categories = investor_categories.split(",").map(&:strip).join(",") if investor_categories
    self.instrument_types = instrument_types.split(",").map(&:strip).join(",") if instrument_types
    self.currency ||= "INR"
    self.entity_setting ||= EntitySetting.new
    self.sub_domain ||= generate_unique_sub_domain
  end

  # rand(1000) gave only 1000 possible suffixes per name, which collides too
  # often against the global unique index on sub_domain once entities sharing
  # a name (e.g. repeated "Investor Entity" fixtures) are created repeatedly.
  def generate_unique_sub_domain
    base = name.gsub(/[[:space:]]/, '').underscore.dasherize
    candidate = nil
    loop do
      candidate = "#{base}#{SecureRandom.hex(4)}"
      break unless Entity.exists?(sub_domain: candidate)
    end
    candidate
  end

  scope :for_investor, lambda { |user|
    joins(:investor_accesses).where("investor_accesses.user_id=?", user.id).distinct
  }

  def trust_investor
    investors.is_trust.first
  end

  # The data room folder is a child of the root folder, with name "Data Room" and level 1
  # There is only one Data Room folder per entity, and can have sub folders inside it
  # Different LPs can have access to different sub folders within the data room, and these are shown to the LP when he clicks the dataroom link on the LP dashboard
  def data_room_folder
    root_folder.children.where(name: "Data Room", level: 1).first
  end

  def advisor?(user)
    investors.where("investors.category=? and investors.investor_entity_id=?", 'Advisor', user.entity_id).first.present?
  end

  scope :advisor_for, lambda { |user|
    joins(:investors).where("investors.investor_entity_id=? and investors.category=?", user.entity_id, "Advisor")
  }

  def active_secondary_sale
    secondary_sales.where("secondary_sales.start_date <= ? and secondary_sales.end_date >= ?",
                          Time.zone.today, Time.zone.today).last
  end

  def is_fund?
    ["Investment Fund", "Angel Fund"].include?(entity_type)
  end

  def is_group_company?
    ["Group Company"].include?(entity_type)
  end

  def is_investor?
    ["Investor"].include?(entity_type)
  end

  def is_investment_advisor?
    ["Investment Advisor"].include?(entity_type)
  end

  def is_company?
    ["Company"].include?(entity_type)
  end

  def self.ransackable_attributes(_auth_object = nil)
    %w[category name]
  end

  # No association is searchable; Ransack 6 asks for this list on any non-column condition and raises without it
  def self.ransackable_associations(_auth_object = nil)
    []
  end

  def currency_list
    list = exchange_rates.pluck(:from) << currency
    list.uniq
  end

  def folder_path
    root_folder.full_path.to_s
  end

  def default_currency_units
    currency == "INR" ? "Crores" : "Million"
  end

  def nuclear_destroy
    # has_many associations
    children.each(&:really_destroy!)
    dashboard_widgets.each(&:really_destroy!)
    support_client_mappings.each(&:really_destroy!)
    kpi_reports.each(&:destroy)
    kpis.each(&:destroy)
    investor_kpi_mappings.each(&:really_destroy!)
    deals.each(&:really_destroy!)
    deal_investors.each(&:really_destroy!)
    deal_activities.each(&:really_destroy!)
    secondary_sales.each(&:really_destroy!)
    interests_shown.each(&:really_destroy!)
    interests.each(&:really_destroy!)
    offers.each(&:really_destroy!)
    valuations.each(&:really_destroy!)
    investor_notices.each(&:really_destroy!)
    documents.find_each(&:really_destroy!)
    # messages.each(&:really_destroy!)
    tasks.each(&:really_destroy!)
    form_types.each(&:really_destroy!)
    approvals.each(&:really_destroy!)
    approval_responses.each(&:really_destroy!)
    rm_mappings.each(&:really_destroy!)
    investor_advisors.each(&:really_destroy!)

    reload

    notes.each(&:really_destroy!)
    exchange_rates.each(&:really_destroy!)
    fees.each(&:really_destroy!)
    import_uploads.each(&:destroy!)
    investor_accesses.each(&:really_destroy!)
    access_rights.each(&:really_destroy!)
    investments.find_each(&:really_destroy!)
    # Large per-entity tables are batched with find_each (~1000 rows in memory at a
    # time) instead of loading the whole association; keyset pagination stays valid
    # while rows are hard-deleted behind the cursor. account_entries is the largest.
    account_entries.find_each(&:really_destroy!)
    capital_calls.find_each(&:really_destroy!)
    call_fees.find_each(&:really_destroy!)
    capital_commitments.find_each(&:really_destroy!)
    capital_remittances.find_each(&:really_destroy!)
    capital_remittance_payments.find_each(&:really_destroy!)
    capital_distributions.find_each(&:really_destroy!)
    capital_distribution_payments.find_each(&:really_destroy!)
    commitment_adjustments.find_each(&:really_destroy!)
    fund_ratios.find_each(&:really_destroy!)
    fund_units.find_each(&:really_destroy!)
    fund_reports.each(&:really_destroy!)
    fund_formulas.each(&:really_destroy!)
    funds.each(&:really_destroy!)
    investment_opportunities.each(&:really_destroy!)
    expression_of_interests.each(&:really_destroy!)
    portfolio_investments.each(&:really_destroy!)
    stock_conversions.each(&:really_destroy!)
    portfolio_reports.each(&:really_destroy!)
    investment_instruments.each(&:really_destroy!)
    portfolio_cashflows.each(&:really_destroy!)
    aggregate_portfolio_investments.each(&:really_destroy!)
    ai_rules.each(&:really_destroy!)
    ai_checks.each(&:really_destroy!)
    noticed_events.each(&:really_destroy!)
    # employees.reload.each(&:really_destroy!)

    investor_kycs.each(&:really_destroy!)
    investors.each(&:really_destroy!)
    folders.where.not(id: root_folder_id).find_each(&:really_destroy!)

    # belongs_to associations
    # root_folder&.really_destroy!
    # parent_entity&.really_destroy!

    # has_one associations
    entity_setting&.really_destroy!

    destroy!
  end
end
