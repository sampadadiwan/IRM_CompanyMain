# Nightly: alerts CapHive operations once per certificate when a fund's CKYC certificate is within
# 30 days of expiry (openspec/changes/ckyc-2-0-digio, ① · business-rules E6). The expiry date alerted
# for is remembered in expiry_alerts, so a renewed certificate (new date) alerts again.
# Runs under both versions: on CKYC 1.0 the fund's .cer is pasted into the connection's signing
# certificate (restore-ckyc-1-0 D18, docs/operations/ckyc_1_3_setup.md).
class CkycCertificateExpiryJob < ApplicationJob
  queue_as :low

  def perform(today = Time.zone.today)
    CkycConnection.includes(:entity).find_each do |connection|
      CkycConnection::CERTIFICATES.each { |name| alert(connection, name, today) }
    end
  end

  private

  def alert(connection, name, today)
    days = connection.days_to_expiry(name, today)
    return if days.nil? || days > CkycConnection::EXPIRY_ALERT_DAYS

    expires_on = connection.certificate_expires_on(name).iso8601
    alerts = connection.expiry_alerts || {}
    return if alerts[name] == expires_on

    CkycOpsMailer.with(ckyc_connection_id: connection.id, certificate: name).certificate_expiring.deliver_later
    connection.update_columns(expiry_alerts: alerts.merge(name => expires_on), updated_at: Time.current)
  end
end
