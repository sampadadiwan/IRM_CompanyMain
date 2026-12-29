# ① Checks which readings of the terms really give a figure the person knows. The AI only suggests readings; this
# rebuilds the whole schedule for each one and keeps those that give the figure exactly. Saves nothing.
# Worked examples H44, E40, X27 — openspec/changes/debt-fund-management/business-rules.md#4-describing-a-loan-in-words--phase-3
class LoanKnownFigureMatcher
  # At most three schedules are built for one request
  READINGS = 3

  # @param terms [Hash] the terms so far
  # @param figure [Hash] { "which" => "first", "cents" => 300_000_000 }
  # @param options [Array<Hash>] { "changes" => [{ "path", "after" }] }
  # @return [Array<Hash>] the options that give the figure, in the order suggested (E40: never chosen for the person)
  def self.call(entity_id:, terms:, figure:, options:)
    readings = options.first(READINGS).map { |option| [option, LoanTermsDraftAction.with_changes(terms, option["changes"])] }
    # Two ways of saying the same thing are one reading
    readings.uniq(&:last).select { |_, changed| LoanTermsFigures.new(entity_id, changed).match?(figure["which"], figure["cents"]) }.map(&:first)
  end
end
