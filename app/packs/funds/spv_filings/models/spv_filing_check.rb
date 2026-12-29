# ⑥ One comparison of a Form D with the SEC's public record. Kept and never edited; holds issuer figures only, no
# investor names. Worked examples H10, E22 — openspec/changes/us-spv-filings/business-rules.md
class SpvFilingCheck < ApplicationRecord
  belongs_to :entity
  belongs_to :spv_filing

  validates :outcome, inclusion: { in: %w[verified differs] }

  # Append-only
  def readonly?
    persisted? && !destroyed_by_association
  end
end
