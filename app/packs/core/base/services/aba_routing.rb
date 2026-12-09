# frozen_string_literal: true

# US ABA routing numbers: 9 digits whose weighted sum 3·(d1+d4+d7) + 7·(d2+d5+d8) + (d3+d6+d9) is a multiple of 10.
# Used for the fund's own bank routing number (payout file format ①) and every LP's routing number in a NACHA file
# (ready-or-left-out ④).
# Worked examples X2, E2, E34, E35 — openspec/changes/distribution-payout-files/business-rules.md
module AbaRouting
  WEIGHTS = [3, 7, 1, 3, 7, 1, 3, 7, 1].freeze

  module_function

  # E2, E35 — "021 000 021" and "021-000-021" are the same number; nil when nothing is left
  def normalize(value)
    value.to_s.gsub(/[\s-]/, "").presence
  end

  # X2 — 021000022 has the right length but fails the check digit
  def valid?(value)
    digits = normalize(value)
    return false unless digits&.match?(/\A\d{9}\z/)

    # Weighted sum of the nine digits must end in 0
    (digits.chars.map(&:to_i).zip(WEIGHTS).sum { |d, w| d * w } % 10).zero?
  end
end
