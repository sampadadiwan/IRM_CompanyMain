# frozen_string_literal: true

# add-support-assistant (card ⑥ Code copy): builds the Support Assistant's copy of the code for a revision
# on this box, leaves out security and sign-in code, scans it for secrets and makes it current.
# Capistrano runs it on every app box after deploy:updated (config/deploy.rb); it never fails a deploy.
#
#   bundle exec rake support_assistant:build_code_copy                  # the checked-out REVISION
#   REV=<sha> GIT_DIR=<repo> bundle exec rake support_assistant:build_code_copy
#   bundle exec rake support_assistant:code_copy_status
namespace :support_assistant do
  desc "Build the Support Assistant's code copy for this release (REV=, GIT_DIR= optional)"
  task build_code_copy: :environment do
    # The release Capistrano just checked out writes its sha to REVISION; a dev box uses HEAD.
    revision_file = Rails.root.join("REVISION")
    rev = ENV["REV"].presence || (revision_file.exist? ? revision_file.read.strip : "HEAD")
    git_dir = ENV["GIT_DIR"].presence
    sha = SupportConsoleCodeArchive.git("rev-parse", rev, git_dir:).strip

    result = SupportAssistantCodeCopy.build!(sha, git_dir:)
    case result.status
    when :published, :unchanged
      puts "Support Assistant code copy #{sha.first(12)}: #{result.status} (#{SupportAssistantCodeCopy.base_dir})"
      # Review finding 7 — the generated list of scheduled jobs; 0 means the answers to "when does X run" will be empty
      if result.jobs
        puts "  scheduled_jobs.md: #{result.jobs} jobs listed"
        warn "WARNING: scheduled_jobs.md lists 0 jobs — the sidekiq initializer's registrations were not found. Check config/initializers/sidekiq.rb." if result.jobs.zero?
      end
    when :scan_failed
      # X25 — the files are named so the deployer can fix them; the values are never printed
      puts "Support Assistant code copy #{sha.first(12)} NOT published — secret found in:"
      result.findings.each { |finding| puts "  #{finding['path']}:#{finding['line']} (#{finding['kind']})" }
      puts "The previous copy (#{SupportAssistantCodeCopy.current_rev || 'none'}) stays in use."
    end
  end

  desc "Show which Support Assistant code copy is current and which are kept"
  task code_copy_status: :environment do
    base = SupportAssistantCodeCopy.base_dir
    puts "Folder:  #{base}"
    puts "Current: #{SupportAssistantCodeCopy.current_rev || '(none)'}"
    kept = base.exist? ? base.children.select { |dir| dir.directory? && !dir.symlink? }.map { |dir| dir.basename.to_s } : []
    puts "Kept:    #{kept.sort.join(', ').presence || '(none)'}"
  end
end
