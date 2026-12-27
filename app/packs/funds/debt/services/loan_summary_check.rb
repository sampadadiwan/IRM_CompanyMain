# ⑨ Decides whether a summary the AI wrote may be shown: every number and every name in it must be in the facts it was
# written from. Pure. It is strict on purpose: a refused summary costs nothing, as the figures stand without it.
# Worked example E-GE — openspec/changes/debt-fund-management/phase9-agents.md#44-loan-review-loanreviewagent-one-fund-per-run-mondays
class LoanSummaryCheck
  MAX_SENTENCES = 5
  MAX_LENGTH = 1_000
  NUMBER_WORDS = %w[two three four five six seven eight nine ten eleven twelve].each.with_index(2).to_h.freeze
  # Other ways to write an amount, which the facts never use
  REFUSED = %w[thirteen fourteen fifteen sixteen seventeen eighteen nineteen twenty thirty forty fifty sixty seventy eighty ninety hundred thousand lakh lakhs lac lacs crore crores million millions billion dozen half
               twice double triple].freeze
  # Words that may open a sentence. Any other capital letter is taken for a name
  OPENERS = %w[A About After Agreed All Also An And Another Around As At Before Between Both Borrowers But By Covenant Covenants Due Each Earned Every Expected For From Fund In Income Interest It Its Late Lenders Loan
               Loans More Most Next No None Nothing Of On One Only Other Over Payment Payments Received Repayment Repayments Several So Some Still That The Their There These They This Those To Together Total Under Until
               With Within You].freeze

  def self.ok?(summary, facts) = new(summary, facts).ok?

  def initialize(summary, facts)
    @summary = summary.to_s.strip
    @texts = leaves(facts)
  end

  def ok?
    return false if @summary.empty? || @summary.length > MAX_LENGTH || @summary.match?(/[<>*#\[\]]|https?:|www\./i)

    sentences.size <= MAX_SENTENCES && numbers_known? && names_known?
  end

  private

  # A full stop inside "₹24,00,000.00" or "Pvt. Ltd" doesn't end a sentence
  def sentences = @sentences ||= @summary.split(/(?<=[.!?])\s+(?=\p{Lu})/)

  def leaves(value)
    case value
    when Hash then value.flat_map { |key, inner| [key.to_s, *leaves(inner)] }
    when Array then value.flat_map { |inner| leaves(inner) }
    else [value.to_s]
    end
  end

  def numbers_in(text) = text.scan(/\d[\d,]*(?:\.\d+)?/).map { |n| BigDecimal(n.delete(",")) }

  # E-GE
  def numbers_known?
    # Digits of another script can't be compared
    return false if @summary.match?(/[\p{N}&&[^0-9]]/)

    known = @texts.flat_map { |text| numbers_in(text) }.to_set
    written = @summary.downcase.scan(/\p{L}+/)
    return false if written.intersect?(REFUSED)

    (numbers_in(@summary) + written.filter_map { |word| NUMBER_WORDS[word]&.to_d }).all? { |number| known.include?(number) }
  end

  def names_known?
    known = words(@texts.join(" ")).to_set(&:downcase)
    # "Feb" in the facts allows "February"
    Date::MONTHNAMES.compact.each { |month| known << month.downcase if known.include?(month.first(3).downcase) }
    sentences.all? do |sentence|
      words(sentence).each_with_index.all? { |word, i| !word.match?(/\A\p{Lu}/) || known.include?(word.downcase) || (i.zero? && (OPENERS.include?(word) || NUMBER_WORDS.key?(word.downcase))) }
    end
  end

  def words(text) = text.scan(/\p{L}[\p{L}\p{M}]*/)
end
