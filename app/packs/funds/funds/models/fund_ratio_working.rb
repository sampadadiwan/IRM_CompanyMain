# FP-G1 / D-FP1: the working behind one stored FundRatio: the parts, flows and input ids it was computed from, written
# by FundRatiosJob in the same run as the ratio (see FundRatioWorkingRecorder for the shape).
#
# A table of its own, not a column on fund_ratios: FundRatio is audited on every column and read with SELECT *, so a
# working column would copy tens of KB into `audits` on every run and into every list read. Deliberately not Trackable.
#
# A loan ratio's working has another shape, marked kind "definition": DebtRatioCalcs writes it and DebtRatioWorking reads it.
class FundRatioWorking < ApplicationRecord
  belongs_to :fund_ratio

  # The shape version FundRatioWorkingRecorder writes
  CURRENT_VERSION = 1
end
