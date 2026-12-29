# Refreshes the list of AI models on every app server. Run by hand; not part of a deploy.
#
#   bundle exec cap production_in llm:refresh_models
#   MODELS=gemini-helium,gemini-4-neon bundle exec cap production_in llm:refresh_models   # models to check for
#
# Each server keeps its own list, in the ubuntu user's home folder (~/.cache/ruby_llm/models.json). Refreshing only
# one server leaves the other failing with "Unknown model", so the same job works or fails depending on which server
# picks it up (production IN, 2026-12-29: KYC document extraction with gemini-helium).
#
# Running apps read the list at boot, so restart them afterwards. The task prints the commands and does not restart
# anything itself, because the puma restart interrupts the site.
namespace :llm do
  desc "Refresh the AI model list on every app server and check the models we need are in it (MODELS=a,b)"
  task :refresh_models do
    # gemini-helium is the default for new agents and is not in the list bundled with the ruby_llm gem
    models = ENV.fetch("MODELS", "gemini-helium").split(",").map(&:strip).reject(&:empty?)
    # Names go into a shell command below
    bad_names = models.grep_v(%r{\A[\w./:-]+\z})
    raise "llm: not a model name: #{bad_names.join(', ')}" if bad_names.any?
    raise "llm: MODELS is empty, so there is nothing to check for" if models.empty?

    problems = []

    # One server at a time: each refresh also writes the shared ruby_llm_models table
    on roles(:app), in: :sequence do |host|
      within current_path do
        execute :rake, "irm:ruby_llm:refresh_models RAILS_ENV=#{fetch(:stage)}"
      end

      # --dry-run only prints commands, so there is no file to check
      next if fetch(:sshkit_backend) == SSHKit::Backend::Printer

      # Look in the file itself: it is what the apps on this server read when they start
      missing = models.reject { |model| test(%(grep -qF '"#{model}"' ~/.cache/ruby_llm/models.json)) }
      if missing.empty?
        info "llm: #{host} knows #{models.join(', ')}"
      else
        problems << "#{host} does not know #{missing.join(', ')}"
      end
    rescue StandardError => e
      # Any error, not only a failed command: a server that can't be reached raises a connection error. Carry on, so
      # one bad server does not stop the others being refreshed; reported below
      problems << "#{host} was not refreshed (#{e.message})"
    end

    raise "llm: model list not ready:\n  #{problems.join("\n  ")}" if problems.any?

    cap = "bundle exec cap #{fetch(:stage)}_#{fetch(:env_variant)}"
    puts "llm: done. Restart the apps to load the new list:"
    puts "  #{cap} sidekiq:ensure_clean_restart   # background jobs, e.g. document extraction"
    puts "  #{cap} puma:ensure_clean_restart      # web pages; interrupts the site briefly"
  end
end
