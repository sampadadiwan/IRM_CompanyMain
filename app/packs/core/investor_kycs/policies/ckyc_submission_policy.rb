# A CKYC submission's possible duplicates and the decision on them belong to the fund users who may
# register the KYC (InvestorKycPolicy#ckyc_register?): same firm, KYC approver, CKYC enabled (X24)
class CkycSubmissionPolicy < ApplicationPolicy
  def matches?
    InvestorKycPolicy.new(user, record.investor_kyc).ckyc_register?
  end

  def decide?
    matches?
  end
end
