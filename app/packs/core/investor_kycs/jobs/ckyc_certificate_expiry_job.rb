# Nightly: alerts CapHive operations once per certificate when a fund's CKYC certificate is within
# 30 days of expiry (openspec/changes/archive/2026-12-24-ckyc-2-0-digio, ① · business-rules E6). The expiry date alerted
# for is remembered in expiry_alerts, so a renewed certificate (new date) alerts again.
# Runs under both versions: on CKYC 1.0 the fund's .cer is pasted into the connection's signing
# certificate (restore-ckyc-1-0 D18, docs/operations/ckyc_1_3_setup.md).
#
# CKYC 1.0 also depends on CERSAI's own certificate, which ships in config/ckyc: one email names every
# fund with a connection (openspec/changes/archive/2026-12-24-ckyc-direct-cersai-1-3, business-rules § 4).
class CkycCertificateExpiryJob < ApplicationJob
  queue_as :low

  def perform(today = Time.zone.today)
    CkycConnection.includes(:entity).find_each do |connection|
      CkycConnection::CERTIFICATES.each { |name| alert(connection, name, today) }
    end
    alert_cersai_certificates(today) unless Ckyc.v2?
  end

  private

  # After the funds' own alerts, so a bad file can't stop them (X31). Connections are grouped by the expiry date
  # of the certificate their environment uses: testbed and live are usually the same one.
  def alert_cersai_certificates(today)
    connections = CkycConnection.includes(:entity).order(:id).to_a
    expiry = connections.map(&:environment).uniq.index_with do |environment|
      Ckyc::Cersai::Registry.for(environment).certificate.not_after.in_time_zone.to_date
    end
    connections.group_by { |connection| expiry[connection.environment] }.each do |expires_on, group|
      alert_cersai(group, expires_on) if (expires_on - today).to_i <= CkycConnection::EXPIRY_ALERT_DAYS
    end
  rescue OpenSSL::X509::CertificateError, SystemCallError => e
    Rails.logger.error("CERSAI certificate in config/ckyc could not be read: #{e.class}: #{e.message}")
  end

  # H22 one email per expiry date; E35 not repeated; E36 a fund added later only gets the memo
  def alert_cersai(connections, expires_on)
    memo = expires_on.iso8601
    unmarked = connections.reject { |connection| connection.expiry_alerts.to_h["cersai"] == memo }
    CkycOpsMailer.with(ckyc_connection_ids: connections.map(&:id), expires_on: memo).cersai_certificate_expiring.deliver_later if unmarked.size == connections.size
    unmarked.each do |connection|
      connection.update_columns(expiry_alerts: connection.expiry_alerts.to_h.merge("cersai" => memo), updated_at: Time.current)
    end
  end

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
