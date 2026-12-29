# frozen_string_literal: true

# Is each key figure of a deep answer in the lookup it cites? (add-jarvis-slow-brain D43, lld "Figure normalise"). Plain number matching, no
# model: the shown value is normalised ("₹31,50,000.00", "₹31.50 lakh", "₹56 Cr", "2.25%", "−₹25,890.41") with the precision it was
# written to (half a unit of its last digit), and compared with the numeric leaves of the cited result (a *_cents leaf also as cents/100).
#
#   "₹31.50 lakh"  vs  amount_cents 315000000  -> verified      (3,150,000 within ±500)
#   "₹31.50 lakh"  vs  3150500.01              -> not verified  (500.01 away)
#   "2.25%"        vs  0.0225                  -> verified      (a percent matches as 2.25 or 0.0225)
#
# A figure citing no lookup, or one that does not exist (or expired from Redis), is "not_verified". The cited values go to
# support_assistant_reads.figures ONCE per read (that table is append-only: only a row still holding none is filled), so the read log
# shows what each lookup was cited for; the result itself is never stored.
module JarvisFigureVerifier
  SCALES = { "lakh" => 100_000, "lakhs" => 100_000, "lac" => 100_000, "lacs" => 100_000, "l" => 100_000, "crore" => 10_000_000,
             "crores" => 10_000_000, "cr" => 10_000_000, "million" => 1_000_000, "mn" => 1_000_000, "m" => 1_000_000,
             "billion" => 1_000_000_000, "bn" => 1_000_000_000, "thousand" => 1_000, "k" => 1_000 }.freeze
  NUMBER = /\d[\d,]*(?:\.\d+)?/
  EPSILON = 1e-9
  # Tool name => the plain label on the figure's "✓ Ledger" tick; anything else is its tool name in words
  SOURCE_LABELS = { "list_account_entries" => "Ledger", "recompute_account_entry" => "Fee lines", "list_side_letters" => "Side letter",
                    "list_capital_commitments" => "Commitment", "explain_commitment_balance" => "Commitment",
                    "list_capital_remittances" => "Remittance", "list_capital_calls" => "Capital call" }.freeze

  Shown = Struct.new(:amounts, :precision, keyword_init: true)

  module_function

  # @param figures [Array<Hash>] { "label", "value", "refs" } from JarvisDeepAnswer
  # @param run [JarvisDeepRun]
  # @return [Array<Hash>] the same, each with "state" ("verified"/"not_verified"), "ref" (the lookup that carried it) and "source_label"
  def verify(figures, run)
    cache = {}
    # one query for every cited read's tool, not one per figure
    tools = SupportAssistantRead.where(request_id: run.request_id).where.not(call_ref: nil).pluck(:call_ref, :tool).to_h
    cache[:tools] = tools
    checked = figures.map { |figure| check_one(figure, run, cache) }
    record_cited(checked, run)
    checked
  end

  # The numbers a shown value stands for, with the precision it was written to; nil when it holds no number
  # @param text [String] "₹31.50 lakh", "-₹25,890.41", "2.25%"
  # @return [Shown, nil] values (percent: 2.25 and 0.0225), precision in the same unit as the values' first entry
  def normalise(text)
    raw = text.to_s.tr("−–", "--")
    m = NUMBER.match(raw)
    return nil unless m

    digits = m[0].delete(",")
    decimals = digits.include?(".") ? digits.split(".").last.size : 0
    value = BigDecimal(digits)
    after = raw[m.end(0)..].to_s.strip.downcase
    negative = raw[0...m.begin(0)].include?("-")
    scale = SCALES[after[/\A[a-z]+/].to_s] if after.match?(/\A[a-z]+\b/)
    if after.start_with?("%", 'percent')
      half = (BigDecimal(10)**-decimals) / 2
      values = [value, value / 100]
      return Shown.new(amounts: sign(values, negative), precision: [half, half / 100])
    end

    return Shown.new(amounts: sign([value * scale], negative), precision: [(BigDecimal(10)**-decimals) * scale / 2]) if scale

    # Plain money: the rounding of the last shown cent
    Shown.new(amounts: sign([value], negative), precision: [[(BigDecimal(10)**-decimals) / 2, BigDecimal("0.01")].max])
  end

  def sign(values, negative) = negative ? values.map(&:-@) : values

  # @return [Boolean] does the shown text equal any candidate within the precision it was written to
  def match?(shown, candidates, sign_insensitive: false)
    shown.amounts.each_with_index.any? do |value, i|
      tolerance = shown.precision[i] + EPSILON
      candidates.any? do |c|
        (c - value).abs <= tolerance || (sign_insensitive && (c.abs - value.abs).abs <= tolerance)
      end
    end
  end

  # @return [Array<BigDecimal>] every number in a stored lookup result: JSON leaves (a *_cents leaf also divided by 100) and, as a
  #   fallback for text results, the numbers written in the text
  def candidates(text)
    out = []
    begin
      walk(JSON.parse(McpToolBridge.split_cut(text).first), nil, out)
    rescue JSON::ParserError
      nil
    end
    text.to_s.scan(NUMBER).each { |n| out << BigDecimal(n.delete(",")) }
    out.uniq
  end

  def walk(node, key, out)
    case node
    when Hash then node.each { |k, v| walk(v, k.to_s, out) }
    when Array then node.each { |v| walk(v, key, out) }
    when Numeric, /\A-?\d+(?:\.\d+)?\z/
      n = BigDecimal(node.to_s)
      out << n
      out << (n / 100) if key.to_s.end_with?("_cents")
    end
  end

  def check_one(figure, run, cache)
    refs = Array(figure["refs"])
    shown = normalise(figure["value"])
    # The first cited lookup that carries the number is the figure's source
    hit = shown && refs.find do |ref|
      text = (cache[ref] ||= JarvisCallRefs.result(run, ref))
      text && match?(shown, candidates(text), sign_insensitive: figure["label"].to_s.match?(/adj/i))
    end
    figure.merge("state" => hit ? "verified" : "not_verified", "ref" => hit || refs.first, "source_label" => hit ? source_label(cache[:tools], hit) : nil)
  end

  def source_label(tools, ref)
    tool = tools[ref]
    SOURCE_LABELS[tool] || tool.to_s.sub(/\A(?:list|get|read)_/, "").humanize
  end

  # Fills figures on the reads cited by a VERIFIED figure, once ({"3150000.0" => "charged"}); a read that already holds figures is left
  def record_cited(checked, run)
    checked.select { |f| f["state"] == "verified" }.group_by { |f| f["ref"] }.each do |ref, list|
      cited = list.to_h { |f| [normalise(f["value"]).amounts.first.to_f.to_s, f["label"].to_s.truncate(60)] }
      SupportAssistantRead.where(request_id: run.request_id, call_ref: ref, figures: nil).update_all(figures: cited)
    end
  end
end
