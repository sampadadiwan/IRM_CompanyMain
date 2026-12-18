# frozen_string_literal: true

# The last gate before Jarvis' voice reads a script word for word (add-jarvis-slow-brain D44, design ⑦ step 5). The Spoken text of a deep
# answer is kept only when:
#
#   - it has at most 3 sentences,
#   - it names at most 2 figures, and
#   - every figure it names equals a VERIFIED key figure (same normalising and precision as JarvisFigureVerifier).
#
# Anything else becomes "Here's what I found." — the card still shows every verified figure, the voice just does not recite numbers
# nobody checked. Figures are found the way people say them (JarvisSpokenNumber: "thirty-two lakh", "₹31,50,000.00") plus a percent
# written in digits ("2.25%"), which the console scanner leaves out.
module JarvisSpokenCheck
  MAX_SENTENCES = 3
  MAX_FIGURES = 2
  PERCENT = /\d+(?:\.\d+)?\s*%/

  module_function

  # @param spoken [String]
  # @param figures [Array<Hash>] key figures after JarvisFigureVerifier
  # @return [String] the spoken text, or JarvisDeepAnswer::FALLBACK_SPOKEN
  def call(spoken, figures)
    spoken = spoken.to_s.squish
    return JarvisDeepAnswer::FALLBACK_SPOKEN if spoken.empty? || sentences(spoken) > MAX_SENTENCES

    named = named_figures(spoken)
    return JarvisDeepAnswer::FALLBACK_SPOKEN if named.size > MAX_FIGURES

    verified = figures.select { |f| f["state"] == "verified" }.filter_map { |f| JarvisFigureVerifier.normalise(f["value"]) }
    named.all? { |shown| verified.any? { |kf| equal?(shown, kf) } } ? spoken : JarvisDeepAnswer::FALLBACK_SPOKEN
  end

  # A full stop inside a number ("2.25", "₹31,50,000.00") is not a sentence end: a stop must be followed by space or the end
  def sentences(text) = text.split(/(?<=[.!?])(?:\s+|\z)/).count { |s| !s.strip.empty? }

  # @return [Array<JarvisFigureVerifier::Shown>]
  def named_figures(spoken)
    said = JarvisSpokenNumber.scan(spoken).map do |f|
      JarvisFigureVerifier::Shown.new(amounts: [BigDecimal(f[:value].to_r, 30)], precision: [f[:hedged] ? BigDecimal(f[:unit].to_r, 30) / 2 : BigDecimal("0.01")])
    end
    percents = spoken.scan(PERCENT).filter_map { |p| JarvisFigureVerifier.normalise(p) }
    # a percent of "2.25%" is also read by the scanner as nothing (small number), so the two lists never double count
    said + percents
  end

  # The spoken figure is the key figure when one of its readings falls within either one's precision
  def equal?(spoken, key)
    spoken.amounts.any? do |sv|
      key.amounts.each_with_index.any? { |kv, i| (sv - kv).abs <= [spoken.precision.first, key.precision[i]].max + JarvisFigureVerifier::EPSILON }
    end
  end
end
