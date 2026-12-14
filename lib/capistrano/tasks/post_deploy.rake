# frozen_string_literal: true

# Post-deploy steps checklist (post_deploy_steps/README.md, lib/post_deploy_steps.rb).
#
# After every deploy (deploy:finished) this prints the deployed release's steps that this environment has not yet
# answered, and makes the deployer answer each one: "done" or "skip <reason>". Answers are appended to
# shared/post_deploy_log.jsonl on the environment's primary server, so the record lives with the environment:
# another person deploying the next release sees what is still open. A skipped step is not asked again on deploys;
# list it with post_deploy:skipped and answer it later with post_deploy:checklist SKIPPED=1.
#
#   bundle exec cap production_in post_deploy:status                # list what is still open, ask nothing
#   bundle exec cap production_in post_deploy:checklist             # answer the open steps (runs after every deploy)
#   bundle exec cap production_in post_deploy:skipped               # the skipped steps: reason, who, when, instructions
#   ALL=1 bundle exec cap production_in post_deploy:skipped         # every step with its status (done/skipped/open)
#   SKIPPED=1 bundle exec cap production_in post_deploy:checklist   # ask the skipped steps again, to answer "done"
#
# Without a terminal (e.g. a CI deploy) the checklist prints the open steps and fails, so the deploy is reported as
# not finished; the release itself is already live.
require "shellwords"
require_relative "../../post_deploy_steps"

namespace :post_deploy do
  # production_in / production_us / staging_in, from the stage file's rails_env + env_variant
  # (stage files override :stage itself to :production / :staging)
  def post_deploy_env
    "#{fetch(:rails_env)}_#{fetch(:env_variant)}"
  end

  def post_deploy_log_path
    shared_path.join("post_deploy_log.jsonl")
  end

  # The deployed release's step files and this environment's log, read from the primary server
  # @return [Array(Hash, String, String)] files (name => text), log text, deployed revision
  def post_deploy_fetch
    files = {}
    log = +""
    revision = nil
    on roles(:primary) do
      dir = current_path.join("post_deploy_steps")
      if test("[ -d #{dir} ]")
        capture(:ls, "-1", dir).to_s.split("\n").each do |name|
          next unless name.end_with?(".md")

          # capture returns BINARY strings; the files are UTF-8 (step headings use "—")
          files[name] = PostDeploySteps.utf8(capture(:cat, dir.join(name)))
        end
      end
      log = PostDeploySteps.utf8(capture(:cat, post_deploy_log_path)) if test("[ -f #{post_deploy_log_path} ]")
      revision = capture(:cat, current_path.join("REVISION")).to_s.strip if test("[ -f #{current_path.join('REVISION')} ]")
    end
    [files, log, revision]
  end

  # An env flag such as ALL=1 / SKIPPED=1: set, and not "0" or "false"
  def post_deploy_flag?(name)
    value = ENV.fetch(name, "").strip.downcase
    !value.empty? && %w[0 false no].none?(value)
  end

  # Who is deploying: the local git name, falling back to the shell user
  def post_deploy_deployer
    name = `git config user.name 2>/dev/null`.strip
    name.empty? ? ENV.fetch("USER", "unknown") : name
  end

  desc "List this environment's post-deploy steps that are not answered yet"
  task :status do
    env = post_deploy_env
    files, log, = post_deploy_fetch
    steps = PostDeploySteps.pending(files, env, log)
    if steps.empty?
      puts "No open post-deploy steps for #{env}."
    else
      puts "Open post-deploy steps for #{env}:"
      steps.each { |step| puts "  - #{step.key}: #{step.title}" }
    end
    # Skipped steps are no longer asked on deploy, so point at where they are listed
    skipped = PostDeploySteps.skipped(files, env, log).size
    puts "#{skipped} skipped step(s): bundle exec cap #{env} post_deploy:skipped" if skipped.positive?
  end

  desc "List this environment's skipped post-deploy steps (ALL=1: every step with its status)"
  task :skipped do
    env = post_deploy_env
    files, log, = post_deploy_fetch
    # Read-only: prints the report, writes nothing to the log
    puts PostDeploySteps.report(files, env, log, all: post_deploy_flag?("ALL"))
  end

  desc "Answer each of this environment's open post-deploy steps (done / skip <reason>; SKIPPED=1: the skipped ones)"
  task :checklist do
    env = post_deploy_env
    files, log, revision = post_deploy_fetch
    # A malformed file must not hide a step: report it, and still ask the steps that did parse
    PostDeploySteps.lint(files).each { |error| warn "post_deploy_steps: #{error}" }
    # H7 — SKIPPED=1 asks the steps last answered "skip"; otherwise (every deploy) the never-answered ones
    only_skipped = post_deploy_flag?("SKIPPED")
    steps = only_skipped ? PostDeploySteps.skipped(files, env, log).map(&:first) : PostDeploySteps.pending(files, env, log)

    if steps.empty?
      puts only_skipped ? "Post-deploy steps: nothing skipped for #{env}." : "Post-deploy steps: nothing open for #{env}."
      next
    end

    # SKIPPED=1 is always run by hand; without a terminal there is nobody to type the answers
    raise "post_deploy:checklist SKIPPED=1 needs a terminal to answer the steps" if only_skipped && !$stdin.tty?

    # Nobody to answer (e.g. a CI deploy): list the steps and fail, so the deploy does not report a clean finish
    unless $stdin.tty?
      # The stage file is named after the environment (config/deploy/production_in.rb), so env is the cap stage
      raise PostDeploySteps.unanswered_message(steps, env, env)
    end

    puts
    puts only_skipped ? "#{steps.size} skipped post-deploy step(s) on #{env}. Answer \"done\" for those now done." : "#{steps.size} post-deploy step(s) to run on #{env}. Run each one now, then answer it."
    by = post_deploy_deployer
    ref = fetch(:branch)
    log_path = post_deploy_log_path
    counts = PostDeploySteps.ask_each(steps, env:, input: $stdin, output: $stdout) do |step, answer, reason|
      line = PostDeploySteps.log_line(step, env:, answer:, reason:, by:, ref:, revision:)
      # Appended one answer at a time, so stopping half-way keeps what was answered
      on(roles(:primary)) { execute "echo #{Shellwords.escape(line)} >> #{log_path}" }
    end
    puts
    puts "Post-deploy steps for #{env}: #{counts['done']} done, #{counts['skip']} skipped."
    # Skipped steps are not asked on the next deploy, so say where they can be found again
    puts "Skipped steps are not asked again on deploy. List them: bundle exec cap #{env} post_deploy:skipped" if counts["skip"].positive?
  end
end

# Hooked in config/deploy.rb (after deploy:ensure_permissions), which loads after this file.
