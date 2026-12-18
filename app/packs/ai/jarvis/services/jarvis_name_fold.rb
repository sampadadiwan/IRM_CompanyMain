# frozen_string_literal: true

# Writes a name the way it is SAID, so "Bhawna Shah", "भावना शाह" and "Bhavna Shah" meet (design D16). Both sides of a comparison
# are folded the same way, so the folds only need to be consistent, not linguistically perfect.
#
# @see openspec/changes/add-jarvis-console/lld.md (Algorithms "Name fold")
module JarvisNameFold
  TITLES = %w[mr mrs ms dr shri smt sri kum].freeze
  LEGAL = %w[pvt private ltd limited llp inc llc].freeze
  WORDS = %w[zero one two three four five six seven eight nine ten eleven twelve thirteen fourteen fifteen sixteen seventeen eighteen
             nineteen twenty].each_with_index.to_h.freeze
  ROMAN = %w[I II III IV V VI VII VIII IX X XI XII XIII XIV XV XVI XVII XVIII XIX XX].each_with_index.to_h { |roman, i| [roman, i + 1] }.freeze
  FOLDS = [%w[aa a], %w[ee i], %w[oo u], %w[w v], %w[ph f], %w[th t], %w[dh d], %w[bh b], %w[kh k], %w[gh g], %w[sh s], %w[z j]].freeze

  # Devanagari to Latin. Consonants carry an inherent vowel, written "A" here so the schwa rules below can drop it.
  CONSONANTS = { "क" => "k", "ख" => "kh", "ग" => "g", "घ" => "gh", "ङ" => "n", "च" => "ch", "छ" => "chh", "ज" => "j", "झ" => "jh", "ञ" => "n",
                 "ट" => "t", "ठ" => "th", "ड" => "d", "ढ" => "dh", "ण" => "n", "त" => "t", "थ" => "th", "द" => "d", "ध" => "dh", "न" => "n",
                 "प" => "p", "फ" => "ph", "ब" => "b", "भ" => "bh", "म" => "m", "य" => "y", "र" => "r", "ल" => "l", "व" => "v", "श" => "sh",
                 "ष" => "sh", "स" => "s", "ह" => "h" }.freeze
  VOWELS = { "अ" => "a", "आ" => "a", "इ" => "i", "ई" => "i", "उ" => "u", "ऊ" => "u", "ए" => "e", "ऐ" => "ai", "ओ" => "o", "औ" => "au", "ऋ" => "ri" }.freeze
  MATRAS = { "ा" => "a", "ि" => "i", "ी" => "i", "ु" => "u", "ू" => "u", "े" => "e", "ै" => "ai", "ो" => "o", "ौ" => "au", "ृ" => "ri" }.freeze
  HALANT = "्"
  NUKTA = "़"
  ANUSVARA = %w[ं ँ].freeze
  DEVANAGARI = /[ऀ-ॿ]/

  module_function

  # @param text [String]
  # @return [String] the folded name, tokens joined by one space
  def fold(text)
    tokens(text).join(" ")
  end

  # @return [Array<String>]
  def tokens(text)
    raw = romanise(text.to_s.unicode_normalize(:nfkd)).gsub(%r{\bm/s\b}i, " ").gsub("&", " and ").unicode_normalize(:nfkd).gsub(/\p{Mn}/, "")
    raw.split(/[^[:alnum:]]+/).compact_blank.filter_map { |word| token(word) }
  end

  def token(word)
    return ROMAN[word].to_s if ROMAN.key?(word)

    lower = word.downcase
    return nil if TITLES.include?(lower) || LEGAL.include?(lower)
    return WORDS[lower].to_s if WORDS.key?(lower)
    return lower if lower.match?(/\A\d+\z/)

    spelled(lower)
  end

  def spelled(word)
    out = FOLDS.inject(word) { |text, (from, to)| text.gsub(from, to) }.squeeze
    out.end_with?("y") && out.length > 1 ? "#{out[0..-2]}i" : out
  end

  # Latin text passes through; Devanagari letters become Latin with the schwa rules applied per word
  def romanise(text)
    return text unless text.match?(DEVANAGARI)

    text.split(/(\s+)/).map { |word| word.match?(DEVANAGARI) ? schwa(transliterate(word)) : word }.join
  end

  def transliterate(word)
    out = +""
    word.each_char do |char|
      if CONSONANTS.key?(char) then out << CONSONANTS[char] << "A"
      elsif MATRAS.key?(char)
        out.delete_suffix!("A")
        out << MATRAS[char]
      elsif char == HALANT then out.delete_suffix!("A")
      elsif ANUSVARA.include?(char) then out << "n"
      elsif VOWELS.key?(char) then out << VOWELS[char]
      elsif char != NUKTA then out << char
      end
    end
    out
  end

  # An inherent vowel is silent at the end of a word and between a vowel-consonant and a consonant (kul-kar-ni, not kula-kar-ni)
  def schwa(word)
    word.delete_suffix("A").gsub(/(?<=[aeiou][^aeiouA])A(?=[^aeiouA][aeiouA])/, "").tr("A", "a")
  end
end
