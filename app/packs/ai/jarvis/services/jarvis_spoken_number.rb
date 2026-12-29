# frozen_string_literal: true

# Finds the money-like figures in something Jarvis SAID, the way people say them (design D19): "seven lakh fifty thousand",
# "four point two crore", "one and a half crore", "approximately three hundred seventy-five crore", "4.2 crore", "375 करोड़".
# Phase 0 read only digits; a right answer spoken in words was flagged. The figure check compares what this returns with what the
# lookups carried.
#
# A figure counts when it carries a scale word (thousand, lakh, crore, million, billion), is written with grouping commas, or is
# 10,000 or more. "Seven investors" and "twenty twenty-six" are not figures.
#
#   scan("about four point two crore")
#   # => [{ phrase: "about four point two crore", value: 42_000_000, unit: 1_000_000, hedged: true }]
#
# `unit` is the precision the speaker stated: the smallest scale word used, divided by ten for each decimal digit ("4.2 crore" is
# 1,000,000; "four crore" is 10,000,000). A hedged figure ("about four crore") may be off by half of it.
#
# @see openspec/changes/add-jarvis-console/design.md (D19), lld.md (Algorithms "Spoken number")
module JarvisSpokenNumber
  UNITS_WORDS = %w[zero one two three four five six seven eight nine].each_with_index.to_h.freeze
  TEENS = %w[ten eleven twelve thirteen fourteen fifteen sixteen seventeen eighteen nineteen].each_with_index.to_h { |w, i| [w, 10 + i] }.freeze
  TENS = %w[twenty thirty forty fifty sixty seventy eighty ninety].each_with_index.to_h { |w, i| [w, (i + 2) * 10] }.freeze
  SCALES = { "thousand" => 1_000, "lakh" => 100_000, "lakhs" => 100_000, "lac" => 100_000, "lacs" => 100_000, "crore" => 10_000_000,
             "crores" => 10_000_000, "cr" => 10_000_000, "million" => 1_000_000, "millions" => 1_000_000, "mn" => 1_000_000,
             "billion" => 1_000_000_000, "billions" => 1_000_000_000, "bn" => 1_000_000_000,
             "करोड़" => 10_000_000, "लाख" => 100_000, "हज़ार" => 1_000, "हजार" => 1_000 }.freeze
  HEDGES = %w[about approximately around roughly nearly almost circa लगभग करीब क़रीब].freeze
  HEDGE_WINDOW = 3
  PLAIN_MIN = 10_000
  DEVANAGARI_DIGITS = %w[०१२३४५६७८९ 0123456789].freeze
  TOKEN = /\d[\d,]*(?:\.\d+)?|[\p{L}\p{M}]+/

  # Scale and hedge words are compared after the same Unicode normalisation as the text (करोड़ may arrive composed or not)
  def self.fold(word) = word.unicode_normalize(:nfkd)

  FOLDED_SCALES = SCALES.transform_keys { |word| fold(word) }.freeze
  FOLDED_HEDGES = HEDGES.map { |word| fold(word) }.freeze

  module_function

  # @param text [String] what Jarvis said
  # @return [Array<Hash>] { phrase:, value:, unit:, hedged: } in the order spoken
  def scan(text)
    tokens = fold(text.to_s).tr(*DEVANAGARI_DIGITS).downcase.scan(TOKEN).map { |token| token.sub(/,+\z/, "") }
    found = []
    i = 0
    while i < tokens.size
      parsed = parse(tokens, i)
      if parsed
        found << parsed[:figure].merge(hedged: hedged?(tokens, i)) if parsed[:figure]
        i = parsed[:next]
      else
        i += 1
      end
    end
    found
  end

  # The percentages said: "45.5%", "forty-five point five percent", "18 per cent". They are not money, so #scan leaves them out
  # @return [Array<Hash>] as #scan; `unit` is 1 for "45 percent" and 0.1 for "45.5 percent"
  def percentages(text)
    tokens = fold(text.to_s).tr(*DEVANAGARI_DIGITS).downcase.gsub("%", " percent ").scan(TOKEN).map { |token| token.sub(/,+\z/, "") }
    found = []
    i = 0
    while i < tokens.size
      parsed = parse(tokens, i)
      after = parsed && tokens[parsed[:next], 2]
      found << { phrase: "#{tokens[i...parsed[:next]].join(' ')} percent", value: parsed[:value].to_f, unit: (BigDecimal(1) / (10**parsed[:decimals])).to_f, hedged: hedged?(tokens, i) } if after && (%w[percent percentage].include?(after.first) || after == %w[per cent])
      i = parsed ? parsed[:next] : i + 1
    end
    found
  end

  def hedged?(tokens, start)
    tokens[[start - HEDGE_WINDOW, 0].max...start].any? { |token| FOLDED_HEDGES.include?(token) }
  end

  # Reads one figure starting at tokens[i]; nil when no number starts there
  # @return [Hash, nil] { figure: Hash|nil (nil: a number that is not a money figure), next: index after it, value:, decimals: }
  def parse(tokens, start)
    state = { total: 0, current: 0, kind: nil, scale_used: nil, decimals: 0, grouped: false, any_scale: false, started: false }
    i = start
    i = begin_phrase(tokens, i, state)
    i = continue_phrase(tokens, i, state)
    return nil unless state[:started]

    { figure: figure_of(tokens[start...i], state), next: [i, start + 1].max, value: state[:total] + state[:current], decimals: state[:decimals] }
  end

  def begin_phrase(tokens, i, state)
    word = tokens[i]
    if %w[a an].include?(word) && FOLDED_SCALES.key?(tokens[i + 1])
      state[:current] = 1
      state[:started] = true
      return i + 1
    end
    i
  end

  def continue_phrase(tokens, i, state)
    while i < tokens.size
      word = tokens[i]
      nxt = step(tokens, i, word, state)
      break unless nxt

      state[:started] = true
      i = nxt
    end
    i
  end

  # Applies tokens[i] to the state; returns the next index, or nil when the token does not belong to this number
  def step(tokens, i, word, state)
    if word.match?(/\A\d/)
      return nil unless [nil, :scale].include?(state[:kind])

      state[:grouped] ||= word.include?(",")
      state[:decimals] = word.split(".")[1].to_s.length
      state[:current] += BigDecimal(word.delete(","))
      state[:kind] = :digits
      return i + 1
    end
    return scale_step(i, word, state) if FOLDED_SCALES.key?(word)
    return hundred_step(i, state) if word == "hundred"
    return point_step(tokens, i, state) if word == "point" && state[:started]
    return and_step(tokens, i, state) if word == "and" && state[:started]

    word_step(i, word, state)
  end

  def word_step(i, word, state)
    kind = state[:kind]
    if (value = TENS[word])
      return nil unless [nil, :hundred, :scale, :and].include?(kind)

      state[:current] += value
      state[:kind] = :tens
    elsif (value = TEENS[word] || UNITS_WORDS[word])
      allowed = value >= 10 ? [nil, :hundred, :scale, :and] : [nil, :tens, :hundred, :scale, :and]
      return nil unless allowed.include?(kind)
      return nil if value.zero? && kind

      state[:current] += value
      state[:kind] = :unit
    else
      return nil
    end
    i + 1
  end

  def hundred_step(i, state)
    return nil unless %i[unit tens digits].include?(state[:kind])

    state[:current] *= 100
    state[:kind] = :hundred
    i + 1
  end

  def scale_step(i, word, state)
    size = FOLDED_SCALES.fetch(word)
    # "one thousand thirty one crore" is 1,031 crore: a larger scale word multiplies all that came before it
    if state[:scale_used] && size > state[:scale_used]
      state[:total] = (state[:total] + state[:current]) * size
      state[:current] = 0
      state[:scale_used] = size
      state[:kind] = :scale
      return i + 1
    end
    return nil if state[:kind] == :scale && state[:current].zero?

    state[:total] += (state[:current].zero? ? 1 : state[:current]) * size
    state[:current] = 0
    state[:scale_used] = [state[:scale_used], size].compact.min
    state[:any_scale] = true
    state[:kind] = :scale
    i + 1
  end

  # "four point two", "4 point 2 5"
  def point_step(tokens, i, state)
    digits = +""
    j = i + 1
    while j < tokens.size
      word = tokens[j]
      digit = UNITS_WORDS[word] || (word.match?(/\A\d\z/) ? word.to_i : nil)
      break unless digit

      digits << digit.to_s
      j += 1
    end
    return nil if digits.empty? || state[:kind].nil? || state[:kind] == :scale

    state[:current] += BigDecimal("0.#{digits}")
    state[:decimals] = digits.length
    state[:kind] = :digits
    j
  end

  # "one and a half crore"; "and" inside "one hundred and five"
  def and_step(tokens, i, state)
    if tokens[i + 1] == "a" && tokens[i + 2] == "half" && state[:current].positive?
      state[:current] += 0.5
      state[:decimals] = [state[:decimals], 1].max
      state[:kind] = :digits
      return i + 3
    end
    return nil unless %i[hundred scale].include?(state[:kind]) && (TENS.key?(tokens[i + 1]) || TEENS.key?(tokens[i + 1]) || UNITS_WORDS.key?(tokens[i + 1]))

    state[:kind] = :and
    i + 1
  end

  def figure_of(phrase_tokens, state)
    # A trailing "and" belongs to the sentence, not the number
    phrase_tokens = phrase_tokens[0...-1] while phrase_tokens.last == "and"
    value = state[:total] + state[:current]
    return nil unless state[:any_scale] || state[:grouped] || value >= PLAIN_MIN

    unit = (state[:scale_used] || 1) * (BigDecimal(1) / (10**state[:decimals]))
    { phrase: phrase_tokens.join(" "), value: value.to_f, unit: unit.to_f }
  end
end
