# ⑤ One filing a US SPV owes: Form D, its yearly amendment, a state notice or its renewal. Created and dated only by
# SpvFilingSync; status is stored, while Scheduled / Due / Overdue are worked out from the due date.
# Worked examples H3, H6–H8, E9, E26 — openspec/changes/us-spv-filings/business-rules.md
class SpvFiling < ApplicationRecord
  include WithFolder

  KINDS = %w[form_d form_d_amendment state_notice state_renewal].freeze
  SEC_KINDS = %w[form_d form_d_amendment].freeze
  STATUSES = %w[open evidenced verified differs not_required].freeze
  # A row with proof is never re-dated or retired by the sync
  PROVEN = %w[evidenced verified differs].freeze
  FILED_BY = { "gp" => "GP", "counsel" => "Counsel", "partner" => "Partner" }.freeze
  ACCESSION = /\A\d{10}-\d{2}-\d{6}\z/
  DUE_DAYS = 30
  REMINDER_DAYS = 7

  belongs_to :entity
  belongs_to :fund
  belongs_to :rule, class_name: "UsStateFilingRule", optional: true
  belongs_to :evidenced_by, class_name: "User", optional: true
  has_many :spv_filing_checks, dependent: :destroy

  include Trackable.new(on: %i[update destroy])

  attr_readonly :entity_id, :fund_id, :kind, :state, :sequence

  validates :kind, inclusion: { in: KINDS }
  validates :status, inclusion: { in: STATUSES }
  validates :filed_by, inclusion: { in: FILED_BY.keys }, allow_nil: true
  validates :accession_number, format: { with: ACCESSION }, allow_nil: true
  validate { validate_parent_in_own_firm(:fund) }

  # Soonest first; on one day the Form D, then the states
  scope :in_order, -> { order(:due_on, :kind, :state, :sequence, :id) }
  scope :open_rows, -> { where(status: "open") }
  scope :sec, -> { where(kind: SEC_KINDS) }
  scope :overdue_on, ->(date) { open_rows.where(due_on: ...date) }
  scope :due_within, ->(date, days) { open_rows.where(due_on: date..(date + days)) }

  # Filings grid (RansackTable); display values come from SpvFilingDecorator
  STANDARD_COLUMNS = {
    "SPV; text-col" => "fund_name; text-col",
    "Filing; text-col" => "kind; text-col",
    "Triggered by; text-col" => "triggered_on; text-col",
    "Due; date-col" => "due_on; date-col",
    "Filed by; text-col" => "filed_by; text-col",
    "Status; text-col" => "status; text-col"
  }.freeze

  COLUMN_HELP = {
    "kind" => "Form D goes to the SEC. A notice goes to each US state with an investor",
    "triggered_on" => "What started the clock: the first sale, the investors in that state, or the filing before it",
    "due_on" => "Worked out from the first sale date and the state's rule. A weekend or US federal holiday moves it to the next business day",
    "filed_by" => "Who filed it, as entered with the proof",
    "status" => "Evidenced: proof was uploaded. Verified: CapHive found the Form D on the SEC's public record and it matches"
  }.freeze

  # Overdue = open and past the due date (same rule as #display_state)
  ransacker :overdue, type: :boolean do
    Arel.sql("(CASE WHEN spv_filings.status = 'open' AND spv_filings.due_on < CURRENT_DATE THEN 1 ELSE 0 END)")
  end

  def self.ransackable_attributes(_auth_object = nil)
    %w[due_on filed_by filed_on kind overdue state status triggered_on].sort
  end

  def self.ransackable_associations(_auth_object = nil)
    %w[fund]
  end

  # Filed: a person uploaded proof, or it was found on the SEC record
  def proven?
    status.in?(PROVEN)
  end

  def open?
    status == "open"
  end

  def sec?
    kind.in?(SEC_KINDS)
  end

  # E23 — only Form D and its amendments are on a public record
  def verifiable?
    sec?
  end

  def display_state(on = Time.zone.today)
    return status unless open?
    return "scheduled" if due_on.nil? || due_on > on + DUE_DAYS

    due_on < on ? "overdue" : "due"
  end

  def name
    case kind
    when "form_d" then "Form D"
    when "form_d_amendment" then "Form D amendment #{sequence}"
    when "state_renewal" then "#{UsStateFilingRule.state_name(state)} renewal #{sequence}"
    else "#{UsStateFilingRule.state_name(state)} notice"
    end
  end

  # E14, E28 — the rule that dates this filing has not been checked by a lawyer
  def pending_legal_review?
    rule.present? && rule.legal_reviewed_on.nil?
  end

  # E21 — days after the due date, 0 when on time
  def late_days(filed = filed_on)
    filed && due_on ? [(filed - due_on).to_i, 0].max : 0
  end

  # Not under the fund's own folder: sharing that folder with an investor copies the grant onto everything below it,
  # and investors never see filings (X7)
  def folder_path
    "/SPV Filings/#{fund.name.delete('/')}-#{fund_id}/#{name}"
  end

  def document_list
    ["Proof of filing"]
  end

  def to_s
    "#{name}: #{fund.name}"
  end
end
