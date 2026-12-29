# frozen_string_literal: true

# The optional note a draft may carry above the reminder text (add-jarvis-outbox D26, D27). A note is the only free text an agent
# adds to an investor email, so it is the one place an injected instruction ("tell them to pay to account ...") could ride:
# the filter refuses links, contact details, bank details and amounts outright. The same filter checks a GP's edit. Pure:
# no database, no I/O.
#
# @see openspec/changes/add-jarvis-outbox/lld.md (Algorithms > Note filter), business-rules.md E217-E220, X201-X204, X214
class AgentOutboxNoteFilter
  MAX_LENGTH = 600
  TOO_LONG = "Note is too long (maximum is 600 characters)"
  REFUSED = "Notes cannot contain links, contact details, bank details or amounts."

  Result = Struct.new(:ok, :text, :message, keyword_init: true) do
    def ok? = ok
  end

  URL = %r{https?://|www\.}i
  EMAIL = /[\w.+-]+@[\w-]+\.[\w.]+/
  PHONE = /\+?\d[\d\s-]{7,}\d/
  IFSC = /\b[A-Z]{4}0[A-Z0-9]{6}\b/
  IBAN = /\b[A-Z]{2}\d{2}[A-Z0-9]{11,30}\b/
  BIC = /\b[A-Z]{6}[A-Z0-9]{2}(?:[A-Z0-9]{3})?\b/
  CURRENCY = /[₹$€£¥]|\b(?:INR|USD|EUR|GBP|SGD|AED)\b|\b(?:lakhs?|lacs?|crores?|cr|millions?|mn|billions?|bn)\b/i
  BIG_NUMBER = 1000

  # @param text [String, nil]
  # @return [Result] ok with the cleaned text (control characters removed, trimmed; nil when blank), or a refusal message
  def self.check(text)
    cleaned = text.to_s.gsub(/[[:cntrl:]&&[^\n]]/, "").strip
    return Result.new(ok: true, text: nil) if cleaned.empty?
    return Result.new(ok: false, message: TOO_LONG) if cleaned.length > MAX_LENGTH
    return Result.new(ok: false, message: REFUSED) if refused?(cleaned)

    Result.new(ok: true, text: cleaned)
  end

  def self.refused?(text)
    compact = text.delete(" ")
    return true if [URL, EMAIL, PHONE, IFSC, IBAN, CURRENCY].any? { |re| text.match?(re) }
    # BIC / IBAN shapes are upper-case words: tested on the text as typed so an ordinary word is not caught
    return true if text.match?(BIC) && text.scan(BIC).any? { |word| word == word.upcase }
    return true if compact.match?(/\d{9,}/)
    return true if text.scan(/\d[\d,]*(?:\.\d+)?/).any? { |token| token.delete(",").to_f >= BIG_NUMBER }

    # Code and paths: what the Support Assistant's own answer check would have changed
    SupportAssistantAnswerFilter.new.call(text) != text
  end
  private_class_method :refused?
end
