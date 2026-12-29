# frozen_string_literal: true

# Records on GitHub which commit is live, as the tag live/<site>, so a recovery deploys what users were
# on and not whatever main holds by then (aws:dr_recover). The old servers cannot be asked: they are gone.
# Never blocks a deploy. A drill or a recovery deploys to servers no user is on, so neither moves the tag.
namespace :live_release do
  desc "Point the tag live/<site> at the release just deployed"
  task :record do
    next puts("Live release: not recorded (DR deploy)") if smoke_tests_dr_deploy?

    tag = "live/#{fetch(:rails_env)}.#{fetch(:env_variant)}"
    sha = fetch(:current_revision).to_s
    recorded = sha.match?(/\A\h{40}\z/) && system("git", "push", "--quiet", "--no-verify", "origin", "+#{sha}:refs/tags/#{tag}")
    puts recorded ? "Live release: #{tag} is now #{sha[0, 10]}" : "⚠️  Live release: could not record #{sha.presence || 'an unknown commit'} as #{tag}"
  end
end

# Hooked in config/deploy.rb
