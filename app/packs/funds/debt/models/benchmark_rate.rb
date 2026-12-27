# ② A dated reference rate (SOFR, MIBOR…) a floating loan resets to. Typed by staff, per firm.
class BenchmarkRate < ApplicationRecord
  BENCHMARKS = ["SOFR", "MIBOR", "T-bill 91 day", "Repo rate"].freeze

  audited

  belongs_to :entity
  attr_readonly :entity_id

  validates :benchmark, inclusion: { in: BENCHMARKS }
  validates :rate_on, presence: true, uniqueness: { scope: %i[entity_id benchmark], message: "already has a rate" }
  validates :rate_pct, numericality: { greater_than: -10, less_than_or_equal_to: 100 }

  # [[date, rate], …] oldest first: what the schedule builder needs
  def self.series(entity_id, benchmark)
    where(entity_id:, benchmark:).order(:rate_on).pluck(:rate_on, :rate_pct)
  end
end
