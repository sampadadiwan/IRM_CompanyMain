# frozen_string_literal: true

# Read-only smoke tests against a live site (smoke/README.md):
#
#   bundle exec rake "smoke:run[production.in]"
#   bundle exec rake "smoke:run[production.us]"
#   bundle exec rake "smoke:run[staging.in]"
#   bundle exec rake "smoke:run[development]"
#
# Run from a developer machine. Needs no database, SSH or Rails credentials, so no :environment.
namespace :smoke do
  desc "Read-only smoke tests against a live site: production.in, production.us, staging.in or development"
  task :run, [:site] do |_t, args| # rubocop:disable Rails/RakeEnvironment
    require_relative "../../smoke/smoke_runner"

    site = args[:site].to_s
    abort "Usage: rake \"smoke:run[<site>]\", site = #{SmokeRunner::SITES.keys.join(' | ')}" unless SmokeRunner::SITES.key?(site)

    begin
      email, password = SmokeRunner.login(site, Rails.root.join(".env.secrets"))
    rescue ArgumentError => e
      abort e.message
    end

    # SMOKE_UPLOAD_TO: "bucket (region)", also upload one document there (aws:dr_smoke with UPLOAD=true sets it)
    # SMOKE_VIA: a load balancer to test instead of the one DNS names (aws:dr_smoke sets it)
    # A non-zero exit lets a deploy script or cron notice the failure
    runner = SmokeRunner.new(site, email: email, password: password, via: ENV["SMOKE_VIA"].presence, upload_to: ENV["SMOKE_UPLOAD_TO"].presence)
    abort "Smoke tests FAILED on #{site}" unless runner.run
  end
end
