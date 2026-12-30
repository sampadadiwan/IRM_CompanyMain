# One signed W-9 or W-8 of an investing entity (us-spv-investor-onboarding, design card ②). Append-only: the newest
# one counts. It holds no tax ID: that has one home, the KYC's PAN column (tax_id on the US site).
class InvestorTaxForm < ApplicationRecord
  audited
  include WithFolder

  KINDS = { "w9" => "W-9", "w8ben" => "W-8BEN", "w8bene" => "W-8BEN-E", "w8imy" => "W-8IMY", "w8exp" => "W-8EXP" }.freeze
  TIN_TYPES = { "SSN" => "SSN", "EIN" => "EIN", "ITIN" => "ITIN", "foreign" => "Foreign tax ID" }.freeze

  belongs_to :entity
  belongs_to :investor
  belongs_to :investor_kyc
  belongs_to :created_by, class_name: "User"
  attr_readonly :entity_id, :investor_id, :investor_kyc_id

  # The form's tax ID field, saved on the KYC when it has none (InvestorTaxFormsController); never stored here
  attr_accessor :tax_id

  before_validation :copy_from_kyc, on: :create
  before_validation :set_expiry

  validates :form_kind, inclusion: { in: KINDS.keys, message: "must be chosen" }
  validates :tin_type, inclusion: { in: TIN_TYPES.keys, message: "must be chosen" }
  validates :signed_on, presence: true
  validate :signed_on_not_in_future
  validates :treaty_country, inclusion: { in: ResidencyCodes::COUNTRIES.keys }, allow_blank: true
  validates :fatca_status, length: { maximum: 60 }
  validate :us_tax_id_for_w9, on: :create

  def kind_label
    KINDS[form_kind]
  end

  def w9?
    form_kind == "w9"
  end

  # A form signed today with an old date has already run out on 1 January of its fourth year
  def expired?
    expires_on.present? && expires_on < Date.current
  end

  # E7 — the KYC's tax ID in full, as typed (user, 30 Dec 2026: no masking)
  def tin
    investor_kyc.tax_identifier
  end

  def form_type = nil

  def folder_path
    "#{investor_kyc.folder_path}/Tax Forms"
  end

  def to_s
    "#{kind_label} of #{investor_kyc}"
  end

  private

  def copy_from_kyc
    return if investor_kyc.nil?

    self.entity_id = investor_kyc.entity_id
    self.investor_id = investor_kyc.investor_id
  end

  # H7 — a W-8 is good until 31 December of the third year after it was signed; a W-9 does not expire
  def set_expiry
    self.expires_on = signed_on && !w9? ? Date.new(signed_on.year + 3, 12, 31) : nil
  end

  def signed_on_not_in_future
    errors.add(:signed_on, "can't be in the future") if signed_on.present? && signed_on > Date.current
  end

  # X4 — a W-9 states a US tax ID, which has nine digits. The number itself is never in the message
  def us_tax_id_for_w9
    return unless w9? && investor_kyc

    errors.add(:base, "A W-9 needs a 9-digit SSN, EIN or ITIN on the KYC") unless investor_kyc.us_tax_number?
    errors.add(:tin_type, "must be SSN, EIN or ITIN on a W-9") if tin_type == "foreign"
  end
end
