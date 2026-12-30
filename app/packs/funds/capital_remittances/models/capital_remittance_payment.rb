class CapitalRemittancePayment < ApplicationRecord
  include WithCustomField
  include WithExchangeRate
  include ForInvestor
  include Trackable.new
  include CapitalRemittancePaymentShared
  include RansackerAmounts.new(fields: %w[amount folio_amount tracking_amount])

  belongs_to :fund
  attr_readonly :fund_id # never moves to another fund (funds_api_security_policy_plan.md, B)
  belongs_to :capital_remittance
  # H10 — a payment stays on the remittance it was made against, and that remittance is in the payment's
  # fund. Tests H10-1, H10-2, H10-X1, H10-H — features/security/fund_parent_ids_same_firm.feature
  attr_readonly :capital_remittance_id
  validate { validate_parent_in_own_fund(:capital_remittance) }
  has_one :capital_call, through: :capital_remittance
  has_one :investor, through: :capital_remittance
  has_one :capital_commitment, through: :capital_remittance
  has_one :investor_kyc, through: :capital_commitment
  belongs_to :entity
  has_many :noticed_events, as: :record, dependent: :destroy, class_name: "Noticed::Event"

  include FileUploader::Attachment(:payment_proof)

  monetize :amount_cents, with_currency: ->(i) { i.fund.currency }
  monetize :folio_amount_cents, with_currency: ->(i) { i.capital_remittance.capital_commitment.folio_currency }
  monetize :tracking_amount_cents, with_currency: ->(i) { i.fund.tracking_currency.presence || i.fund.currency }

  counter_culture :capital_remittance,
                  column_name: 'tracking_collected_amount_cents',
                  delta_column: 'tracking_amount_cents',
                  execute_after_commit: true

  counter_culture :capital_remittance,
                  column_name: 'collected_amount_cents',
                  delta_column: 'amount_cents',
                  execute_after_commit: true

  counter_culture :capital_remittance,
                  column_name: 'folio_collected_amount_cents',
                  delta_column: 'folio_amount_cents',
                  execute_after_commit: true

  # This must come after the counter_cultures above
  after_commit :unverify_remittance # , unless: ->(crp) { crp.deleted? || crp.destroyed? }

  validates_uniqueness_of :reference_no, scope: :fund_id, if: -> { reference_no.present? }
  validates :reference_no, length: { maximum: 40 }

  # X9 — on: :create only, so payments made before a member was Blocked can still be corrected
  validate :refuse_blocked_spv_member, on: :create
  # Set for a payment row that only offsets an adjustment: no money came in
  attr_accessor :offsets_adjustment

  # Every way of recording a payment (form, API, import, bank feed, a call created as paid) passes here. Refunds and
  # corrections (zero or less) are allowed
  def refuse_blocked_spv_member
    return if offsets_adjustment || capital_remittance.nil? || !amount_cents.to_d.positive?

    refusal = SpvEligibility.call_refusal(capital_remittance.capital_commitment)
    errors.add(:base, "Payment not recorded: #{refusal}") if refusal
  end

  def set_amount
    # Since the remittance amount is always in the folio currency, we compute the converted amount based on exchange rates. In imports we have the amount_cents also already setup, so no conversion is needed
    self.investor_id = capital_remittance.investor_id
    self.amount_cents = convert_currency(capital_remittance.capital_commitment.folio_currency, fund.currency, folio_amount_cents, payment_date)
  end

  # Called after create, and also after remittance is verified (CapitalRemittanceVerify)
  def notify_capital_remittance_payment
    # Check before sending notification
    # 1. if the capital call has the send_payment_notification_flag set to true and
    # 2. if the capital remittance is verified
    # 3. if the payment notification has not been sent
    if  capital_call.approved && capital_call.send_payment_notification_flag &&
        capital_remittance.verified && amount_cents.positive? &&
        !payment_notification_sent
      # Send email notification to all approved users of the investor
      investor.notification_users(fund, with_tag: 'CapitalCall').each do |user|
        email_method = :notify_capital_remittance_payment
        CapitalRemittancePaymentNotifier.with(record: self, entity_id:, email_method:).deliver_later(user)
      end

      # Mark this as sent, so we dont resend duplicate notifications
      update_column(:payment_notification_sent, true)
      # rubocop:enable Rails/SkipsModelValidations
    end
  end

  def unverify_remittance
    # When the payment is deleted, we need to unverify the remittance, but sometimes the call itself is deleted, which delete the remittance, so we need to check for whether the remittance is deleted or not
    unless capital_remittance.deleted? || capital_remittance.destroyed?
      capital_remittance.reload
      # H2/X1: reload drops every loaded association; load what the update reads (incl. each document's
      # folder, form type and signatures for validates_associated :documents) in one pass, not one by one.
      # The same documents are still validated, so an invalid one still blocks the save.
      ActiveRecord::Associations::Preloader.new(records: [capital_remittance], associations: CapitalRemittance::RESAVE_PRELOADS).call
      capital_remittance.verified = false
      CapitalRemittanceUpdate.call(capital_remittance:)
    end
  end

  def to_s
    "#{capital_remittance.investor_name} - #{amount}"
  end

  # This is the date used to find the exchange rate for the tracking currency
  def tracking_exchange_rate_date
    payment_date
  end

  def self.ransackable_attributes(_auth_object = nil)
    %w[created_at updated_at payment_date capital_remittance_id payment_notification_sent reference_no amount folio_amount tracking_amount fund_id].sort
  end

  def self.ransackable_associations(_auth_object = nil)
    %w[fund capital_remittance investor capital_call capital_commitment]
  end

  before_destroy :check_units_before_deletion
  # This method is called before the payment is deleted, to check if we can delete the payment
  def check_units_before_deletion
    # Skip when a parent (remittance, call, commitment, stakeholder, fund, entity) is being destroyed: the
    # remittance's fund_units go in the same cascade, but payments are destroyed first
    # (declaration order), so the check would always see the units still allocated and abort.
    return if destroyed_by_association

    # if units are already allocated then we cannot delete this payment
    if units_already_allocated?
      errors.add(:base, "Units have already been allocated for this payment. Please adjust the units before deleting the payment.")
      throw(:abort) # THIS is what prevents the destroy
    end
  end

  def units_already_allocated?
    # Add up the amount_cents of all fund units allocated for this remittance, note this is not a DB field, but a computed one
    fund_units_amount_cents = capital_remittance.fund_units.for_remittances.sum(&:amount_cents)
    collected_amount_cents_ex_this = capital_remittance.collected_amount_cents - amount_cents
    Rails.logger.debug { "Fund Units Amount Cents: #{fund_units_amount_cents}, Collected Amount Cents Excluding This Payment: #{collected_amount_cents_ex_this}" }

    # If the fund units amount is greater than or equal to the collected amount minus this payment it means that units have already been allocated
    fund_units_amount_cents.positive? && fund_units_amount_cents > collected_amount_cents_ex_this
  end
end
