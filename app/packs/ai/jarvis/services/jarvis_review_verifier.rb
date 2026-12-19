# frozen_string_literal: true

# Checks what the review writer (one Gemini Flash call, no tools) wrote against the pack it was given (reviews design §6). Fact-level, and
# stricter than the deep answers' key-figure check, which matches a figure against ANY number in the result it cites:
#
#   finding   cites at least one fact id, every id exists in the pack, and every figure and date in its text equals one of the facts
#             it CITES (or a number in a cited fact's label, e.g. "Investor 101", or in the review's subject, e.g. "Call 4").
#             Fails with a reason: no_citation, unknown_fact, number_mismatch, date_mismatch, recommendation
#   question / next step
#             cites nothing, so its figures must each equal a fact of the pack (any), and it must not recommend an investment
#   spoken    at most three sentences; every figure equal to a fact cited by a VERIFIED finding; else the safe line
#
# A finding that fails is kept and shown, marked "not checked", and is never spoken. Nothing the writer says is dropped silently, and
# nothing unverified reaches the voice.
module JarvisReviewVerifier
  MAX_SECTIONS = 8
  MAX_FINDINGS = 12
  MAX_ITEMS = 8
  MAX_TEXT = 600
  SPOKEN_SENTENCES = 3
  NOTHING_FLAGGED = /\ANothing flagged\.?\z/i
  SAFE_SPOKEN = "Here's the review of %<subject>s."

  Result = Struct.new(:review, :verified, :unchecked, keyword_init: true)

  module_function

  # @param raw [Hash] the writer's parsed JSON: spoken, sections, questions, next_steps
  # @param pack [JarvisReviewPack::Pack]
  # @return [Result] review is the hash stored on the run (strings, never HTML)
  def call(raw, pack)
    facts = pack.facts.index_by { |fact| fact[:id] }
    subject_figures = JarvisReviewNumbers.figures(pack.subject)
    sections = Array(raw["sections"]).first(MAX_SECTIONS).filter_map { |section| section_of(section, facts, subject_figures) }
    all_numbers = facts.values.flat_map { |fact| JarvisReviewNumbers.fact_numbers(fact) } + subject_figures.map(&:value)
    all_dates = facts.values.flat_map { |fact| JarvisReviewNumbers.fact_dates(fact) }
    review = { "kind" => pack.kind, "id" => pack.id, "subject" => pack.subject, "as_of" => pack.as_of.iso8601, "sections" => sections,
               "questions" => items_of(raw["questions"], all_numbers, all_dates), "next_steps" => items_of(raw["next_steps"], all_numbers, all_dates),
               "facts" => pack.facts, "flags" => pack.flags, "layout" => pack.layout,
               # Which firm template shaped it (version, when applied), for "How I know"; its wording lines stay with the writer
               "template" => pack.template&.except("wording") }.compact
    findings = sections.flat_map { |section| section["findings"] }
    review["spoken"] = spoken_of(raw["spoken"], findings, facts, pack)
    Result.new(review: review, verified: findings.count { |f| f["state"] == "verified" }, unchecked: findings.count { |f| f["state"] != "verified" })
  end

  def section_of(section, facts, subject_figures)
    return nil unless section.is_a?(Hash)

    findings = Array(section["findings"]).first(MAX_FINDINGS).filter_map { |finding| finding_of(finding, facts, subject_figures) }
    { "title" => section["title"].to_s.squish.truncate(80), "findings" => findings }
  end

  def finding_of(finding, facts, subject_figures)
    return nil unless finding.is_a?(Hash)

    text = finding["text"].to_s.squish.truncate(MAX_TEXT)
    return nil if text.blank?

    ids = Array(finding["fact_ids"]).map(&:to_s).uniq
    reason = failure_of(text, ids, facts, subject_figures)
    { "text" => text, "fact_ids" => ids, "state" => reason ? "not_checked" : "verified", "reason" => reason }.compact
  end

  # @return [String, nil] why the finding fails, or nil when it is backed
  def failure_of(text, ids, facts, subject_figures)
    # The one sentence that needs no fact: a section with nothing flagged says so (the brief tells the writer to)
    return nil if ids.empty? && NOTHING_FLAGGED.match?(text)
    return "no_citation" if ids.empty?
    return "unknown_fact" unless ids.all? { |id| facts.key?(id) }
    return "recommendation" if JarvisReviewNumbers::RECOMMENDATION.match?(text)

    cited = ids.map { |id| facts.fetch(id) }
    unbacked(text, cited.flat_map { |fact| JarvisReviewNumbers.fact_numbers(fact) } + subject_figures.map(&:value),
             cited.flat_map { |fact| JarvisReviewNumbers.fact_dates(fact) })
  end

  # @return [String, nil] number_mismatch / date_mismatch for the first figure or date nothing backs
  def unbacked(text, numbers, dates)
    figures, written_dates = JarvisReviewNumbers.scan(text)
    return "number_mismatch" unless figures.all? { |figure| JarvisReviewNumbers.backed?(figure, numbers) }
    return "date_mismatch" unless written_dates.all? { |readings| JarvisReviewNumbers.date_backed?(readings, dates) }

    nil
  end

  def items_of(list, numbers, dates)
    Array(list).first(MAX_ITEMS).filter_map do |item|
      text = (item.is_a?(Hash) ? item["text"] : item).to_s.squish.truncate(300)
      next if text.blank?

      reason = JarvisReviewNumbers::RECOMMENDATION.match?(text) ? "recommendation" : unbacked(text, numbers, dates)
      { "text" => text, "state" => reason ? "not_checked" : "verified", "reason" => reason }.compact
    end
  end

  # At most three sentences; each figure must be one a verified finding cites. Anything else: the safe line, which has no figures.
  def spoken_of(spoken, findings, facts, pack)
    safe = format(SAFE_SPOKEN, subject: pack.subject)
    text = spoken.to_s.squish
    return safe if text.blank?

    text = text.split(/(?<=[.!?])\s+/).first(SPOKEN_SENTENCES).join(" ")
    return safe if JarvisReviewNumbers::RECOMMENDATION.match?(text)

    cited = findings.select { |f| f["state"] == "verified" }.flat_map { |f| f["fact_ids"] }.uniq.filter_map { |id| facts[id] }
    numbers = cited.flat_map { |fact| JarvisReviewNumbers.fact_numbers(fact) } + JarvisReviewNumbers.figures(pack.subject).map(&:value)
    unbacked(text, numbers, cited.flat_map { |fact| JarvisReviewNumbers.fact_dates(fact) }) ? safe : text
  end
end
