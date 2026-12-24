# frozen_string_literal: true

# In a recovery region, email leaves through Amazon's email API of that region (lib/email_service.rb).
# In the live region, on laptops and in tests this changes nothing.
if EmailService.current.via == "api"
  require Rails.root.join("lib/ses_api_delivery")

  EmailService.apply!
  ActiveSupport.on_load(:action_mailer) do
    add_delivery_method :ses_api, SesApiDelivery, region: EmailService.current.region
    self.delivery_method = :ses_api
  end
end
