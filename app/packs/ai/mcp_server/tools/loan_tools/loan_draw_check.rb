# frozen_string_literal: true

# Why money can't be lent on a loan today, in the words Record draw refuses with, or none. Runs LoanDrawRecorder's own
# checks on the smallest draw that could be made, without its lock and without saving anything.
class LoanDrawCheck < LoanDrawRecorder
  def initialize(loan, on: Time.zone.today)
    @version = loan.active_version
    # A payment list is lent whole (X13); anything else can start with a cent
    super(loan, on, @version&.uploaded? ? loan.commitment_cents : 1, nil, nil)
  end

  # @return [Array<String>]
  def refusals
    check
    @errors
  end

  # Only looks
  def call = raise(NotImplementedError, "LoanDrawCheck never records a draw")
end
