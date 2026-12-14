# A CKYC submission's possible duplicates and the decision on them belong to the fund users who may
# register the KYC (InvestorKycPolicy#ckyc_register?): same firm, KYC approver, CKYC enabled (X24).
# Dark unless CKYC_VERSION=2 (restore-ckyc-1-0, X10).
class CkycSubmissionPolicy < ApplicationPolicy
  def matches?
    Ckyc.v2? && InvestorKycPolicy.new(user, record.investor_kyc).ckyc_register?
  end

  def decide?
    matches?
  end
end
