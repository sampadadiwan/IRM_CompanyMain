# frozen_string_literal: true

# The side letter terms about fees that the user may see, on the folios asked about (fund_fees, views terms and check).
#
# A term is a sentence a person or the letter reader wrote. A rate is read from it only when it plainly says one ("reduced to 1.75%"); every
# other sentence, and one whose longer text sets a condition, is shown as it is and compared with nothing. Read through
# SideLetterObligationPolicy's scope: with the feature off, or for somebody who may not see side letters, there are none, and `seen?` lets the view say so.
class FundFeeLetters
  TITLE_LENGTH = 200
  # "to 1.75%", "at 1.5 per cent", "fee of 1%"
  RATE = /\b(?:to|at|of|is)\s+(\d{1,2}(?:\.\d+)?)\s*(?:%|per\s?cent)/i
  # The only other words a term may have and still be compared: any other ("on invested capital", "if above 50 crore", "a discount of") may be a
  # condition or another fee, and is not guessed at
  PLAIN_WORDS = %w[the a an is be of to at and shall will management mgmt advisory fee fees rate reduced lowered lower charged set fixed payable per annum pa p year yearly annual annually
                   onwards onward class investor investors].to_set.freeze
  # In the longer text behind the title
  CONDITION = /\b(if|provided|subject|unless|until|as long as|so long as|exceeds?|at least|minimum|only|except|condition\w*|in the event|where|when)\b/i
  FROM_YEAR = /\bfrom\s+(?:the\s+)?(first|second|third|fourth|fifth|sixth|seventh|\d{1,2})(?:st|nd|rd|th)?\s+(?:year|anniversary)/i
  YEARS = %w[first second third fourth fifth sixth seventh].freeze
  OVER = %w[waived expired].freeze

  Term = Struct.new(:id, :kind, :title, :review, :status, :mfn, :mfn_review, :folio, :details) do
    def equal_treatment? = kind == "mfn" || (mfn && kind != "fees")
    def approved? = review == "approved"
    def in_force = approved? ? "yes, reviewed" : "waiting for review, not in force yet"

    # The yearly rate it plainly says, or nil
    def rate
      said = title.to_s
      return if kind != "fees" || details.to_s.match?(CONDITION) || !said.match?(FundFeeNames::MANAGEMENT) || !said.match?(RATE)

      rest = said.sub(RATE, " ").sub(FROM_YEAR, " ")
      said[RATE, 1].to_d if rest.downcase.scan(/[[:alnum:]%]+/).all? { |word| PLAIN_WORDS.include?(word) }
    end

    # "from the third year" => 3; nil when it names no year
    def from_year = (word = title.to_s[FROM_YEAR, 1]&.downcase) && (YEARS.index(word)&.next || word.to_i)

    # The day it would start. The letter gives a year, not a day: years are counted from the commitment's own date
    def starts_on = folio.joined && (from_year ? folio.joined.advance(years: from_year - 1) : folio.joined)
  end

  def initialize(data) = @data = data

  def seen? = McpAreas.open?(@data.user, "side_letters") && Pundit.policy(@data.user, ::SideLetterObligation).index?

  # Terms about fees and equal treatment, not rejected and not over
  def terms
    @terms ||= seen? ? read : []
  end

  # Of the folios asked about
  def asked = terms.select { |term| @data.folios.key?(term.folio.id) }

  private

  def read
    own = ::SideLetterObligation.arel_table
    found = Pundit.policy_scope(@data.user, ::SideLetterObligation).joins(:side_letter).unscope(:order).order(:id)
                  .where(side_letters: { capital_commitment_id: @data.all_folios.keys }).where(own[:obligation_type].in(%w[fees mfn]).or(own[:mfn_relevant].eq(true)))
                  .where.not(review_status: "rejected")
    found.pluck(:id, :obligation_type, :title, :review_status, :status, :mfn_relevant, :mfn_review_status, "side_letters.capital_commitment_id", :description, :trigger_description)
         .reject { |row| OVER.include?(row[4]) }
         .map { |id, kind, title, review, status, mfn, mfn_review, commitment, *details| Term.new(id, kind, title.to_s.truncate(TITLE_LENGTH), review, status, mfn, mfn_review, @data.all_folios[commitment], details.compact_blank.join(" ")) }
  end
end
