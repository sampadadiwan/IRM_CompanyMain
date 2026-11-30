# frozen_string_literal: true

# Notifies portco users when the fund manager rejects KPIs — either
# a partial reject (specific KPIs listed) or a Reject All with reason.
# Follows the same recipient logic as KpiReportNotifier (Kpi-tagged users,
# falling back to all portco users).
#
# @see openspec/changes/kpi-rejection-notification/design.md box ⑤
class KpiReportRejectionNotifier < BaseNotifier
  required_param :entity_id

  # Email-only: skip WhatsApp and push — no template exists for these channels.
  deliver_by :whats_app, class: "DeliveryMethods::WhatsApp" do |config|
    config.if = -> { false }
  end
  deliver_by :push, class: "DeliveryMethods::ExpoPush" do |config|
    config.if = -> { false }
  end

  # @return [Class] the mailer class that sends the rejection email
  def mailer_name(_notification = nil)
    KpiReportsMailer
  end

  # @return [Symbol] the mailer method to call
  def email_method(_notification = nil)
    :rejection_notification
  end

  # @param notification [Noticed::Notification] the notification being delivered
  # @return [Hash] data passed to the mailer method as params
  def email_data(notification)
    {
      notification_id: notification.id,
      user_id: notification.recipient_id,
      kpi_report_id: record.id,
      entity_id: params[:entity_id],
      investor_id: record.portfolio_company_id,
      rejected_kpis: params[:rejected_kpis],
      reason: params[:reason]
    }
  end

  notification_methods do
    # @return [String] in-app notification message
    def message
      "KPIs rejected for #{record.for_name}"
    end

    # @return [String] link to the KPI report
    def url
      kpi_report_path(id: record.id, sub_domain: record.entity.sub_domain)
    end
  end
end
