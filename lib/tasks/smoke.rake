# frozen_string_literal: true

# Read-only smoke tests against a live site (smoke/README.md):
#
#   bundle exec rake "smoke:run[production.in]"
#   bundle exec rake "smoke:run[production.us]"
#   bundle exec rake "smoke:run[development]"
#
# Run from a developer machine. Needs no database, SSH or Rails credentials, so no :environment.
namespace :smoke do
  desc "Read-only smoke tests against a live site: production.in, production.us or development"
  task :run, [:site] do |_t, args| # rubocop:disable Rails/RakeEnvironment
    require_relative "../../smoke/smoke_runner"

    site = args[:site].to_s
    abort "Usage: rake \"smoke:run[<site>]\", site = #{SmokeRunner::SITES.keys.join(' | ')}" unless SmokeRunner::SITES.key?(site)

    # The shell wins over .env.secrets (gitignored)
    key = SmokeRunner::SITES[site][:password_key]
    secrets = Rails.root.join(".env.secrets")
    password = ENV[key] || (Dotenv.parse(secrets)[key] if secrets.exist?)
    abort "Set #{key} in .env.secrets or the shell first." if password.to_s.empty?

    # A non-zero exit lets a deploy script or cron notice the failure
    abort "Smoke tests FAILED on #{site}" unless SmokeRunner.new(site, password: password).run
  end
end
