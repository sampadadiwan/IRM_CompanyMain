# ⑧ Draws follow their facility. Repayments are reached only through their draw, so they have no policy of their own.
class FundBorrowingPolicy < FundFacilityPolicy
  class Scope < FundFacilityPolicy::Scope; end
end
