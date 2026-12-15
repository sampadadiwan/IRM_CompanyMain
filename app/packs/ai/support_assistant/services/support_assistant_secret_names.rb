# frozen_string_literal: true

require "json"
require "open3"

# S-4 (support-assistant engine fixes, B7) — the exact names of this app's settings, for the answer check.
#
# An answer must never name a server setting or a credential ("set DB_HOST and AWS_S3_BUCKET …"). A broad
# "any UPPER_CASE word" rule would also remove folio ids (GA_1), so the list is exact instead: every
# ENV["X"] / ENV.fetch("X") / ENV.key?("X") name found in app, lib and config, and every key path of
# Rails.application.credentials (names only, never a value).
#
# Built at deploy by SupportAssistantCodeCopy.build! into a manifest BESIDE the copy (<base>/<rev>.secret_names.json),
# not inside it, so read_code can never read the list. When there is no manifest (development, test, a box not yet
# redeployed) it is built once from the repository on disk and kept in memory.
#
# Only names with an underscore are kept: a one-word ENV name (HOST, FUND, TYPE, MODEL, APPLY …) is a rake task
# argument and an ordinary upper-case word, which must survive in an answer ("the FUND column").
#
# Review finding 5: lib/tasks is not read at all. A rake task's ENV reads are its ARGUMENTS (FUND_ID, ENTITY_ID,
# USER_EMAIL, DRY_RUN, CALL_ID …), which are domain words a user and an answer use ("the FUND_ID column"). Names also
# have to look like settings: GENERIC drops the argument-shaped ones that remain in app/ and config/ unless the name
# is also credential-shaped (SECRET_KEY_BASE, AWS_ACCESS_KEY_ID stay).
module SupportAssistantSecretNames
  SOURCE_DIRS = %w[app lib config].freeze
  # Review finding 5 — the rake tasks' arguments are not settings
  EXCLUDED_DIR = "lib/tasks"
  # A name that is an argument or a record column, not a setting: FUND_ID, USER_EMAIL, FUND_NAME, DEFAULT_CURRENCY,
  # DRY_RUN, DATE, LIMIT. Kept when it is credential-shaped (CREDENTIAL_SHAPED).
  GENERIC = /(?:\A|_)(?:ID|IDS|NAME|NAMES|EMAIL|EMAILS|DATE|DRY_RUN|DRY|CURRENCY|LIMIT|COUNT|FORCE|VERBOSE|DEBUG|TYPE|STATUS|YEAR|MONTH|FROM|TO|SINCE|UNTIL|ONLY|SKIP|BATCH_SIZE|FILE|FILENAME|PATH)\z|\A(?:FUND|ENTITY|USER|INVESTOR|FOLIO|CALL|COMMITMENT|DEAL|DEFAULT)_/
  CREDENTIAL_SHAPED = /KEY|SECRET|TOKEN|PASSWORD|PASSWD|CREDENTIAL|PRIVATE|CERT|SALT|SIGNING|WEBHOOK|DSN|BEARER|AUTH/
  # Finding 5 — what a credential read by a rake task looks like (adds PASS / PASSPHRASE, which tasks spell short)
  RAKE_CREDENTIAL = /KEY|SECRET|TOKEN|PASS|CREDENTIAL|PRIVATE|CERT|SALT|SIGNING|WEBHOOK|DSN|BEARER/
  # ENV["X"], ENV['X'], ENV.fetch("X", …), ENV.key?("X"), ENV.dig("X")
  ENV_REFERENCE = /ENV(?:\.fetch\(|\.key\?\(|\.dig\(|\[)\s*["']([A-Z][A-Z0-9_]*)["']/
  # The same as an extended regex for `git grep -E`
  GIT_REFERENCE = "ENV(\\.fetch\\(|\\.key\\?\\(|\\.dig\\(|\\[)[[:space:]]*[\"'][A-Z][A-Z0-9_]*[\"']"
  TEXT_FILE = /\.(?:rb|erb|rake|yml|yaml|js|json|md|txt|html|haml|jbuilder|sh)\z/
  MANIFEST_SUFFIX = ".secret_names.json"

  module_function

  # Where a revision's manifest lives: beside its copy.
  #
  # @param rev [String]
  # @param base [Pathname, String]
  # @return [Pathname]
  def manifest_path(rev, base:)
    Pathname.new(base).join("#{rev}#{MANIFEST_SUFFIX}")
  end

  # Names found in a folder (tests build from a fixture folder; a dev box from the repository).
  #
  # @param root [Pathname, String] a folder holding app/, lib/ and config/
  # @return [Array<String>] sorted, unique, only names worth matching (see the module comment)
  def from_folder(root)
    root = File.expand_path(root.to_s)
    found = SOURCE_DIRS.flat_map do |dir|
      Dir.glob(File.join(root, dir, "**/*"), File::FNM_DOTMATCH).flat_map do |path|
        next [] unless File.file?(path) && path.match?(TEXT_FILE)

        text = File.read(path, encoding: "binary")
        names = text.scan(ENV_REFERENCE).flatten
        # Finding 5 — rake task arguments are not settings, but a credential a rake task reads
        # (DB_ADMIN_PASS, AWS_SESSION_TOKEN) is still a secret's name: keep only those from lib/tasks
        path.start_with?(File.join(root, EXCLUDED_DIR, "")) ? rake_credentials(names) : names
      end
    end
    finish(found + credential_paths)
  end

  # Names found at a git revision, so a deploy box names what the revision it builds reads (not what happens
  # to be checked out). git grep stays inside the repository's own files.
  #
  # @param rev [String] a sha
  # @param git_dir [String, nil]
  # @return [Array<String>]
  def from_git(rev, git_dir: nil)
    out, _err, status = Open3.capture3(SupportConsoleCodeArchive.git_env(git_dir), "git", "grep", "-h", "-o", "-E", GIT_REFERENCE,
                                       rev, "--", *SOURCE_DIRS, ":(exclude)#{EXCLUDED_DIR}", chdir: Rails.root.to_s)
    # git grep exits 1 when nothing matches: an empty list, not a failure
    return finish(credential_paths) unless status.success? || status.exitstatus == 1

    # Finding 5 — the credentials a rake task reads, but not its arguments
    tasks, = Open3.capture3(SupportConsoleCodeArchive.git_env(git_dir), "git", "grep", "-h", "-o", "-E", GIT_REFERENCE,
                            rev, "--", EXCLUDED_DIR, chdir: Rails.root.to_s)
    task_names = rake_credentials(tasks.scan(/["']([A-Z][A-Z0-9_]*)["']/).flatten)

    finish(out.scan(/["']([A-Z][A-Z0-9_]*)["']/).flatten + task_names + credential_paths)
  end

  # From lib/tasks only the credential-shaped names are secrets' names (DB_ADMIN_PASS, MYSQL_ROOT_PASSWORD,
  # PULUMI_CONFIG_PASSPHRASE); the rest are a task's arguments (FUND_ID, DRY_RUN).
  #
  # @param names [Array<String>]
  # @return [Array<String>]
  def rake_credentials(names)
    names.grep(RAKE_CREDENTIAL)
  end

  # Every key path of the credentials file, names only ("aws.access_key_id", "SECRET_KEY_BASE"). Empty when the
  # credentials cannot be read (a box without the key).
  #
  # @return [Array<String>]
  def credential_paths
    flatten_keys(Rails.application.credentials.config)
  rescue StandardError
    []
  end

  # @return [Array<String>] dotted paths of every key in a nested hash
  def flatten_keys(hash, prefix = nil)
    return [] unless hash.is_a?(Hash)

    hash.flat_map do |key, value|
      path = [prefix, key].compact.join(".")
      [path] + flatten_keys(value, path)
    end
  end

  # @return [Array<String>] names with an underscore or a dot (see the module comment), sorted, unique
  def finish(names)
    names.map(&:to_s).select { |name| name.length >= 5 && name.match?(/[_.]/) && (name.include?(".") || name.match?(CREDENTIAL_SHAPED) || !name.match?(GENERIC)) }.uniq.sort
  end

  # Writes the manifest beside a revision's copy.
  #
  # @return [Array<String>] the names written
  def write(rev, names, base:)
    FileUtils.mkdir_p(base)
    File.write(manifest_path(rev, base:), JSON.pretty_generate(names))
    names
  end

  # Removes the manifests of copies that are gone.
  def prune(base, keep_revs)
    Dir.glob(File.join(base.to_s, "*#{MANIFEST_SUFFIX}")).each do |path|
      rev = File.basename(path).delete_suffix(MANIFEST_SUFFIX)
      FileUtils.rm_f(path) unless keep_revs.include?(rev)
    end
  end

  # The names the answer check removes: the current copy's manifest, else built once from the repository. In
  # development and test always the repository (a test copy is built from a small fixture folder that holds no
  # ENV references).
  #
  # @return [Array<String>]
  def current
    return repository_names if Rails.env.local?

    rev = SupportAssistantCodeCopy.current_rev
    path = rev && manifest_path(rev, base: SupportAssistantCodeCopy.base_dir)
    return read(path) if path&.exist?

    repository_names
  end

  # @return [Array<String>] built from the repository on disk, once
  def repository_names
    @repository_names ||= from_folder(Rails.root)
  end

  # @return [Array<String>] a manifest's names; an unreadable file counts as none (the repository list is used)
  def read(path)
    @manifests ||= {}
    @manifests[[path.to_s, path.mtime]] ||= JSON.parse(path.read)
  rescue JSON::ParserError, SystemCallError
    repository_names
  end

  # @param names [Array<String>]
  # @return [Regexp, nil] whole-word, case-sensitive; nil for an empty list
  def pattern(names)
    return nil if names.empty?

    ordered = names.sort_by { |name| -name.length }
    /(?<![A-Za-z0-9_.])(?:#{ordered.map { |name| Regexp.escape(name) }.join('|')})(?![A-Za-z0-9_])/
  end
end
