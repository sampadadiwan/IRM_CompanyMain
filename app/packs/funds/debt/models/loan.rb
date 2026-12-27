# ② A loan a closed-ended fund has made: the side record of one holding (AggregatePortfolioInvestment), with its
# status and stored position. Lending and repaying still go through the holding, so returns and fund value keep working.
# The position columns have one writer, LoanPositionRefresher. Every amount is in the loan's own currency; convert with
# LoanFundCurrency before adding loans together (H17).
# Worked examples H1–H17, E1–E14, X1–X17 — openspec/changes/debt-fund-management/business-rules.md#1-terms-schedule-and-draws--phase-1
# H54–H57, E48, E49 — business-rules.md#5-credit-covenants-and-ratios--phase-4
class Loan < ApplicationRecord
  include Trackable.new(audit_except: %i[position_at], associated_with: :fund)
  include WithFolder

  STATUSES = { "draft" => "Draft", "submitted" => "Waiting for approval", "approved" => "Ready to lend",
               "active" => "Active", "closed" => "Closed" }.freeze
  # A loan the list hides unless asked for
  CLOSED_STATUSES = %w[closed].freeze
  # How the loan is doing, apart from where it is in its life. Only an approved decision (LoanCreditDecider) changes it
  CREDIT_STATUSES = { "performing" => "Performing", "watch" => "Watch", "default" => "In default", "restructured" => "Restructured" }.freeze

  belongs_to :entity
  belongs_to :fund
  belongs_to :investment_instrument
  belongs_to :portfolio_company, class_name: "Investor"
  belongs_to :aggregate_portfolio_investment, optional: true
  has_many :loan_draws, -> { order(:drawn_on, :id) }, dependent: :restrict_with_error, inverse_of: :loan
  has_many :loan_dues, -> { order(:due_on, :id) }, dependent: :destroy, inverse_of: :loan
  has_many :loan_receipts, -> { order(:received_on, :id) }, dependent: :restrict_with_error, inverse_of: :loan
  has_many :loan_covenants, -> { order(:id) }, dependent: :restrict_with_error, inverse_of: :loan
  has_many :loan_credit_decisions, -> { order(:id) }, dependent: :restrict_with_error, inverse_of: :loan
  # Terms belong to the instrument, so two funds in one loan share them
  has_many :loan_terms_versions, primary_key: :investment_instrument_id, foreign_key: :investment_instrument_id, inverse_of: false
  has_many :loan_terms_drafts, -> { order(:id) }, dependent: :destroy, inverse_of: :loan
  has_many :notes, as: :owner, dependent: :destroy
  has_many :tasks, as: :owner, dependent: :destroy

  attr_readonly :entity_id, :fund_id, :investment_instrument_id, :portfolio_company_id

  monetize :commitment_cents, :outstanding_cents, :overdue_cents, :next_due_cents, :accrued_interest_cents, :on_account_cents,
           with_model_currency: :currency

  before_validation :set_names, on: :create
  before_destroy(prepend: true) { throw(:abort) if loan_draws.exists? }
  # The key is free again once the loan is deleted (soft delete keeps the row)
  after_destroy { update_column(:live_key, nil) unless destroyed_by_association }

  validates :name, :borrower_name, presence: true, length: { maximum: 100 }
  validates :status, inclusion: { in: STATUSES.keys }
  validates :credit_status, inclusion: { in: CREDIT_STATUSES.keys }
  validates :commitment_cents, numericality: { greater_than_or_equal_to: 0 }
  validate :same_firm
  validate :currency_with_cents, on: :create
  validate :closed_ended_fund, on: :create
  validate :holding_free, on: :create

  scope :current, -> { where.not(status: CLOSED_STATUSES) }

  # Amounts are kept in hundredths, as the rest of the fund screens do; yen (none) and dinar (1,000) don't fit
  def self.currency_supported?(code) = Money::Currency.find(code)&.subunit_to_unit == 100

  def status_label = STATUSES[status]

  def credit_label = CREDIT_STATUSES[credit_status]

  def in_default? = credit_status == "default"

  # In default, or restructured since and not yet back to performing (E-G, E-H)
  def interest_stopped? = non_accrual_from.present?

  def drawn_cents = loan_draws.sum(&:amount_cents)

  def undrawn_cents = commitment_cents - drawn_cents

  # Principal no longer owed ahead of the schedule, as [date, cents], for the schedule builder: repaid early (E26), written
  # off (H57), forgiven or swapped (H-C, H-E). Interest added to the loan is a minus: more is owed from that day (H-D)
  def early_repayments
    loan_receipts.live.where("early_principal_cents > 0 OR added_principal_cents > 0").reload.map { |r| [r.received_on, r.early_principal_cents - r.added_principal_cents] } + write_offs.map { |d| [d.effective_on, d.amount_cents] }
  end

  # Principal given up by approved write-offs, up to a date or in all
  def written_off_cents(on: nil) = write_offs.select { |d| on.nil? || d.effective_on <= on }.sum(0.to_d, &:amount_cents)

  # Its payments were given up, so they are never worked out again (H57). No query while the loan is open
  def closed_by_write_off? = status == "closed" && write_offs.any?

  # What ended a loan nothing is owed on: "forgiven" or "swapped", or nil when it was repaid (E-I)
  def ended_by_restructure
    last = loan_receipts.live.reorder(id: :desc).first
    last.kind if last&.non_cash?
  end

  # When interest doesn't count: [[from, to], …], to is the day it counts again, or nil while it still doesn't (H55, E49)
  def non_accrual_periods
    @non_accrual_periods ||= credit_history.each_with_object([]) do |decision, periods|
      running = periods.any? && periods.last.last.nil?
      case decision.kind
      # A second default changes nothing, and Watch → Performing ends nothing
      when "default" then periods << [decision.effective_on, nil] unless running
      when "performing" then periods.last[1] = [decision.effective_on, periods.last.first].max if running
      end
    end
  end

  def non_accrual_on?(date) = non_accrual_periods.any? { |from, to| date >= from && (to.nil? || date < to) }

  # After a decision is approved or undone on this same object: what is remembered about it is read again
  def forget_credit_history
    @credit_history = @non_accrual_periods = nil
    loan_credit_decisions.reset
  end

  # The terms in force, and the latest version whatever its status (one query, reused)
  def active_version = versions.find { |v| v.status == "active" }

  def latest_version = versions.last

  def versions = @versions ||= loan_terms_versions.order(:version_no).to_a

  # Read for many loans at once (LoanRecords)
  attr_writer :versions

  def reload(*)
    @versions = nil
    @credit_history = @non_accrual_periods = nil
    super
  end

  def to_s = name

  def folder_path = "#{fund.folder_path}/Loans/#{name.delete('/')}-#{id_or_random_int}"

  def self.ransackable_attributes(_auth = nil)
    %w[borrower_name name status next_due_on oldest_unpaid_on created_at]
  end

  def self.ransackable_associations(_auth = nil) = []

  private

  # Approved decisions that change what is owed or earned, oldest first: one query, reused, and none when preloaded
  def credit_history
    @credit_history ||= begin
      decisions = loan_credit_decisions.loaded? ? loan_credit_decisions.to_a : loan_credit_decisions.where(status: "approved", kind: %w[default performing write_off]).to_a
      decisions.select(&:approved?).sort_by { |d| [d.effective_on, d.id] }
    end
  end

  def write_offs = credit_history.select { |d| d.kind == "write_off" }

  def set_names
    self.borrower_name = portfolio_company&.investor_name.to_s.truncate(100) if borrower_name.blank?
    # The instrument's currency is the loan's, as for any holding (H17)
    self.currency = investment_instrument.currency if investment_instrument
    self.live_key = "#{fund_id}-#{investment_instrument_id}"
  end

  # Borrower, instrument and fund ids come from the form, so each must be the loan's own firm
  def same_firm
    errors.add(:base, "The fund belongs to another firm") if fund && fund.entity_id != entity_id
    errors.add(:base, "The borrower belongs to another firm") if portfolio_company && portfolio_company.entity_id != entity_id
    return unless investment_instrument
    return if investment_instrument.entity_id == entity_id && investment_instrument.portfolio_company_id == portfolio_company_id

    errors.add(:base, "The instrument belongs to another borrower")
  end

  def currency_with_cents
    errors.add(:base, "Loans in #{currency} aren't supported yet") unless Loan.currency_supported?(currency)
  end

  # X7: the setting itself, not fund.evergreen?, which also needs the firm's switch
  def closed_ended_fund
    errors.add(:base, "Loans are for closed-ended funds") if fund&.evergreen_fund_setting.present?
  end

  # X12: one loan per holding, and never on top of an investment the fund already holds
  def holding_free
    return if fund_id.nil? || investment_instrument_id.nil?

    if Loan.exists?(live_key: "#{fund_id}-#{investment_instrument_id}")
      errors.add(:base, "This borrower already has a loan with this name in the fund")
      return
    end
    held = AggregatePortfolioInvestment.exists?(fund_id:, investment_instrument_id:)
    errors.add(:base, "The fund already holds #{investment_instrument&.name} as an investment") if held
  end
end
