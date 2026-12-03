# Alerts to CapHive operations (SUPPORT_EMAIL_TO) about funds' hosted CKYC connections
# (openspec/changes/ckyc-2-0-digio, ① and Cross-cutting › Exception handling).
class CkycOpsMailer < ApplicationMailer
  # params: ckyc_connection_id, certificate ("encryption" | "signing" | "mtls")
  def certificate_expiring
    @connection = CkycConnection.find(params[:ckyc_connection_id])
    @certificate = params[:certificate].to_s
    @expires_on = @connection.certificate_expires_on(@certificate)
    subject = "CKYC #{@certificate} certificate for #{@connection.entity.name} expires " \
              "#{I18n.l(@expires_on, format: :email, locale: :en)}"
    mail(to: ENV.fetch("SUPPORT_EMAIL_TO", nil), subject:)
  end

  # X11: the fund's CKYC service refused CapHive's API login during a lookup or registration; the
  # connection was marked Failed, so CKYC is paused for the fund until it is fixed and re-tested
  def login_refused
    @connection = CkycConnection.find(params[:ckyc_connection_id])
    mail(to: ENV.fetch("SUPPORT_EMAIL_TO", nil), subject: "CKYC login refused for #{@connection.entity.name}")
  end
end
