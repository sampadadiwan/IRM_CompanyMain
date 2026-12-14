# Tells a firm's company admins, once per transition, that a connection needs reconnecting or has
# been failing for 24 hours (design Part 4 › Notifications; ZohoSignConnectionNotifier pattern).
# Worked examples E6, E7, X2.
class IntegrationConnectionNotifier < BaseNotifier
  required_param :entity_id
  required_param :kind

  # plaid-bank-feed E20, E22 — consent_expiring, deposit_withdrawn
  KINDS = %w[needs_reconnect sync_failing new_items accounts_gone consent_expiring deposit_withdrawn].freeze

  def mailer_name(_notification = nil)
    IntegrationMailer
  end

  def email_method(_notification = nil)
    { "sync_failing" => :sync_failing, "new_items" => :new_items, "accounts_gone" => :accounts_gone,
      "consent_expiring" => :consent_expiring, "deposit_withdrawn" => :deposit_withdrawn }.fetch(params[:kind].to_s, :needs_reconnect)
  end

  def email_data(notification)
    {
      notification_id: notification.id,
      user_id: notification.recipient_id,
      entity_id: params[:entity_id],
      integration_connection_id: record.id,
      count: params[:count],
      payment_id: params[:payment_id],
      expires_on: params[:expires_on]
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
      # plaid-bank-feed E20 — the bank's consent to Plaid ends soon
      when "consent_expiring"
        on = params[:expires_on].present? ? I18n.l(Date.parse(params[:expires_on].to_s), format: :email, locale: :en) : "soon"
        "Reconnect #{record.name} before #{on} to keep #{record.owner.try(:name)}'s bank feed running"
      # plaid-bank-feed E22 — the bank withdrew a deposit already recorded as a payment
      when "deposit_withdrawn"
        "#{record.settings_hash['institution_name'].presence || 'The bank'} withdrew a deposit already recorded as payment ##{params[:payment_id]} — check it"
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
