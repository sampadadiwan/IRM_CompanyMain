# Sends the fund's decision on the registry's possible duplicates (design ⑧, guide 6.7): CM with the
# chosen record's CKYC number ("This one"), or NM ("None of these - register as new"). Refused unless
# the submission is waiting for a decision (X21); a refusal from the service leaves it waiting (X22).
module Ckyc
  class DecideMatch
    Result = Data.define(:ok, :message) do
      def ok? = ok
    end

    NOT_WAITING = "This submission isn't waiting for a decision.".freeze

    def initialize(submission, user)
      @submission = submission
      @user = user
    end

    def call(decision, ckyc_number: nil)
      return Result.new(false, NOT_WAITING) unless @submission.awaiting_decision?
      return Result.new(false, "Choose one of the possible duplicates.") if decision == "CM" && !listed?(ckyc_number)
      return Result.new(false, "Unknown decision.") unless %w[CM NM].include?(decision)

      client = @submission.entity.ckyc_connection&.client || raise(Ckyc::NotUsable, Ckyc::NotUsable::MESSAGE)
      begin
        answer = client.decide(customer_ref: @submission.ckyc_identity.customer_ref, response: decision,
                               ckyc_number: (ckyc_number if decision == "CM"), remarks: remarks(decision))
      ensure
        @submission.log_calls!(client.calls)
      end
      return Result.new(false, "Registry said: #{answer['error_message'] || answer['message'] || 'the decision was not accepted'}") if client.refused_answer?(answer)

      @submission.decided!(decision:, user: @user, ckyc_number: (ckyc_number if decision == "CM"))
      Result.new(true, decision == "CM" ? "Decision sent: the investor is CKYC #{ckyc_number}." : "Decision sent: none of these. The registry continues with a new record.")
    rescue Ckyc::NotUsable
      Result.new(false, Ckyc::NotUsable::MESSAGE)
    rescue Ckyc::Client::Error => e
      Rails.logger.warn("CKYC decision failed for submission #{@submission.id}: #{e.message}")
      Result.new(false, Ckyc::Lookup::REGISTRY_DOWN_MESSAGE)
    end

    private

    def listed?(ckyc_number)
      ckyc_number.present? && @submission.match_records.any? { |m| m["ckyc_number"].to_s == ckyc_number.to_s }
    end

    def remarks(decision)
      "#{decision == 'CM' ? 'Confirmed match' : 'None of the matches'} - decided by #{@user&.full_name} in CapHive"
    end
  end
end
