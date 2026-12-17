# frozen_string_literal: true

require "fileutils"

# The Support Assistant's copy of the application code: built on each app box at deploy, read by the
# code tools (search_code, read_code, find_definition, list_code_dir), never the live app.
#
#   <base>/<rev>/          one built copy per revision (security and sign-in code left out)
#   <base>/<rev>/symbols.json
#   <base>/<rev>.secret_names.json   S-4 — the setting names the answer check removes; beside the copy, never inside it
#   <base>/current  →  <rev>   swapped atomically after a clean secret scan
#
# Built from git (deploy: `git archive` of the revision from Capistrano's repo) or from a folder
# (tests: test/fixtures/support_assistant_code). Three revisions are kept.
#
# @see openspec/changes/add-support-assistant/design.md (card ⑥ Code copy)
module SupportAssistantCodeCopy
  KEEP = 3
  CURRENT = "current"
  LOCK = ".build.lock"
  # S-3 — jobs that run the servers or watch security, not the product; left out of the generated jobs list. Review
  # finding 7: also the trust check, the security event trail, the canary, the S3 check and the Support Console's own.
  OPS_JOBS = /reboot|binlog|backup|disk|replica|replication|data_?box|restore|CrossSiteTrust|SecurityEvent|SidekiqCanary|Canary|S3Check|SupportConsole/i
  SIDEKIQ_INITIALIZER = "config/initializers/sidekiq.rb"
  SCHEDULE_FILE = "config/support_assistant/scheduled_jobs.md"
  WEEKDAYS = %w[Sunday Monday Tuesday Wednesday Thursday Friday Saturday].freeze
  REV_PATTERN = /\A[0-9A-Za-z_-]{1,64}\z/

  # @!attribute status [Symbol] :published, :unchanged or :scan_failed
  # `jobs` is how many scheduled jobs scheduled_jobs.md lists (nil when the copy was already built)
  Result = Data.define(:rev, :status, :findings, :jobs) do
    def initialize(rev:, status:, findings:, jobs: nil) = super
  end

  module_function

  # Where the copies live: SUPPORT_ASSISTANT_CODE_DIR, else Capistrano's shared folder next to the
  # release, else tmp/ (development, test).
  #
  # @return [Pathname]
  def base_dir
    return Pathname.new(ENV.fetch("SUPPORT_ASSISTANT_CODE_DIR")) if ENV["SUPPORT_ASSISTANT_CODE_DIR"].present?

    shared = Rails.root.join("../../shared")
    shared.directory? && !Rails.env.local? ? shared.join("support_assistant_code") : Rails.root.join("tmp/support_assistant_code")
  end

  # E3, E12 — the revision `current` points at, read once per turn; nil when there is no copy.
  #
  # @return [String, nil]
  def current_rev(base: base_dir)
    link = Pathname.new(base).join(CURRENT)
    return nil unless link.symlink? && link.exist?

    File.basename(File.readlink(link))
  end

  # @param rev [String]
  # @return [Pathname, nil] the copy's folder, or nil for an unknown or malformed revision
  def root(rev, base: base_dir)
    return nil unless rev.to_s.match?(REV_PATTERN)

    dir = Pathname.new(base).join(rev.to_s)
    dir.directory? ? dir : nil
  end

  # Builds the copy for a revision and makes it current (H13), unless it already exists (E21) or the
  # secret scan finds something (X25: the old copy stays and super users are alerted).
  #
  # @param rev [String] the revision name (a git sha at deploy; a fixture name in tests)
  # @param source [String, nil] a folder to copy instead of git (tests)
  # @param git_dir [String, nil] the repository to archive from (deploy boxes)
  # @param base [Pathname, String]
  # @return [Result]
  def build!(rev, source: nil, git_dir: nil, base: base_dir)
    raise ArgumentError, "bad revision #{rev.inspect}" unless rev.to_s.match?(REV_PATTERN)

    base = Pathname.new(base)
    FileUtils.mkdir_p(base)
    # One build per box at a time (two deploys overlapping)
    File.open(base.join(LOCK), File::RDWR | File::CREAT) do |lock|
      lock.flock(File::LOCK_EX)
      build_locked(rev.to_s, source:, git_dir:, base:)
    end
  end

  def build_locked(rev, source:, git_dir:, base:)
    target = base.join(rev)
    # E21 — the same revision again: nothing to do, but make sure it is the current one
    if target.directory?
      swap_current(base, rev)
      return Result.new(rev:, status: :unchanged, findings: [])
    end

    staging = base.join("#{rev}.tmp")
    FileUtils.rm_rf(staging)
    # S-4 — the setting names are read from everything the revision holds, files left out of the copy included
    # (a name in config/puma.rb is as much not-to-be-shown as one in app/)
    secret_names = source ? SupportAssistantSecretNames.from_folder(source) : SupportAssistantSecretNames.from_git(rev, git_dir:)
    # Review finding 7 — read the initializer BEFORE the copy is filled: the copy drops it (INFRA_EXCLUDED)
    initializer = sidekiq_initializer(rev, source:, git_dir:)
    fill(staging, rev, source:, git_dir:)
    # S-3 — config/schedule.rb and the sidekiq initializer are not in the copy; this is what it holds instead
    job_count = write_scheduled_jobs(staging, initializer)
    # X21 — no link may lead out of the copy
    remove_symlinks(staging)
    SupportAssistantSymbolIndex.write(staging)

    # X25 — a secret stops the copy; the previous one stays current
    findings = SupportAssistantSecretScan.scan(staging)
    if findings.any?
      FileUtils.rm_rf(staging)
      alert_scan_failed(rev, findings)
      return Result.new(rev:, status: :scan_failed, findings:)
    end

    File.rename(staging, target)
    SupportAssistantSecretNames.write(rev, secret_names, base:)
    swap_current(base, rev)
    prune(base)
    Result.new(rev:, status: :published, findings: [], jobs: job_count)
  end

  # Fills the staging folder from git or a folder, then drops security and sign-in code (X26).
  def fill(staging, rev, source:, git_dir:)
    if source
      FileUtils.mkdir_p(staging)
      FileUtils.cp_r(File.join(source.to_s, "."), staging)
      SupportConsoleCodeArchive.remove_excluded(staging, variant: :support_assistant)
    else
      SupportConsoleCodeArchive.extract(rev, staging, variant: :support_assistant, git_dir:)
    end
  end

  def remove_symlinks(dir)
    Dir.glob(File.join(dir.to_s, "**/*"), File::FNM_DOTMATCH).each { |path| File.delete(path) if File.symlink?(path) }
  end

  # Atomic: a new link is made beside `current` and renamed over it, so a turn never sees no link.
  def swap_current(base, rev)
    tmp_link = base.join("#{CURRENT}.#{Process.pid}")
    FileUtils.rm_f(tmp_link)
    File.symlink(rev, tmp_link)
    File.rename(tmp_link, base.join(CURRENT))
  end

  # E20 — keeps the KEEP newest copies (by build time), never the current one.
  def prune(base)
    current = current_rev(base:)
    copies = base.children.select { |dir| dir.directory? && !dir.symlink? && !dir.basename.to_s.end_with?(".tmp") }
    old = copies.sort_by(&:mtime).reverse.drop(KEEP)
    old.reject { |dir| dir.basename.to_s == current }.each { |dir| FileUtils.rm_rf(dir) }
    # S-4 — a manifest goes with its copy
    SupportAssistantSecretNames.prune(base, base.children.select(&:directory?).map { |dir| dir.basename.to_s })
  end

  # S-3, D-S3 — config/support_assistant/scheduled_jobs.md: each business job and when it runs, job name and timing
  # only (no command, path or ops job, OPS_JOBS). Review finding 7: generated from THIS revision's
  # config/initializers/sidekiq.rb, not from Sidekiq::Cron::Job.all — at deploy:updated Redis still holds the previous
  # release's jobs. No Redis is read or written. A build that finds no jobs writes a note and logs an error; the rake
  # task prints the count and warns when it is 0.
  #
  # @param staging [Pathname] the copy being built
  # @param initializer [String, nil] the revision's config/initializers/sidekiq.rb (sidekiq_initializer)
  # @return [Integer] jobs listed
  def write_scheduled_jobs(staging, initializer = nil)
    jobs = scheduled_jobs(text: initializer)
    path = staging.join(SCHEDULE_FILE)
    FileUtils.mkdir_p(path.dirname)
    lines = ["# Scheduled jobs", "", "When CapHive's background jobs run (job and timing only). Times are in #{schedule_zone}.", ""]
    lines += jobs.empty? ? ["The schedule is not available in this build."] : jobs.map { |name, timing| "- #{name} — #{timing}" }
    File.write(path, "#{lines.join("\n")}\n")
    Rails.logger.error("[SupportAssistantCodeCopy] scheduled_jobs.md lists 0 jobs: the sidekiq initializer registered none") if jobs.empty?
    jobs.size
  end

  # @param text [String, nil] the initializer's source to replay (the revision's own; the checked-out one by default)
  # @return [Array<Array(String, String)>] job name and plain timing, sorted by name
  def scheduled_jobs(text: Rails.root.join(SIDEKIQ_INITIALIZER).read)
    registered_jobs(text.to_s).reject { |job| job.name.to_s.match?(OPS_JOBS) || job.klass.to_s.match?(OPS_JOBS) }
                              .map { |job| [job.name.to_s, describe_cron(job.cron.to_s)] }.uniq.sort
  # Round-2 finding 4 — ScriptError too (a SyntaxError or NotImplementedError from the replayed text is not a
  # StandardError): the copy is still built, with the "not available" file
  rescue StandardError, ScriptError => e
    Rails.logger.error("[SupportAssistantCodeCopy] scheduled jobs not listed: #{e.class}: #{e.message}")
    []
  end

  # Round-2 finding 4 — the replay evaluates the revision's own text, so it must never reach the real Sidekiq or Redis:
  # code naming a global constant (::Sidekiq, ::Redis), Object, Kernel or Redis is not replayed at all
  UNSAFE_REPLAY = /(?<![\w)\]])::[A-Z]|\b(?:Object|Kernel|BasicObject|Redis)\b/

  ScheduledJob = Struct.new(:name, :cron, :klass)

  # @return [String, nil] the revision's own sidekiq initializer: from the folder in tests, from git at deploy
  def sidekiq_initializer(rev, source:, git_dir:)
    return File.read(File.join(source.to_s, SIDEKIQ_INITIALIZER)) if source && File.file?(File.join(source.to_s, SIDEKIQ_INITIALIZER))

    source ? nil : SupportConsoleCodeArchive.git("show", "#{rev}:#{SIDEKIQ_INITIALIZER}", git_dir:)
  rescue StandardError => e
    Rails.logger.error("[SupportAssistantCodeCopy] #{SIDEKIQ_INITIALIZER} not read at #{rev}: #{e.message.truncate(200)}")
    nil
  end

  # Replays the initializer's Sidekiq.configure_server block against stubs. The stubs live in a throwaway module the
  # code is evaluated inside, so its `Sidekiq`, `Rails` and `DrillStack` are the stubs and nothing global changes. The
  # environment is "production, not a drill copy": the jobs production registers. AWS_REGION and the other ENV reads
  # are the box's own, so the list is this region's.
  #
  # @param text [String] the initializer's source
  # @return [Array<ScheduledJob>]
  def registered_jobs(text)
    # Only the first Sidekiq.configure_server block holds registrations
    block = text[/^Sidekiq\.configure_server do \|config\|.*?^end\s*$/m]
    return [] unless block

    # Round-2 finding 4 — refuse text that names the real Sidekiq/Redis or any other global constant
    if block.match?(UNSAFE_REPLAY)
      Rails.logger.error("[SupportAssistantCodeCopy] sidekiq initializer not replayed: it names a global constant (::X, Object, Kernel, Redis)")
      return []
    end

    created = []
    stubs = Module.new
    cron_job = Class.new
    cron_job.define_singleton_method(:create) { |name:, cron:, class: nil, **_rest| created << ScheduledJob.new(name, cron, binding.local_variable_get(:class)) }
    cron_job.define_singleton_method(:destroy) { |*| nil }
    sidekiq = Module.new
    sidekiq.const_set(:Cron, Module.new.tap { |cron| cron.const_set(:Job, cron_job) })
    configuration = Class.new do
      # Round-2 finding 4 — only `capsule` runs its block (it registers nothing); every other block is ignored, so a
      # block the initializer passes to anything else is never executed by the replay
      def method_missing(name, *, **, &block) = name == :capsule && block ? yield(self) : nil
      def respond_to_missing?(*) = true
    end.new
    sidekiq.define_singleton_method(:configure_server) { |&body| body.call(configuration) }
    environment = Struct.new(:production) do
      def local? = false
      def production? = true
      def staging? = false
    end.new
    stubs.const_set(:Sidekiq, sidekiq)
    stubs.const_set(:Rails, Module.new.tap { |rails| rails.define_singleton_method(:env) { environment } })
    stubs.const_set(:DrillStack, Module.new.tap { |drill| drill.define_singleton_method(:register_timed_jobs?) { true } })
    stubs.module_eval(block, SIDEKIQ_INITIALIZER)
    created
  end

  # @return [String] the zone times are shown in: India boxes in Asia/Kolkata, any other region in UTC
  def schedule_zone
    ENV.fetch("AWS_REGION", "").start_with?("ap-south") ? "Asia/Kolkata" : "UTC"
  end

  # S-3 — "every day at 20:45", "every 15 minutes", "every Friday at 17:00", from a cron or "every 10 minutes".
  # Anything it cannot say plainly is given as its cron fields, which hold timing only.
  #
  # @param cron [String]
  # @return [String]
  def describe_cron(cron)
    parsed = Fugit.parse(cron)
    return "every #{parsed.to_plain_s}" if parsed.is_a?(Fugit::Duration)
    return cron unless parsed.is_a?(Fugit::Cron)

    minutes = parsed.minutes
    hours = parsed.hours
    # Fugit gives nil for a "*" field
    return "every minute" if minutes.nil? && hours.nil?
    return cron if minutes.nil?

    return "every #{minutes[1] - minutes[0]} minutes" if hours.nil? && minutes.size > 1 && minutes.first.zero? && minutes.each_cons(2).map { |a, b| b - a }.uniq.size == 1
    return "every hour at minute #{minutes.first}" if hours.nil? && minutes.size == 1 && parsed.weekdays.nil? && parsed.monthdays.nil?
    return cron unless hours&.size == 1 && minutes.size == 1

    time, day_shift = local_time(hours.first, minutes.first)
    return "every day at #{time}" if parsed.weekdays.nil? && parsed.monthdays.nil? && parsed.months.nil?
    return "#{weekday_names(parsed.weekdays, day_shift)} at #{time}" if parsed.monthdays.nil? && parsed.months.nil? && parsed.weekdays

    # A date-based job (FundSnapshotJob): the cron fields say it exactly
    "cron #{cron} (UTC)"
  end

  # @return [Array(String, Integer)] HH:MM in the schedule zone from a UTC hour and minute, and how many days the
  #   zone is ahead of (+1) or behind (-1) UTC at that time (a weekday job moves with it)
  def local_time(hour, minute)
    utc = Time.utc(2026, 1, 15, hour, minute)
    local = utc.in_time_zone(ActiveSupport::TimeZone[schedule_zone])
    [local.strftime("%H:%M"), local.to_date - utc.to_date]
  end

  # @param weekdays [Array<Array(Integer, nil)>] Fugit's [[1, nil]] / [[1, nil], [2, nil]], in UTC
  # @param day_shift [Integer] from local_time
  # @return [String] "every Monday", "Monday to Friday"
  def weekday_names(weekdays, day_shift)
    days = weekdays.map { |day, _nth| (day + day_shift.to_i) % 7 }.uniq.sort
    consecutive = days.each_cons(2).all? { |a, b| b == a + 1 }
    return "every #{WEEKDAYS[days.first]}" if days.one?

    consecutive ? "#{WEEKDAYS[days.first]} to #{WEEKDAYS[days.last]}" : days.map { |day| WEEKDAYS[day] }.join(", ")
  end

  # X25 — CapHive super users are told which files held what (never the value).
  def alert_scan_failed(rev, findings)
    Rails.logger.error("[SupportAssistantCodeCopy] #{rev} not published: #{findings.map { |f| "#{f['path']}:#{f['line']} (#{f['kind']})" }.join(', ')}")
    files = findings.pluck("path").uniq.first(5).join(", ")
    SupportAssistantRead.record_build_alert!(rev, "secret found in #{files}")
  end
end
