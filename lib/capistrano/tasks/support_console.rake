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

  # Both halves of the database access in one command: the replica's security group, made from here with
  # the environment's own AWS keys, and the read-only login, made on an app server because the database
  # cannot be reached from a laptop. Dry run unless EXECUTE=1.
  desc 'Give the Support Console machine read-only access to the replica (EXECUTE=1 to apply)'
  task :provision_db_access do
    env_name = "#{fetch(:stage)}.#{fetch(:env_variant)}"
    apply = ENV['EXECUTE'].to_s != ''
    if apply && fetch(:stage).to_s == 'production'
      # Asked here: the server's own question has no terminal to ask in.
      print "This creates a read-only login on PRODUCTION's database and opens a path to its replica. Type production to continue: "
      abort 'Stopped. Nothing was changed.' unless $stdin.gets.to_s.strip == 'production'
    end

    replica_group = nil
    run_locally do
      # Whatever AWS keys this shell exports belong to some environment, not necessarily this one.
      output = capture("env -u AWS_ACCESS_KEY_ID -u AWS_SECRET_ACCESS_KEY -u AWS_SESSION_TOKEN RAILS_ENV=development " \
                       "#{'EXECUTE=1 ' if apply}bundle exec rake #{Shellwords.escape("support_console:replica_group[#{env_name}]")} 2>&1")
      puts output.lines.grep(/^\s+[·→]|^❌|^AWS account/)
      replica_group = output[/^DB_SG=(sg-\w+)/, 1]
    end

    on primary(:app) do
      rake = "#{SSHKit.config.command_map[:rake]} #{Shellwords.escape("support_console:provision_db_access[#{env_name}]")}"
      settings = ["RAILS_ENV=#{fetch(:rails_env)}", 'RAILS_MASTER_KEY=$(cat config/credentials/' + "#{fetch(:stage)}.key)",
                  ("DB_SG=#{replica_group || 'sg-not-created-yet'}" unless fetch(:stage).to_s == 'staging'), ('EXECUTE=1' if apply)]
      # `production` answers the server's question, asked and answered above.
      execute "cd #{current_path} && echo production | env #{settings.compact.join(' ')} #{rake}"
    end
  end
end

after 'deploy:finished', 'support_console:publish_code'
