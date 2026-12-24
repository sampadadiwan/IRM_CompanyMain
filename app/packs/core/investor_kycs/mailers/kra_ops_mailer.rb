# Alerts to CapHive operations (SUPPORT_EMAIL_TO) about funds' KRA connections (openspec/changes/archive/2026-12-24-kra-direct-cvl, ⑦).
class KraOpsMailer < ApplicationMailer
  WHAT_TO_CHECK = {
    "WEBERR-001" => "the username, POS code and password on the fund's connection, and whether the password has expired at CVL",
    "WEBERR-013" => "whether the fund's user at CVL is allowed to fetch KYC records",
    "WEBERR-015" => "whether the fund has used up its request limit at CVL",
    "WEBERR-023" => "the AES encryption key on the fund's connection",
    "WEBERR-026" => "the API key on the fund's connection",
    "WEBERR-029" => "that CapHive's IP is in the user's whitelisted IPs on CVL's site"
  }.freeze

  # CVL refused the fund's own login, keys, IP or privileges during a lookup. params: kra_connection_id, code.
  # Carries nothing about the investor, and none of CVL's text, which could. X7
  def setup_refused
    @connection = KraConnection.find(params[:kra_connection_id])
    @code = params[:code].presence
    @check = WHAT_TO_CHECK.fetch(@code, "the fund's login at CVL")
    @refused_on = Time.current.in_time_zone("Asia/Kolkata").to_date
    mail(to: ENV.fetch("SUPPORT_EMAIL_TO", nil), subject: "KRA account refused for #{@connection.entity.name}")
  end
end
