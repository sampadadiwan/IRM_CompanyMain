# ⑤ Something suggested, asked for or decided about a loan: watch, default, a new value, a write-off, a waiver.
# LoanCreditDecider is the only writer of its status; the loan's History says what happened in words.
# open_key allows one open row per loan and kind (per result for a waiver) and is emptied once it is decided.
# Worked examples H48, H49, H54–H57, E48, E49, X35, X36 — openspec/changes/debt-fund-management/business-rules.md#5-credit-covenants-and-ratios--phase-4
class LoanCreditDecision < ApplicationRecord
  KINDS = %w[watch default performing restructure value write_off waiver].freeze
  STATUSES = %w[suggested requested approved rejected dismissed withdrawn undone].freeze
  OPEN = %w[suggested requested].freeze
  # What people read, on screens, in History and in emails
  LABELS = { "watch" => "Watch", "default" => "Default", "performing" => "Return to performing", "restructure" => "Restructure", "value" => "Change value",
             "write_off" => "Write-off", "waiver" => "Covenant waiver" }.freeze
  STATUS_LABELS = { "suggested" => "Suggested", "requested" => "Waiting for approval", "approved" => "Approved", "rejected" => "Rejected",
                    "dismissed" => "Dismissed", "withdrawn" => "Withdrawn", "undone" => "Undone" }.freeze

  # What was agreed in a restructure, as the popup calls it. New terms are the fourth, and need no decision of their own
  CHOICES = { "forgive" => "Forgive part of the loan", "add" => "Add unpaid interest to the loan", "swap" => "Swap for shares" }.freeze

  belongs_to :entity
  belongs_to :loan
  belongs_to :loan_covenant_test, optional: true
  belongs_to :valuation, optional: true
  belongs_to :portfolio_investment, optional: true
  belongs_to :share_instrument, class_name: "InvestmentInstrument", optional: true
  belongs_to :requested_by, class_name: "User", optional: true
  belongs_to :decided_by, class_name: "User", optional: true
  attr_readonly :entity_id, :loan_id, :kind

  validates :kind, inclusion: { in: KINDS }
  validates :status, inclusion: { in: STATUSES }
  validates :choice, inclusion: { in: CHOICES.keys }, if: :restructure?
  validates :effective_on, presence: { message: "is missing" }
  validates :reason, length: { maximum: 1000 }
  validates :cause, length: { maximum: 60 }
  validates :decision_note, length: { maximum: 500 }
  validates :amount_cents, :before_cents, :principal_cents, numericality: { greater_than_or_equal_to: 0 }, allow_nil: true
  validates :recovery_pct, numericality: { in: 0..100 }, allow_nil: true
  validate :same_firm

  scope :open, -> { where(status: OPEN) }

  # What makes a second open one of the same kind impossible, in the database
  def self.key_for(loan_id, kind, test_id = nil) = [loan_id, kind, (test_id if kind == "waiver")].compact.join("-")

  STATUSES.each { |name| define_method(:"#{name}?") { status == name } }

  def open? = status.in?(OPEN)
  def restructure? = kind == "restructure"
  def label = LABELS.fetch(kind)

  # "forgive ₹1,24,00,000.00": what a restructure does, on screens, in History and in messages
  def restructure_words
    figure = ->(key) { FundLedgerFormat.money(details.to_h.dig("figures", key).to_d, loan.currency) }
    case choice
    when "forgive" then "forgive #{FundLedgerFormat.money(%w[principal income].sum { |key| details.to_h.dig('figures', key).to_d }, loan.currency)}"
    when "add" then "add #{figure.call('added')} of unpaid interest to the loan"
    when "swap" then "swap #{figure.call('principal')} for #{ActiveSupport::NumberHelper.number_to_delimited(details['share_count'].to_d.to_s('F').delete_suffix('.0'))} shares"
    end
  end

  def status_label = STATUS_LABELS.fetch(status)

  # amount_cents in whole currency, for the popup's field
  def amount = amount_cents && (amount_cents / 100).to_s("F").delete_suffix(".0")

  def to_s = label

  private

  # The covenant result's id comes from the popup: it must be this loan's own
  def same_firm
    errors.add(:base, "The loan belongs to another firm") if loan && loan.entity_id != entity_id
    return if loan_covenant_test_id.nil?

    errors.add(:base, "Choose a covenant result of this loan") unless LoanCovenant.exists?(id: LoanCovenantTest.where(id: loan_covenant_test_id).select(:loan_covenant_id), loan_id:)
  end
end
