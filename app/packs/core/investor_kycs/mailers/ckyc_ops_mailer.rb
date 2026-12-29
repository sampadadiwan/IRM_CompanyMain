# Alerts to CapHive operations (SUPPORT_EMAIL_TO) about funds' CKYC connections
# (openspec/changes/archive/2026-12-24-ckyc-2-0-digio, ① and Cross-cutting › Exception handling).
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

  # CERSAI refused the fund's set-up during a CKYC 1.0 lookup (openspec/changes/archive/2026-12-24-ckyc-direct-cersai-1-3, D9).
  # params: ckyc_connection_id, step, kind, registry_text. Carries nothing about the investor.
  def setup_refused
    @connection = CkycConnection.find(params[:ckyc_connection_id])
    @step = params[:step].to_s
    @kind = params[:kind].to_s
    @registry_text = params[:registry_text].to_s
    @refused_on = Ckyc::Cersai::Registry.today
    mail(to: ENV.fetch("SUPPORT_EMAIL_TO", nil), subject: "CKYC setup refused for #{@connection.entity.name}")
  end

  # CERSAI's own certificate (config/ckyc/cersai_*.cer) expires within 30 days. params: ckyc_connection_ids, expires_on
  def cersai_certificate_expiring
    @funds = CkycConnection.includes(:entity).where(id: params[:ckyc_connection_ids]).map { |c| c.entity.name }.uniq.sort
    @expires_on = Date.iso8601(params[:expires_on])
    mail(to: ENV.fetch("SUPPORT_EMAIL_TO", nil),
         subject: "CERSAI certificate for CKYC lookups expires #{I18n.l(@expires_on, format: :email, locale: :en)}")
  end

  # CERSAI can't be reached through a fund's server (CkycProxyCheckJob; X10). params: server_ip, clients, error
  def proxy_down
    @server_ip = params[:server_ip]
    @clients = params[:clients].sort.to_sentence
    @error = params[:error].to_s
    mail(to: ENV.fetch("SUPPORT_EMAIL_TO", nil), subject: "CKYC and KRA are unreachable for #{@clients}")
  end

  # params: server_ip, clients
  def proxy_recovered
    @server_ip = params[:server_ip]
    @clients = params[:clients].sort.to_sentence
    mail(to: ENV.fetch("SUPPORT_EMAIL_TO", nil), subject: "CKYC and KRA are reachable again for #{@clients}")
  end

  # X11: the fund's CKYC service refused CapHive's API login during a lookup or registration; the
  # connection was marked Failed, so CKYC is paused for the fund until it is fixed and re-tested
  def login_refused
    @connection = CkycConnection.find(params[:ckyc_connection_id])
    mail(to: ENV.fetch("SUPPORT_EMAIL_TO", nil), subject: "CKYC login refused for #{@connection.entity.name}")
  end
end
