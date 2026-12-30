# Whether a declaration counts for one US SPV, and until when (us-spv-investor-onboarding, design card ⑧). The one place
# that compares wording: the eligibility check, the limits, the nightly job and the KYC page all ask here.
#
#   covers?     — the investor read exactly this SPV's words, and either gave the declaration for this SPV or the SPV
#                 takes one already on file (H21, E30, E37)
#   expires_on  — this SPV's own number of months after the fund accepted it (E31)
class SpvDeclarationRule
  attr_reader :fund

  def initialize(fund)
    @fund = fund
    @setting = fund.spv_setting
  end

  def wording
    @wording ||= @setting&.declaration_wording || DeclarationWording.default
  end

  def months
    @setting&.try(:declaration_valid_months) || DeclarationWording::DEFAULT_MONTHS
  end

  # An SPV without stored settings takes earlier declarations, as every SPV did
  def takes_earlier?
    reuse = @setting&.try(:declaration_reuse)
    reuse.nil? || reuse
  end

  def same_wording?(declaration)
    declaration.digest_shown == wording.digest_for(declaration.audience)
  end

  def covers?(declaration)
    same_wording?(declaration) && (takes_earlier? || declaration.fund_id == fund.id)
  end

  # The stored date where the months agree, so nothing moves for an SPV on the usual 12
  def expires_on(declaration)
    return declaration.valid_until if declaration.reviewed_at.nil? || months == (declaration.valid_months || DeclarationWording::DEFAULT_MONTHS)

    declaration.reviewed_at.to_date + months.months
  end

  # Valid through its last day (E3, E4)
  def expired?(declaration)
    expires_on(declaration).present? && expires_on(declaration) < Date.current
  end
end
