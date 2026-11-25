# The message after a Turbo-stream action on the integration screens. A stream response never shows
# flash.now, so the message is streamed into the layout's alert area (`user_alert`) with the app's own
# alerts partial — the convention used by deal investors and kanban (layouts/_alerts.html.erb).
module IntegrationStreamAlerts
  extend ActiveSupport::Concern

  private

  def alert_stream(message, level = :notice)
    return nil if message.blank?

    turbo_stream.update("user_alert", partial: "layouts/alerts", locals: { (level.to_sym == :alert ? :alert : :notice) => message })
  end

  # One or more streams, plus the message
  def render_streams(streams, message, level = :notice, status: :ok)
    render turbo_stream: (Array(streams) + [alert_stream(message, level)]).compact, status:
  end
end
