# One submission of an investing entity's US eligibility answers, and the fund's decision on it
# (us-spv-investor-onboarding, design card ②). Append-only: new answers are a new row, so what was accepted, when and
# by whom is never overwritten. Which row counts, and what it means, is SpvEligibility's to say.
#
#   pending_review ──(a KYC approver accepts)──▶ accepted, valid for 12 months
#   pending_review ──(a KYC approver rejects)──▶ rejected
#
# The evidence is a document of the declaration, not of the KYC, so the KYC's document reader never opens it.
class InvestorEligibilityDeclaration < ApplicationRecord
  audited
  include WithFolder

  VALID_FOR = 12.months
  NONE = "none".freeze
  # How a person, and a company, qualifies as an accredited investor / qualified purchaser. The wording shown is in
  # config/locales/investor_eligibility.en.yml (counsel must confirm it)
  ACCREDITED_BASES = {
    "individual" => %w[income joint_income net_worth professional_licence none],
    "non_individual" => %w[entity_assets all_owners_accredited regulated_institution none]
  }.freeze
  QP_BASES = %w[individual_investments family_company entity_investments none].freeze
  STATUSES = %w[pending_review accepted rejected].freeze

  belongs_to :entity
  belongs_to :investor
  belongs_to :investor_kyc
  belongs_to :declared_by, class_name: "User"
  belongs_to :reviewed_by, class_name: "User", optional: true
  # Security items 2: taken from the KYC when made, and never moved
  attr_readonly :entity_id, :investor_id, :investor_kyc_id

  # The form's residence fields, saved on the KYC when it has none (EligibilityDeclarationsController)
  attr_accessor :country_code, :us_state_code

  before_validation :copy_from_kyc, on: :create

  validates :accredited_basis, inclusion: { in: ACCREDITED_BASES.values.flatten.uniq, message: "must be chosen" }
  validate :basis_fits_the_kyc, on: :create
  validates :qp_basis, inclusion: { in: QP_BASES }, allow_blank: true
  validates :look_through_count, numericality: { only_integer: true, greater_than: 0, less_than: 10_000 }
  validates :status, inclusion: { in: STATUSES }
  validates :review_note, length: { maximum: 500 }
  validates :review_note, presence: true, if: :rejected?

  scope :pending, -> { where(status: "pending_review") }
  scope :accepted, -> { where(status: "accepted") }

  STATUSES.each { |name| define_method(:"#{name}?") { status == name } }

  # E3, E4 — valid through its last day
  def expired?
    valid_until.present? && valid_until < Date.current
  end

  # H3, E6 — the fund's one decision. The row lock makes a second approver's click see the first one's result.
  # @param decision [String] "accepted" or "rejected"
  def review!(decision:, user:, note: nil, excluded: false, affiliate: false, look_through: nil)
    with_lock do
      unless pending_review?
        errors.add(:base, "Already reviewed")
        raise ActiveRecord::RecordInvalid, self
      end

      assign_attributes(status: decision, review_note: note.presence, reviewed_by: user, reviewed_at: Time.current,
                        excluded_from_headcount: excluded, gp_affiliate: affiliate)
      self.look_through_count = look_through if look_through.present?
      self.valid_until = Date.current + VALID_FOR if decision == "accepted"
      save!
    end
    # Security item 20
    SecurityEvents.record("eligibility.#{status}", user:, entity_id:, details: { kyc_id: investor_kyc_id, declaration_id: id })
    self
  end

  # The file field (form_custom_fields/_file) asks every model for its form; this one has none
  def form_type = nil

  def folder_path
    "#{investor_kyc.folder_path}/Eligibility"
  end

  def to_s
    "Eligibility declaration of #{investor_kyc}"
  end

  private

  def copy_from_kyc
    return if investor_kyc.nil?

    self.entity_id = investor_kyc.entity_id
    self.investor_id = investor_kyc.investor_id
    self.declared_at ||= Time.current
  end

  # A person cannot claim a company's basis, nor the reverse
  def basis_fits_the_kyc
    return if investor_kyc.nil? || accredited_basis.blank? || errors.include?(:accredited_basis)

    errors.add(:accredited_basis, "does not fit this KYC type") unless self.class.bases_for(investor_kyc).include?(accredited_basis)
  end

  class << self
    def bases_for(investor_kyc)
      ACCREDITED_BASES[investor_kyc.individual? ? "individual" : "non_individual"]
    end
  end
end
