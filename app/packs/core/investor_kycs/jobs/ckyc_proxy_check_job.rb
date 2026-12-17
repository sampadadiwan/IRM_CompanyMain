# Every 5 minutes (India): a fund's CKYC and direct KRA requests leave only through tinyproxy on the fund's own server,
# so if that is down both are down for the fund. Checks every server on a connection and emails CapHive operations
# after two failed checks in a row, once per outage, and once more when it is back.
# docs/operations/ckyc_direct_infra_setup.md
class CkycProxyCheckJob < ApplicationJob
  queue_as :low

  FAILURES_BEFORE_ALERT = 2
  # A server taken off every connection stops being checked; its state goes with it
  STATE_TTL = 1.day

  def perform
    # E9: one check per server, however many connections name it
    WithServerIp.clients_by_server.each do |server_ip, clients|
      check(server_ip, clients)
    rescue StandardError => e
      Rails.logger.error("ckyc_direct.proxy_check server=#{server_ip} could not be checked: #{e.class}: #{e.message}")
    end
  end

  private

  def check(server_ip, clients)
    failure = Ckyc::Cersai::ProxyCheck.failure(server_ip)
    key = "ckyc/proxy_check/#{server_ip}"
    state = Rails.cache.read(key) || { failures: 0, alerted: false }
    failure ? failed(key, state, server_ip, clients, failure) : passed(key, state, server_ip, clients)
  end

  def failed(key, state, server_ip, clients, failure)
    failures = state[:failures] + 1
    Rails.logger.warn("ckyc_direct.proxy_check server=#{server_ip} failed (#{failures} in a row): #{failure}")
    alert = !state[:alerted] && failures >= FAILURES_BEFORE_ALERT # E6, E7
    CkycOpsMailer.with(server_ip:, clients:, error: failure).proxy_down.deliver_later if alert
    Rails.cache.write(key, { failures:, alerted: state[:alerted] || alert }, expires_in: STATE_TTL)
  end

  def passed(key, state, server_ip, clients)
    CkycOpsMailer.with(server_ip:, clients:).proxy_recovered.deliver_later if state[:alerted] # E8
    Rails.cache.delete(key) if state[:failures].positive?
  end
end
