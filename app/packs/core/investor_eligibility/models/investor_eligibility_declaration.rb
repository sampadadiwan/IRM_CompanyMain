# One submission of an investing entity's US eligibility answers, and the fund's decision on it
# (us-spv-investor-onboarding, design card ②). Append-only: new answers are a new row, so what was accepted, when and
# by whom is never overwritten. Which row counts, and what it means, is SpvEligibility's to say.
#
#   pending_review ──(a KYC approver accepts)──▶ accepted, valid for the months its SPV says (usually 12)
#   pending_review ──(a KYC approver rejects)──▶ rejected
#
# It keeps the exact words the investor read (wording) and their fingerprint: SpvDeclarationRule compares it with an SPV's
# own words to say whether the declaration counts there (design card ⑧).
#
# The evidence is a document of the declaration, not of the KYC, so the KYC's document reader never opens it.
class InvestorEligibilityDeclaration < ApplicationRecord
  audited
  include WithFolder

  NONE = DeclarationWording::NONE
  # How a person, and a company, qualifies as an accredited investor / qualified purchaser: the fixed meanings behind
  # whatever words the investor read
  ACCREDITED_BASES = DeclarationWording::LISTS.slice(*DeclarationWording::AUDIENCES).freeze
  QP_BASES = DeclarationWording::LISTS["qp"]
  STATUSES = %w[pending_review accepted rejected].freeze

  belongs_to :entity
  belongs_to :investor
  belongs_to :investor_kyc
  # The SPV it was given for; nil when given before any commitment. An undone SPV still says which it was
  belongs_to :fund, -> { with_deleted }, optional: true, inverse_of: false
  belongs_to :declared_by, class_name: "User"
  belongs_to :reviewed_by, class_name: "User", optional: true
  # Security items 2: taken from the KYC when made, and never moved
  attr_readonly :entity_id, :investor_id, :investor_kyc_id, :fund_id, :wording, :wording_digest, :accredited_choice, :qp_choice

  # The form's residence fields, saved on the KYC when it has none (EligibilityDeclarationsController)
  attr_accessor :country_code, :us_state_code

  before_validation :copy_from_kyc, on: :create
  before_validation :keep_the_words_shown, on: :create

  validates :accredited_basis, inclusion: { in: ACCREDITED_BASES.values.flatten.uniq, message: "must be chosen" }
  validate :basis_fits_the_kyc, on: :create
  validate :choices_were_offered, on: :create
  validates :qp_basis, inclusion: { in: QP_BASES }, allow_blank: true
  validates :look_through_count, numericality: { only_integer: true, greater_than: 0, less_than: 10_000 }
  validates :status, inclusion: { in: STATUSES }
  validates :review_note, length: { maximum: 500 }
  validates :review_note, presence: true, if: :rejected?

  scope :pending, -> { where(status: "pending_review") }
  scope :accepted, -> { where(status: "accepted") }

  STATUSES.each { |name| define_method(:"#{name}?") { status == name } }

  # What the investor read, or is about to: the SPV's own words, else CapHive's standard ones. A declaration from before
  # the words were kept was given on the standard ones
  def shown
    wording.presence || (fund && new_record? ? SpvDeclarationRule.new(fund).wording : DeclarationWording.default).shown_to(audience)
  end

  def digest_shown
    wording_digest || DeclarationWording.default.digest_for(audience)
  end

  # Whether it was asked of a person or a company
  def audience
    return wording["audience"] if wording.present?
    return investor_kyc.individual? ? "individual" : "non_individual" if new_record?

    # Read from the answer, so a list of old rows needs no KYC each
    (ACCREDITED_BASES["non_individual"] - [NONE]).include?(accredited_basis) ? "non_individual" : "individual"
  end

  # The words of the choices made
  def accredited_text = text_of("accredited", accredited_choice || accredited_basis)
  def qp_text = text_of("qp", qp_choice || qp_basis)

  # How long it lasts once accepted
  def months_when_accepted
    fund ? SpvDeclarationRule.new(fund).months : DeclarationWording::DEFAULT_MONTHS
  end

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
      # H18 — the months its SPV asks for, today
      if decision == "accepted"
        self.valid_months = months_when_accepted
        self.valid_until = Date.current + valid_months.months
      end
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

  # H18 — the form posts the id of a choice. What is kept is the choice, its fixed meaning, and all the words around it
  def keep_the_words_shown
    return if investor_kyc.nil? || wording.present?

    self.wording = shown
    self.wording_digest = DeclarationWording.digest(wording)
    picked = pick("accredited", accredited_basis)
    self.accredited_choice, self.accredited_basis = picked.values_at("id", "meaning") if picked
    picked = pick("qp", qp_basis)
    self.qp_choice, self.qp_basis = picked.values_at("id", "meaning") if picked
  end

  def pick(list, id)
    wording[list].find { |choice| choice["id"] == id }
  end

  def text_of(list, id)
    shown[list].find { |choice| choice["id"] == id }&.fetch("text")
  end

  # X14 — a choice this SPV hides, or one that never was, is refused whoever posts it
  def choices_were_offered
    errors.add(:accredited_basis, "must be chosen") if accredited_choice.nil? && errors.exclude?(:accredited_basis)
    errors.add(:qp_basis, "is not one of the choices") if qp_basis.present? && qp_choice.nil? && errors.exclude?(:qp_basis)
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
