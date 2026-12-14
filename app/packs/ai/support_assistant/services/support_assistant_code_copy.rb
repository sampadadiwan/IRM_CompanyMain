# frozen_string_literal: true

require "fileutils"

# The Support Assistant's copy of the application code: built on each app box at deploy, read by the
# code tools (search_code, read_code, find_definition, list_code_dir), never the live app.
#
#   <base>/<rev>/          one built copy per revision (security and sign-in code left out)
#   <base>/<rev>/symbols.json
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
  REV_PATTERN = /\A[0-9A-Za-z_-]{1,64}\z/

  # @!attribute status [Symbol] :published, :unchanged or :scan_failed
  Result = Data.define(:rev, :status, :findings)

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
    fill(staging, rev, source:, git_dir:)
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
    swap_current(base, rev)
    prune(base)
    Result.new(rev:, status: :published, findings: [])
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
  end

  # X25 — CapHive super users are told which files held what (never the value).
  def alert_scan_failed(rev, findings)
    Rails.logger.error("[SupportAssistantCodeCopy] #{rev} not published: #{findings.map { |f| "#{f['path']}:#{f['line']} (#{f['kind']})" }.join(', ')}")
    files = findings.pluck("path").uniq.first(5).join(", ")
    SupportAssistantRead.record_build_alert!(rev, "secret found in #{files}")
  end
end
