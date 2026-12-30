class InvestmentOpportunitySender
  def self.send(investment_opportunity, params, _user)
    if params[:notification].present? && InvestmentOpportunity::NOTIFICATION_METHODS.include?(params[:notification])
      investment_opportunity.send(params[:notification])
    elsif params[:custom_notification_id].present?
      investment_opportunity.notify_contacts(email_method: params[:email_method], custom_notification_id: params[:custom_notification_id])
    else
      msg = "Invalid Notification for Investment Opportunity #{investment_opportunity.name}"
      Rails.logger.error(msg)
      raise StandardError, msg
    end
  end
end
