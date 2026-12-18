# frozen_string_literal: true

# Do the figures Jarvis SPOKE appear in what the server looked up for that turn? (design R4, D6)
#
# Reads the money-like figures out of the spoken text (digits with crore / lakh / million / billion / thousand or the Hindi
# करोड़ / लाख, or a grouped or large plain number such as 4,20,00,000) and compares each with the figures stored on the turn's
# lookups, within ±1%.
#
#   "ok"        every spoken figure matches a looked-up figure
#   "mismatch"  at least one spoken figure matches none — flagged for review ("spoken figure not found in lookups")
#   "none"      no figure was spoken, or the turn made no lookup
#
# Not figures: small plain numbers ("7 investors", "17 December", "2026") — counts are the model's own words, and a year
# or a date would flag a correct answer. A review reads those in the turn text.
#
# @see openspec/changes/add-jarvis-voice-spike/design.md (card ⑦)
module JarvisFigureCheck
  UNITS = { "crore" => 10_000_000, "crores" => 10_000_000, "cr" => 10_000_000, "करोड़" => 10_000_000, "करोड" => 10_000_000,
            "lakh" => 100_000, "lakhs" => 100_000, "lac" => 100_000, "लाख" => 100_000,
            "million" => 1_000_000, "mn" => 1_000_000, "billion" => 1_000_000_000, "bn" => 1_000_000_000, "thousand" => 1_000 }.freeze
  NUMBER = /(?<number>\d[\d,]*(?:\.\d+)?)\s*(?<unit>#{UNITS.keys.sort_by { |k| -k.length }.join('|')})?(?!\p{L})/i
  DEVANAGARI_DIGITS = %w[०१२३४५६७८९ 0123456789].freeze
  # A plain number this large (or one written with grouping commas) is a money figure even with no unit word
  PLAIN_MIN = 10_000
  TOLERANCE = 0.01

  module_function

  # @param turn [JarvisTurn]
  # @return [String] "ok", "mismatch" or "none"
  def call(turn)
    spoken = figures_in(turn.spoken_text)
    looked_up = turn.lookups.pluck(:figures).flatten.compact.map(&:to_f)
    return "none" if spoken.empty? || looked_up.empty?

    spoken.all? { |figure| looked_up.any? { |known| close?(figure, known) } } ? "ok" : "mismatch"
  end

  # @return [Array<Float>] the money-like figures in a text, in base units (4.2 crore → 42000000.0)
  def figures_in(text)
    text.to_s.tr(*DEVANAGARI_DIGITS).scan(NUMBER).filter_map do |number, unit|
      value = BigDecimal(number.delete(","))
      factor = unit ? UNITS.fetch(unit.downcase) : 1
      next unless unit || number.include?(",") || value >= PLAIN_MIN

      (value * factor).to_f
    end
  end

  def close?(spoken, known)
    (spoken - known).abs <= [known.abs, 1].max * TOLERANCE
  end
end
