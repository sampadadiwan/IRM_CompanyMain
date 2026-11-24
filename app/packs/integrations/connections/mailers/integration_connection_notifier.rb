# Tells a firm's company admins, once per transition, that a connection needs reconnecting or has
# been failing for 24 hours (design Part 4 › Notifications; ZohoSignConnectionNotifier pattern).
# Worked examples E6, E7, X2.
class IntegrationConnectionNotifier < BaseNotifier
  required_param :entity_id
  required_param :kind

  KINDS = %w[needs_reconnect sync_failing new_items accounts_gone].freeze

  def mailer_name(_notification = nil)
    IntegrationMailer
  end

  def email_method(_notification = nil)
    { "sync_failing" => :sync_failing, "new_items" => :new_items, "accounts_gone" => :accounts_gone }.fetch(params[:kind].to_s, :needs_reconnect)
  end

  def email_data(notification)
    {
      notification_id: notification.id,
      user_id: notification.recipient_id,
      entity_id: params[:entity_id],
      integration_connection_id: record.id,
      count: params[:count]
    }.compact
  end

  notification_methods do
    def message
      firm = record.entity.name
      system = record.provider_label
      case params[:kind]
      when "accounts_gone"
        count = params[:count].to_i
        word = record.connector.account_word
        "#{count} matched #{system} #{count == 1 ? "#{word} was" : "#{word.pluralize} were"} deleted or merged: match #{count == 1 ? 'it' : 'them'} again"
      when "new_items"
        count = params[:count].to_i
        "#{count} won #{record.deal_word.pluralize(count)} to review in #{system}"
      when "sync_failing"
        since = record.first_failed_at ? I18n.l(record.first_failed_at.to_date, format: :email, locale: :en) : "recently"
        "#{firm}'s #{system} connection has been failing since #{since}"
      else
        "#{firm}'s #{system} connection needs to be reconnected"
      end
    end

    def custom_notification
      nil
    end

    def url
      Rails.application.routes.url_helpers.integration_connection_path(record, sub_domain: record.entity.safe_sub_domain)
    end
  end
end
