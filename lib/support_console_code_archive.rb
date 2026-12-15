# frozen_string_literal: true

require "open3"
require "fileutils"

# Builds the code the support machine reads (design card ⑤): a `git archive` of only the paths in
# INCLUDED at one revision, minus EXCLUDED inside them, plus
#   REVISION                    — the sha, shown in the console footer
#   tables_with_entity_id.json  — tables the scope rules require an entity_id filter on (card ⑥)
#   join_map.json               — the real links a table without entity_id may be joined by
#                                 (support-console-tenant-scope, card ② Link list)
#   personal_fields.json        — how each column reaches the AI when personal data is hidden
#                                 (support-console-no-pii, card ① Personal-fields list)
# Used by support_console:local_setup (into tmp/) and support_console:publish_code (to S3).
class SupportConsoleCodeArchive
  # X27 — an allow-list, not a deny-list: a new secret file anywhere else is left out by default
  # instead of shipped by default (config/deploy_id_rsa once was). Only what answers "how does the
  # app work": the code, the schema and the product docs. Never ops docs, incidents or infra.
  INCLUDED = %w[app lib config db/schema.rb db/migrate docs/user_guides docs/modules docs/technical
                docs/release_notes Gemfile Gemfile.lock CLAUDE.md].freeze
  # Removed again from inside INCLUDED: credentials, keys and deploy/infra config.
  EXCLUDED = %w[config/credentials config/master.key config/deploy* config/nginx config/S3 config/support_console
                **/*.pem **/*.key **/*id_rsa* **/.env **/.env.*].freeze

  # The Support Assistant's copy (openspec/changes/add-support-assistant, card ⑥) answers GP users, so on
  # top of EXCLUDED it leaves out all security and sign-in code: authorization policies, login, 2FA,
  # tokens and OAuth, security events and the security docs (decision 3 of the design note),
  # config/application.rb, which holds the local/test ActiveRecord encryption keys (found by the scan),
  # and code whose names don't say "security" but is: tenant query scopes, access rights, the MCP
  # controller's token checks, sign-in-as, and the webhook address guard (code review 2026-12-05).
  # X66 (security fixes F3, 2026-12-06) — also sign-in between regions (cross-site links, user sync), mobile
  # sign-in, workflow magic links, inbound signature and rate checks, and the request guards (lib/middleware, CSRF
  # and rack parameter switches). Most are caught again by name or content below; listed so a rename cannot leak them.
  # Patterns are matched against paths inside the copy; SECURITY_NAME_PATTERN then removes any other
  # file whose name says it is security code, unless config/support_assistant/not_security.yml lists it.
  SUPPORT_ASSISTANT_EXCLUDED = %w[
    **/policies **/policy.rb **/*_policy.rb
    config/initializers/devise*.rb config/initializers/doorkeeper*.rb config/initializers/rack_attack*.rb
    config/initializers/omniauth*.rb config/initializers/content_security_policy.rb config/initializers/session_store.rb
    config/initializers/secure_headers*.rb config/initializers/warden*.rb config/initializers/two_factor*.rb
    config/locales/devise* app/views/devise app/packs/**/views/devise **/security_events
    docs/security docs/technical/security* **/*.enc **/*.p12 **/*.crt
    config/application.rb
    **/*query_scope.rb **/document_scope.rb **/access_rights app/packs/ai/mcp_server/controllers
    **/login_controller.js **/_login_as_modal* app/packs/integrations/webhook/services/webhook_address.rb
    **/cross_site_* **/*magic_link* app/packs/core/users/services/cross_instance_login.md
    app/packs/core/users/controllers/users_sync_controller.rb app/packs/core/users/services/sync_api_client.rb
    app/packs/core/users/services/user_sync_envelope_builder.rb app/packs/core/mobile/services/mobile_sign_in.rb
    app/packs/integrations/webhook/services/webhook_signature.rb
    app/packs/integrations/capture/services/integration_inbound_rate_limit.rb
    app/packs/core/email_deliverability/controllers/ses_notifications_controller.rb
    app/packs/misc/incoming_emails/controllers/incoming_emails_controller.rb
    lib/middleware config/initializers/csrf_switches.rb config/initializers/rack_params.rb
  ].freeze

  # Also left out of the Support Assistant's copy: how CapHive's servers are run — ops and disaster-recovery
  # tasks, monitoring config, server addresses and restore runbooks. None of it explains a screen to a GP,
  # and it names private addresses and topology (code review 2026-12-05, finding 2). X66 — and the docs that name a
  # staging SSH address or CapHive's public server IPs. config/ckyc is a client's CKYC host setup (instance ids,
  # private and public IPs in hosts.yml, the boot script) that only lib/tasks reads.
  SUPPORT_ASSISTANT_INFRA_EXCLUDED = %w[
    lib/tasks lib/dr lib/data_box_exporters.rb lib/replica_read_only.rb config/initializers/observability
    **/db_restore_service* docs/modules/**/live_testing docs/modules/investors/ckyc_2_0_architecture.md
    docs/modules/accounting/fund_ledger_demo_fund.md docs/modules/investors/ckyc_2_0_onboarding_exponentia.md
    docs/modules/investors/ckyc_2_0_fund_onboarding.md config/ckyc
    lib/capistrano lib/critical_error_whatsapp.rb lib/data_box_limits.rb lib/drill_stack.rb lib/mysql_buffer_pool.rb
    lib/ops_whatsapp_alert.rb lib/post_deploy_steps.rb lib/sidekiq_redis_fetch_error.rb lib/support_console_code_archive.rb
    config/environments config/puma.rb config/schedule.rb config/initializers/sidekiq.rb
    config/{database,storage,aws,cable,chewy,blazer,solid_cache,bundler-audit,cucumber,mcp_clients,gmail_addins,outlook_addins}.yml
    **/support_assistant_answer_filter.rb **/support_assistant_path_guard.rb **/support_assistant_secret_scan.rb
    **/support_assistant_code_copy.rb **/support_assistant_secret_names.rb
    docs/modules/ai/support_assistant_security_review.md docs/modules/ai/support_assistant_engine_fixes.md
  ].freeze

  # S-3 (support-assistant engine fixes, B7) — the block above also names the ops files in lib/, the ops config
  # (server, database, storage and queue settings), the schedule files (their business jobs come back as a
  # generated list of job + timing, config/support_assistant/scheduled_jobs.md, built by SupportAssistantCodeCopy
  # from config/initializers/sidekiq.rb's own registrations, replayed against a stub with no Redis — D-S3, review
  # finding 7) and the assistant's own guard code. None of it explains a screen to a GP,
  # and the guards would show a reader exactly which patterns the answer check misses. The Support Console's
  # copy (variant :support_console) never reads INFRA_EXCLUDED, so it is unchanged.

  # E22 — a file whose name says it is about sign-in, secrets or access control. X66 widened it with sign-in, magic
  # links, signatures, cross-site hand-offs, CSRF, allow-lists and rate limits. `sign_in`/`signin` must stand as a
  # word (not "esigning", "dropbox_sign_integration"), and "e_signature" is the e-signing feature, not a check.
  SECURITY_NAME_PATTERN = /auth|token|session|password|otp|two_factor|oauth|security|policy|policies|secret|devise|doorkeeper|
                           warden|credential|(?:\A|[^a-z])sign_?in(?:[^a-z]|\z)|login|magic_link|(?<!e_)signature|
                           cross_site|csrf|allowlist|rate_limit/xi

  # X67 — a file whose TEXT verifies a signature, compares a secret or handles a password/OTP is security code
  # whatever its name. Dropped from the Support Assistant's copy unless not_security.yml lists it.
  SECURITY_CONTENT_PATTERN = /OpenSSL::HMAC|secure_compare|MessageVerifier|otp_secret|valid_otp|encrypted_password/
  # X67 — db/schema.rb and db/migrate only NAME columns (users.encrypted_password, users.otp_secret); they verify
  # nothing and answers need the schema, so the content rule skips them.
  CONTENT_GUARD_SKIPPED = %r{\Adb/}

  VARIANTS = %i[support_console support_assistant].freeze

  # E71 — personal details written into the code itself (samples, comments, guides): email addresses
  # outside CapHive's own and example domains, and PAN-shaped values. Only real top-level domains, so
  # code such as `dom_id@message.created_at` is left alone.
  EMAIL_IN_CODE = /\b[A-Z0-9._%+-]+@(?!(?:[A-Z0-9-]+\.)*(?:caphive|example)\.)(?:[A-Z0-9-]+\.)+(?:com|in|org|net|co|io)\b/i
  PAN_IN_CODE = /\b[A-Z]{5}[0-9]{4}[A-Z]\b/
  REDACTED_FILES = "**/*.{rb,erb,md,yml,yaml,js,json,rake,html,txt,haml,jbuilder}"

  # @param revision [String] a git revision
  # @param dest [Pathname, String] directory to extract into (created; must not exist yet)
  # @param variant [Symbol] :support_console (the machine's copy, unchanged — H14) or :support_assistant
  # @param git_dir [String, nil] a repository other than Rails.root's (a deploy box's bare repo)
  # @return [String] the full sha
  def self.extract(revision, dest, variant: :support_console, git_dir: nil)
    raise ArgumentError, "unknown variant #{variant.inspect}" unless VARIANTS.include?(variant)

    sha = git("rev-parse", revision, git_dir:).strip
    FileUtils.mkdir_p(dest)
    # Only the INCLUDED paths that exist at this revision (git archive fails on a missing pathspec).
    paths = git("ls-tree", "--name-only", sha, "--", *INCLUDED, git_dir:).split("\n")
    # git archive | tar -x, then drop what must never reach the machine. No shell: two processes piped.
    Open3.pipeline_r([git_env(git_dir), "git", "archive", "--format=tar", sha, "--", *paths], ["tar", "-x", "-C", dest.to_s],
                     chdir: Rails.root.to_s) do |_out, threads|
      raise "git archive failed for #{sha}" unless threads.all? { |t| t.value.success? }
    end

    # Read before config/support_console is dropped below: the list of the revision being published, or the
    # working copy's for a revision that has none yet.
    list = File.join(dest, "config/support_console/personal_fields.yml")
    list = SupportConsolePersonalFields::PATH unless File.exist?(list)
    personal_fields = SupportConsolePersonalFields.new(list).resolve(File.join(dest, "db/schema.rb"))

    remove_excluded(dest, variant:)
    File.write(File.join(dest, "REVISION"), "#{sha}\n")
    schema = File.join(dest, "db/schema.rb")
    File.write(File.join(dest, "tables_with_entity_id.json"), JSON.pretty_generate(tables_with_entity_id(schema)))
    File.write(File.join(dest, "join_map.json"), JSON.pretty_generate(join_map(schema)))
    File.write(File.join(dest, "personal_fields.json"), JSON.pretty_generate(personal_fields))
    redact_personal_details(dest)
    sha
  end

  # Drops what a copy must never hold: EXCLUDED always; for the Support Assistant also its security and
  # sign-in groups and every security-named file not reviewed as harmless (X26, E22).
  #
  # @param dest [Pathname, String] the extracted copy
  # @param variant [Symbol]
  # @param not_security [Array<String>] paths reviewed as not security code (support_assistant only)
  def self.remove_excluded(dest, variant: :support_console, not_security: nil)
    patterns = variant == :support_assistant ? EXCLUDED + SUPPORT_ASSISTANT_EXCLUDED + SUPPORT_ASSISTANT_INFRA_EXCLUDED : EXCLUDED
    patterns.each { |pattern| Dir.glob(File.join(dest, pattern), File::FNM_DOTMATCH).each { |path| FileUtils.rm_rf(path) } }
    return unless variant == :support_assistant

    keep = (not_security || support_assistant_not_security).to_set
    # E22, X66 — by name
    security_named_files(dest).each { |relative| FileUtils.rm_f(File.join(dest, relative)) unless keep.include?(relative) }
    # X67 — by content, for a security file whose name does not say so
    security_content_files(dest).each { |relative| FileUtils.rm_f(File.join(dest, relative)) unless keep.include?(relative) }
  end

  # X67 — every file in a tree whose text holds signature, secret-comparison or password/OTP code, relative to the
  # tree (db/ skipped: CONTENT_GUARD_SKIPPED).
  #
  # @param root [Pathname, String]
  # @return [Array<String>]
  def self.security_content_files(root)
    root = File.expand_path(root.to_s)
    Dir.glob(File.join(root, "**/*"), File::FNM_DOTMATCH).filter_map do |path|
      next unless File.file?(path)

      relative = path.delete_prefix("#{root}/")
      next if relative.match?(CONTENT_GUARD_SKIPPED)

      # Read as bytes: a binary or oddly encoded file must not raise; the markers are plain ASCII
      relative if File.read(path, encoding: "binary").match?(SECURITY_CONTENT_PATTERN)
    end.sort
  end

  # E22 — every file in a tree whose path names security, relative to the tree.
  #
  # @param root [Pathname, String]
  # @return [Array<String>]
  def self.security_named_files(root)
    root = File.expand_path(root.to_s)
    Dir.glob(File.join(root, "**/*"), File::FNM_DOTMATCH).filter_map do |path|
      next unless File.file?(path)

      relative = path.delete_prefix("#{root}/")
      relative if File.basename(relative).match?(SECURITY_NAME_PATTERN)
    end.sort
  end

  # The reviewed list of security-named files that are not security code (kept in the copy).
  #
  # @return [Array<String>]
  def self.support_assistant_not_security
    path = Rails.root.join("config/support_assistant/not_security.yml")
    File.exist?(path) ? Array(YAML.safe_load_file(path)) : []
  end

  # E71 — replaces personal details in the published copy's text files, in place. Line numbers do not
  # change, so the code locations an answer cites still match the repository.
  #
  # @param dest [Pathname, String] the extracted archive
  # @return [Integer] how many files changed
  def self.redact_personal_details(dest)
    Dir.glob(File.join(dest, REDACTED_FILES)).count do |path|
      next false unless File.file?(path)

      text = File.read(path)
      next false unless text.valid_encoding?

      redacted = text.gsub(EMAIL_IN_CODE, "person@example.com").gsub(PAN_IN_CODE, "AAAAA0000A")
      next false if redacted == text

      File.write(path, redacted)
      true
    end
  end

  # H7, E6 — every real link in the schema, so the scope rules can tell a join along a foreign key
  # from a join on two unrelated numbers:
  #   add_foreign_key "<from>", "<to>"[, column: "<col>"]   → <from>.<col> → <to>.id
  #   a <name>_id column whose plural is a table             → <table>.<name>_id → <names>.id
  #   a <name>_type + <name>_id pair (polymorphic)           → <table>.<name>_id → whichever table
  #                                                            <name>_type names
  # classes gives each table's model class, which a polymorphic <name>_type must name.
  #
  # @param schema_path [String] a db/schema.rb
  # @return [Hash] { "links" => { table => [{ "column", "to" } | { "column", "polymorphic" }] },
  #   "classes" => { table => class name } }
  def self.join_map(schema_path)
    schema = File.read(schema_path)
    columns = schema.scan(/^\s*create_table "([^"]+)".*?\n(.*?)^\s*end$/m).to_h { |table, body| [table, body.scan(/^\s*t\.\w+ "([^"]+)"/).flatten] }
    links = Hash.new { |hash, table| hash[table] = [] }
    # Declared foreign keys first: they are the most reliable
    schema.scan(/^\s*add_foreign_key "([^"]+)", "([^"]+)"(?:, column: "([^"]+)")?/) do |from, to, column|
      links[from] << { "column" => column || "#{to.singularize}_id", "to" => to }
    end
    columns.each do |table, cols|
      cols.each do |column|
        next unless column.end_with?("_id")
        next if links[table].any? { |link| link["column"] == column }

        name = column.delete_suffix("_id")
        if cols.include?("#{name}_type")
          links[table] << { "column" => column, "polymorphic" => "#{name}_type" }
        elsif columns.key?(name.pluralize)
          links[table] << { "column" => column, "to" => name.pluralize }
        end
      end
    end
    { "links" => links.reject { |_table, list| list.empty? }.sort.to_h,
      "classes" => columns.keys.sort.index_with(&:classify) }
  end

  # @param schema_path [String] a db/schema.rb
  # @return [Array<String>] tables that have an entity_id column
  def self.tables_with_entity_id(schema_path)
    tables = []
    current = nil
    File.foreach(schema_path) do |line|
      if (match = line.match(/^\s*create_table "([^"]+)"/))
        current = match[1]
      elsif current && line.match?(/^\s*t\.\w+ "entity_id"/)
        tables << current
        current = nil
      elsif line.match?(/^\s*end\s*$/)
        current = nil
      end
    end
    tables.uniq.sort
  end

  # Capistrano passes the sha it deployed, which the server cloned from origin. The deployer's local
  # clone may not have fetched that commit yet (merged on GitHub, deployed before a local fetch), and
  # `git rev-parse <40-hex sha>` echoes a full sha back without checking the object exists — so the
  # failure only surfaced later as an opaque `git ls-tree` error. Fetch it when it is missing.
  #
  # @param revision [String] a git revision (sha, branch, HEAD, ...)
  # @return [String] the full sha of a commit present in the local repository
  def self.resolve_commit(revision)
    unless commit_present?(revision)
      _out, err, status = Open3.capture3("git", "fetch", "--quiet", "origin", chdir: Rails.root.to_s)
      raise "#{revision} is not in the local repository and `git fetch origin` failed: #{err.strip}" unless status.success?
      raise "#{revision} is not in the local repository, even after `git fetch origin`" unless commit_present?(revision)
    end
    git("rev-parse", "--verify", "#{revision}^{commit}").strip
  end

  def self.commit_present?(revision)
    _out, _err, status = Open3.capture3("git", "rev-parse", "--verify", "--quiet", "#{revision}^{commit}", chdir: Rails.root.to_s)
    status.success?
  end

  def self.git(*args, git_dir: nil)
    out, err, status = Open3.capture3(git_env(git_dir), "git", *args, chdir: Rails.root.to_s)
    # git's own message first: the argument list is long and gets truncated in deploy output.
    raise "git #{args.first} failed: #{err.strip} (git #{args.join(' ')})" unless status.success?

    out
  end

  # @param git_dir [String, nil]
  # @return [Hash] GIT_DIR for a repository other than Rails.root's
  def self.git_env(git_dir)
    git_dir ? { "GIT_DIR" => git_dir.to_s } : {}
  end
end
