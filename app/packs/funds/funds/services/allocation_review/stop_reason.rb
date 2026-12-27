# frozen_string_literal: true

module AllocationReview
  # Why an allocation run stopped, in words. The engine's own message quotes the rule's text and every figure it used ("… Error in eval <rule>:
  # <error>. Variables used: …"), and an assistant never returns a rule's text: only what comes before it is passed on, with the cause in words.
  class StopReason
    # The engine's messages, what each means and what to do
    CAUSES = [
      [/divided by 0|divide-by-zero|ZeroDivision|\bNaN\b|Infinity/i, "it divided by zero", "Find the figure that was zero for that investor, and ask CapHive support to make the rule handle zero"],
      [/No Account Entry found/i, "an entry it reads was not there, often an opening figure missing for an investor who joined later", "Run or type the missing entry first"],
      [/No exchange rate|exchange rate.*(?:not found|missing)|nil\.rate/i, "there was no exchange rate", "Add the exchange rate, then run again"],
      [/Duplicate Account Entry|Duplicate entry|RecordNotUnique|already been taken/i, "two rules, or one rule twice, made the same entry", "Keep one of the two rules"],
      [/valuation/i, "a valuation was missing", "Add the valuation, then run again"],
      [/Refusing to evaluate|unsafe/i, "the rule uses something rules may not use", "Ask CapHive support to rewrite the rule"],
      [/for nil|nil can't be coerced|NilClass/i, "a figure or setting it reads was empty: the rule that makes it runs later, is off, or it was never typed", "See the findings on empty figures below"],
      [/undefined local variable|undefined method|uninitialized/i, "it names something that does not exist, usually a misspelt name", "Ask CapHive support to correct the rule"]
    ].freeze
    # From here on the message is the rule's text
    RULE_TEXT = /[\s:]*(?:AllocationBaseOperation:\s*)?(?:Error in eval|Refusing to evaluate)\b.*\z/m
    # The error itself, between the rule's text and the figures it used
    ERROR = /Error in eval .*: (.+?)\. Variables used:/m

    def initialize(status)
      @status = status.to_s
    end

    # @return [Array(String, String), nil] why, and what to do; nil when it is not one of the usual causes
    def cause
      # A word such as "valuation" in the rule's own text is not the cause, so only the error is read where it can be told apart
      said = @status[ERROR, 1] || @status
      CAUSES.find { |pattern, *| said.match?(pattern) }&.drop(1)
    end

    # @return [String] the message without the rule's text
    def words(limit)
      return @status.truncate(limit) unless @status.match?(RULE_TEXT)

      "#{@status.sub(RULE_TEXT, '').truncate(limit)}: #{cause&.first || 'the reason is not one of the usual ones, see the run'}"
    end
  end
end
