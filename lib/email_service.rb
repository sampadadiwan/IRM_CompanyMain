# frozen_string_literal: true

require_relative "app_region"

# How this server sends email. The live region: SMTP, from .env, exactly as before. A recovery region
# whose email is ready: Amazon's email API in that region (SesApiDelivery), because Hyderabad has no
# SMTP server. Mailers are the same either way.
module EmailService
  # via: "smtp" or "api"
  Choice = Data.define(:via, :region, :configuration_set, :server_region)
  Grade = Data.define(:status, :detail)

  module_function

  # Decided once per process
  def current
    @current ||= choose
  end

  def choose(site: AppRegion.site)
    email = site&.entry&.fetch("email", nil)
    # The live region has no email entry: its settings are the ones in .env
    return Choice.new(via: "smtp", region: site&.home, configuration_set: nil, server_region: site&.server) unless email && email["ready"]

    Choice.new(via: "api", region: site.server, configuration_set: email.fetch("configuration_set"), server_region: site.server)
  end

  # ApplicationMailer names the configuration set from this setting, so bounces are reported to this
  # region's topic. Changes nothing when sending by SMTP.
  def apply!(choice = current, env: ENV)
    env["SES_CONFIGURATION_SET"] = choice.configuration_set if choice.via == "api"
  end

  # The SNS topics whose bounce reports to accept: the one in .env, and on a server those of this
  # environment's other regions. Theirs must be accepted BEFORE that region is ready, or its
  # subscription can never be confirmed.
  def bounce_topics(env: ENV, site: listed_site)
    listed = site ? site.regions.values.filter_map { |entry| entry.dig("email", "bounce_topic") } : []
    [env["SES_SNS_TOPIC_ARN"], *listed].reject { |topic| topic.to_s.empty? }
  end

  # The region list is fixed while the process runs; read it once, not on every request
  def listed_site
    return @listed_site if defined?(@listed_site)

    @listed_site = AppRegion.site
  end

  # dr:verify: does email leave from the region this server runs in?
  def grade(choice = current)
    return Grade.new(status: :ok, detail: "through #{choice.region || 'the server in .env'}") if choice.server_region.nil? || choice.region == choice.server_region

    Grade.new(status: :warn, detail: "this server is in #{choice.server_region} but sends through #{choice.region}: email stops if that " \
                                     "region is lost. Set up this region's email, then set its ready: true in config/regions.yml")
  end

  # aws:dr_readiness: can the recovery region send real email for every domain the live one can?
  # approved: Amazon's production access there. live/recovery: verified domains in each region.
  # tracking: the configuration set exists there; without it notification emails are refused, while a
  # plain test email still arrives.
  # Only a warning until regions.yml says the region is ready; after that a gap is a failure.
  def grade_readiness(approved:, live:, recovery:, tracking:, ready:)
    missing = live - recovery
    problems = []
    problems << "Amazon has not approved real email there (test mode)" unless approved
    problems << "not set up there: #{missing.join(', ')}" if missing.any?
    problems << "bounce tracking is not set up there" unless tracking
    problems << "not switched on (ready: false in config/regions.yml)" unless ready
    return Grade.new(status: :ok, detail: "#{recovery.size} domains, approved") if problems.empty?

    Grade.new(status: ready ? :fail : :warn, detail: problems.join("; "))
  end

  # The lines printed at the end of a readiness check or a drill: which of the live region's senders the
  # recovery region can use. Copying needs the live region, so a gap must be closed BEFORE an outage.
  # live/recovery: [name, verified?] pairs; live is nil when that region cannot be reached.
  def sender_report(live:, recovery:, region:)
    usable = recovery.select(&:last).map(&:first)
    usable_domains = usable.grep_v(/@/)
    return ["⚠️  EMAIL: the live region cannot be reached, so nothing can be compared. #{region} can send from: #{usable.join(', ').presence || 'nothing'}"] if live.nil?

    addresses, domains = live.select(&:last).map(&:first).partition { |name| name.include?("@") }
    not_copied = domains - usable_domains
    # A verified domain also covers its addresses and subdomains
    lost = addresses.reject { |address| usable.include?(address) || covered?(address.split("@").last, usable_domains) }
    [domain_line(domains, not_copied, region), address_line(lost, region)].compact
  end

  def covered?(domain, usable_domains) = usable_domains.any? { |name| domain == name || domain.end_with?(".#{name}") }

  def domain_line(domains, not_copied, region)
    return "✅ EMAIL: all #{domains.size} sending domains are copied to #{region}" if not_copied.empty?

    "⚠️  EMAIL: #{not_copied.size} of #{domains.size} sending domains are NOT copied to #{region}. Copy them now: it cannot be " \
      "relied on once the live region is down. Domains: #{not_copied.sort.join(', ')}"
  end

  # An address cannot be copied: its owner must click Amazon's link for each region. Domains only, not
  # the addresses: this text ends up in logs, and the addresses are people's.
  def address_line(lost, region)
    return if lost.empty?

    names = lost.map { |address| address.split("@").last }.tally.map { |domain, count| count > 1 ? "#{domain} (#{count})" : domain }
    "⚠️  EMAIL: #{lost.size} single email address(es) will NOT be able to send from #{region} after a recovery: only whole " \
      "domains are copied. Domains: #{names.sort.join(', ')}"
  end
end
