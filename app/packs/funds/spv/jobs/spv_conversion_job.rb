# Runs a confirmed "IO to SPV" and tells the user who confirmed it (design ⑤). Safe to run twice: only a
# pending conversion is acted on. No investor is told anything (E15).
class SpvConversionJob < ApplicationJob
  queue_as :default
  discard_on ActiveRecord::RecordNotFound

  def perform(spv_conversion_id)
    Chewy.strategy(:sidekiq) do
      conversion = SpvConversion.find(spv_conversion_id)
      next unless conversion.pending?

      begin
        created = SpvConversionRun.call(conversion)
      rescue StandardError
        # Unexpected: recorded as failed and reported by the run; the user is told here, as for a refusal
        send_notification("SPV was not created: #{SpvConversionRun::GENERIC_FAILURE}", conversion.user_id, "danger")
        raise
      end

      if created
        send_notification("#{conversion.fund_name} was created with #{conversion.spv_conversion_lines.count} commitments.", conversion.user_id)
      elsif conversion.reload.failed?
        send_notification("SPV was not created: #{conversion.error_message}", conversion.user_id, "danger")
      end
    end
  end
end
