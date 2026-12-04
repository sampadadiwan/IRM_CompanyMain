require "shellwords"

# Publishes the deployed revision for the Support Console machine (openspec/changes/archive/2026-10-22-support-console,
# design card ⑤ "Code on the machine"): the code Claude reads and the relay/tools bundle, so the
# machine runs what the environment runs. The machine's sync timer picks it up within 5 minutes.
#
# Runs on the deployer's machine (it has git and npm) after every successful deploy and never fails
# a deploy. An environment with no Support Console bucket is skipped by the task itself, so there is
# nothing to enable per stage.
namespace :support_console do
  desc 'Publish the deployed revision to the Support Console machine (non-fatal)'
  task :publish_code do
    env_name = "#{fetch(:stage)}.#{fetch(:env_variant)}" # staging + in -> staging.in
    revision = fetch(:current_revision).to_s
    raise 'no current_revision' if revision.empty?

    run_locally do
      # One raw string, not `execute :bundle, ...`: capistrano-rvm prefixes every mapped
      # bundle/rake command with `~/.rvm/bin/rvm default do`, and SSHKit's command map is
      # global, so it hits run_locally too and fails on a deployer machine without RVM
      # (e.g. mise). SSHKit leaves a command containing whitespace unmapped — and also
      # ignores `with` for it, so the env vars are written inline.
      task_arg = Shellwords.escape("support_console:publish_code[#{env_name}]") # [..] is a sh glob
      # RAILS_ENV too: a deployer's shell may have it set to staging, which cannot boot on a laptop. The
      # publish would fail quietly, and the console refuses hidden questions until the machine is updated.
      execute "RAILS_ENV=development REV=#{Shellwords.escape(revision)} EXECUTE=1 bundle exec rake #{task_arg}"
    end
  rescue StandardError => e
    puts "  Support Console publish FAILED (deploy unaffected): #{e.message}"
  end
end

after 'deploy:finished', 'support_console:publish_code'
