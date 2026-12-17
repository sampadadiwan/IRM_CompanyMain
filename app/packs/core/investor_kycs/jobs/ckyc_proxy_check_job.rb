# Every 5 minutes (India): CKYC 1.0 lookups reach CERSAI only through tinyproxy on the CKYC host, so if that is down
# CKYC is down for every fund. Emails CapHive operations after two failed checks in a row, once per outage, and once
# more when it is back. docs/operations/ckyc_1_3_setup.md
class CkycProxyCheckJob < ApplicationJob
  queue_as :low

  FAILURES_BEFORE_ALERT = 2
  STATE_KEY = "ckyc/proxy_check".freeze

  def perform
    return unless Ckyc::Cersai::ProxyCheck.configured?

    failure = Ckyc::Cersai::ProxyCheck.failure
    state = Rails.cache.read(STATE_KEY) || { failures: 0, alerted: false }
    failure ? failed(state, failure) : passed(state)
  end

  private

  def failed(state, failure)
    failures = state[:failures] + 1
    Rails.logger.warn("ckyc_direct.proxy_check failed (#{failures} in a row): #{failure}")
    alert = !state[:alerted] && failures >= FAILURES_BEFORE_ALERT
    CkycOpsMailer.with(error: failure).proxy_down.deliver_later if alert
    Rails.cache.write(STATE_KEY, { failures:, alerted: state[:alerted] || alert })
  end

  def passed(state)
    CkycOpsMailer.proxy_recovered.deliver_later if state[:alerted]
    Rails.cache.delete(STATE_KEY) if state[:failures].positive?
  end
end
