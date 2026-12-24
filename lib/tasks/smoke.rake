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

    # The shell wins over .env.secrets (gitignored)
    secrets_file = Rails.root.join(".env.secrets")
    secrets = secrets_file.exist? ? Dotenv.parse(secrets_file) : {}
    keys = SmokeRunner.login_keys(site)
    email, password = keys.map { |key| ENV[key] || secrets[key] }

    # Name whichever is missing, never its value
    missing = keys.zip([email, password]).filter_map { |key, value| key if value.to_s.strip.empty? }
    abort "Set #{missing.join(' and ')} in .env.secrets or the shell first." if missing.any?

    # A non-zero exit lets a deploy script or cron notice the failure
    abort "Smoke tests FAILED on #{site}" unless SmokeRunner.new(site, email: email, password: password).run
  end
end
