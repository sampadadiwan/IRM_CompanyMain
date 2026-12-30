# ③ What one US state asks for after a sale there. entity_id blank = the CapHive default; a firm's own row beats it.
# Rows are added, not edited: the newest one in force is used for every filing not yet filed.
# Worked examples H5, E13–E16, E28, E29, X3 — openspec/changes/us-spv-filings/business-rules.md
class UsStateFilingRule < ApplicationRecord
  STATES = {
    "AL" => "Alabama", "AK" => "Alaska", "AZ" => "Arizona", "AR" => "Arkansas", "CA" => "California", "CO" => "Colorado",
    "CT" => "Connecticut", "DE" => "Delaware", "DC" => "District of Columbia", "FL" => "Florida", "GA" => "Georgia",
    "GU" => "Guam", "HI" => "Hawaii", "ID" => "Idaho", "IL" => "Illinois", "IN" => "Indiana", "IA" => "Iowa", "KS" => "Kansas",
    "KY" => "Kentucky", "LA" => "Louisiana", "ME" => "Maine", "MD" => "Maryland", "MA" => "Massachusetts", "MI" => "Michigan",
    "MN" => "Minnesota", "MS" => "Mississippi", "MO" => "Missouri", "MT" => "Montana", "NE" => "Nebraska", "NV" => "Nevada",
    "NH" => "New Hampshire", "NJ" => "New Jersey", "NM" => "New Mexico", "NY" => "New York", "NC" => "North Carolina",
    "ND" => "North Dakota", "OH" => "Ohio", "OK" => "Oklahoma", "OR" => "Oregon", "PA" => "Pennsylvania", "PR" => "Puerto Rico",
    "RI" => "Rhode Island", "SC" => "South Carolina", "SD" => "South Dakota", "TN" => "Tennessee", "TX" => "Texas",
    "UT" => "Utah", "VT" => "Vermont", "VI" => "U.S. Virgin Islands", "VA" => "Virginia", "WA" => "Washington",
    "WV" => "West Virginia", "WI" => "Wisconsin", "WY" => "Wyoming"
  }.freeze
  # E15 — used, and labelled as assumed, when no rule is held
  DEFAULT_DAYS = 15

  audited

  belongs_to :entity, optional: true
  belongs_to :created_by, class_name: "User", optional: true
  attr_readonly :entity_id, :state, :effective_from

  monetize :fee_cents, allow_nil: true, with_currency: ->(_) { "USD" }

  validates :state, inclusion: { in: STATES.keys }
  validates :days_after_sale, numericality: { only_integer: true, greater_than_or_equal_to: 0, less_than_or_equal_to: 365 }
  validates :renewal_months, numericality: { only_integer: true, greater_than: 0, less_than_or_equal_to: 120 }, allow_nil: true
  validates :fee_cents, numericality: { greater_than_or_equal_to: 0 }, allow_nil: true
  validates :fee_note, :late_fee_note, :renewal_fee_note, :filing_method, length: { maximum: 255 }
  validates :note, :source_url, length: { maximum: 500 }
  # Security item 15: shown as a link, so https only
  validates :source_url, format: { with: %r{\Ahttps://\S+\z}, message: "must start with https://" }, allow_blank: true
  # X3 — in the model, because MySQL ignores a blank entity_id in a unique index
  validates :effective_from, presence: true,
                             uniqueness: { scope: %i[entity_id state], message: "already has a rule for this state. Choose another date" }

  scope :usable_by, ->(entity_id) { where(entity_id: [nil, entity_id]) }

  def self.state_name(code)
    STATES.fetch(code, code)
  end

  # The rule in force on a day: the firm's own newest, else the newest default. rules are already loaded
  def self.pick(rules, entity_id, state, on)
    in_force = rules.select { |r| r.state == state && r.effective_from <= on && (r.entity_id.nil? || r.entity_id == entity_id) }
    # false sorts before true, so a firm row wins whatever its date
    in_force.max_by { |r| [r.entity_id ? 1 : 0, r.effective_from, r.id] }
  end

  # The rules in force for a firm, one per state, by state name
  def self.in_force_for(entity_id, on = Time.zone.today)
    rules = usable_by(entity_id).to_a
    rules.map(&:state).uniq.sort_by { |state| state_name(state) }.filter_map { |state| pick(rules, entity_id, state, on) }
  end

  def default?
    entity_id.nil?
  end

  def pending_legal_review?
    legal_reviewed_on.nil?
  end

  def required_label
    { true => "Required", false => "Not required", nil => "Not known" }[required]
  end

  # A renewal fee was seen but not how often it falls due, so no renewal row can be made
  def renewal_unclear?
    renewal_fee_note.present? && renewal_months.nil?
  end
end
