# frozen_string_literal: true

# Offers the read-only smoke tests (smoke/README.md) at the end of a deploy, and runs them on "y".
#
#   bundle exec cap production_in smoke_tests:offer   # ask now, without deploying
#
# They run on the deployer's machine against the public site, with the sign-in from .env.secrets.
# A failed run fails the cap command, but the release is already live by then: nothing is rolled back.
namespace :smoke_tests do
  # DR rebuilds and repairs all deploy with SKIP_MIGRATE=true (aws:setup_infra, dr_fix, dr_fix_db)
  def smoke_tests_dr_deploy?
    ENV["SKIP_MIGRATE"] == "true" || ENV["DR_DRILL"] == "true"
  end

  desc "Ask whether to run the read-only smoke tests against this site, and run them on y"
  task :offer do
    # The smoke test's name for this site, e.g. production.in
    site = "#{fetch(:rails_env)}.#{fetch(:env_variant)}"
    command = "bundle exec rake \"smoke:run[#{site}]\""

    # DR: the answer is always N, unasked. DNS still names the live site, so this would test the wrong
    # servers, and a prompt would stall the rebuild. A drill runs its own smoke test (aws:dr_smoke).
    if smoke_tests_dr_deploy?
      puts "Smoke tests: not run (DR deploy)."
      next
    end

    # No terminal (e.g. a CI deploy): nobody to ask, so N
    unless $stdin.tty?
      puts "Smoke tests: not run (no terminal to ask). Run them with: #{command}"
      next
    end

    print "\nRun the read-only smoke tests against #{site}? About a minute. [y/N] "
    $stdout.flush
    # Only an explicit yes runs them; Enter means N
    unless %w[y yes].include?($stdin.gets.to_s.strip.downcase)
      puts "Smoke tests: not run. Run them later with: #{command}"
      next
    end

    # Argument list, not a shell string, so the brackets need no quoting; output streams as it runs
    next if system("bundle", "exec", "rake", "smoke:run[#{site}]")

    raise "Smoke tests did not pass on #{site} (see above). The release IS live. Run them again with: #{command}"
  end
end

# Hooked in config/deploy.rb (after post_deploy:checklist), which loads after this file.
