# Sends an opportunity's notice to its investors' contacts, away from the web request: there can be hundreds
class OpportunityNoticeJob < ApplicationJob
  queue_as :default

  # @param notice [Hash] notification: or custom_notification_id: and email_method:, as InvestmentOpportunitySender
  def perform(investment_opportunity_id, notice)
    Chewy.strategy(:sidekiq) do
      InvestmentOpportunitySender.send(InvestmentOpportunity.find(investment_opportunity_id), notice.symbolize_keys, nil)
    end
  end
end
