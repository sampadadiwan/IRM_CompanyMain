# ① What still stands between a described loan and its terms form, in words. Asked by the page, which greys out "Use
# these terms", and again by LoanTermsDraftAction.use, which refuses.
# Worked example E42 — openspec/changes/debt-fund-management/business-rules.md#4-describing-a-loan-in-words--phase-3
class LoanTermsReadiness
  def initialize(draft)
    @draft = draft
  end

  def figures = @figures ||= LoanTermsFigures.new(@draft.entity_id, @draft.terms)

  # Known figures the terms no longer give
  def broken_figures = @broken_figures ||= @draft.known_figures.reject { |f| figures.match?(f["which"], f["cents"]) }

  # @return [Array<String>] "answer 1 question", "confirm 1 assumption", …; empty when the terms can be used
  def blockers
    return ["wait until CapHive has read the text"] if @draft.running_round || @draft.current_round_no.zero?

    questions = @draft.open_items("question").size
    # The unexplained sentences are read and confirmed the same way
    assumptions = @draft.open_items("assumption").size + @draft.open_items("check").size
    list = []
    list << "answer #{counted(questions, 'question')}" if questions.positive?
    list << "confirm #{counted(assumptions, 'assumption')}" if assumptions.positive?
    list << "accept or decline the proposed change" if @draft.proposal
    # Until the questions are answered, incomplete terms are nothing new
    list << "correct this: #{figures.problems.to_sentence}" if questions.zero? && figures.problems.any?
    list << "match or remove #{counted(broken_figures.size, 'known figure')}" if figures.problems.empty? && broken_figures.any?
    list
  end

  private

  def counted(count, noun) = "#{count} #{noun.pluralize(count)}"
end
