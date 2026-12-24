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
end
