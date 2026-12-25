# Rakefile
require 'dotenv'
require 'aws-sdk-ec2'
require 'net/http'
require 'uri'
require 'rake'
require_relative 'aws_utils'

include AwsUtils

namespace :aws do

  task :grow_disk do
    # Run the following system cmds
    puts "🌱 Growing disk..."
    system("df -k /")
    system("sudo lsblk")
    system("sudo growpart /dev/nvme0n1 1")
    system("sudo lsblk")
    system("sudo resize2fs /dev/nvme0n1p1")
    system("df -k /")
    puts "✅ Disk grown successfully."
  end

  # This is the task that will be called whenever we need to do a complete DR into another region
  # Full flow: pulumi config + pulumi up + rewrite credentials/env/deploy IPs + cap deploy + DB restore.
  #
  # NON-INTERACTIVE (recommended for DR): pass a branch name as the 7th arg —
  # the task auto-commits the rewritten config files to that branch, pushes, and
  # runs the entire recovery (primary+replica restore, migrations, cutover)
  # without any prompts:
  #   RAILS_ENV=production rake "aws:setup_infra[production, AppServer, DB-Redis-ES, ap-south-2, in, production.in, dr_prod_in_2026_07_08]"
  #
  # LEGACY INTERACTIVE: omit the branch — pauses for a manual DB restore and a
  # manual commit, then prompts for the branch name (previous behaviour).
  task :setup_infra, [:stack, :web_server_name, :db_server_name, :region, :env_variant, :env_name, :branch] do |t, args|
    Rake::Task['aws:environment'].reenable
    Rake::Task['aws:environment'].invoke(args[:env_name])
    args.with_defaults(region: ENV["AWS_REGION"])
    # setup_pulumi_config runs `pulumi stack select --create`, so without this
    # the stack is created in whichever backend happens to be logged in —
    # creating a production stack on Pulumi Cloud after its state has moved to
    # S3 is exactly the split-brain PULUMI_STATE.md warns about.
    ensure_pulumi_backend!(args[:env_name] || "#{args[:stack]}.#{args[:env_variant]}", stack_region: args[:region])
    # The region defaults to AWS_REGION - the LIVE region. Never rebuild that by accident.
    dr_live_stack_guard!(args[:stack], args[:region], drill: false)
    setup_infra(args[:stack], args[:web_server_name], args[:db_server_name], args[:region], args[:env_variant], args[:branch])
  end

  # Config-only subset of setup_infra: refreshes a stack's Pulumi config (latest
  # AMI ids, region, domain_name, key_name) WITHOUT running pulumi up or touching
  # servers. Referenced by the header comments in IRM-Infra/Pulumi.*.yaml.
  # For a brand-new region, set DOMAIN_NAME and AWS_KEY_NAME env vars (see
  # ensure_pulumi_stack_config in aws_utils.rb) and the stack is created fully
  # configured in one command.
  # ex: rake "aws:setup_pulumi_config[production, AppServer, DB-Redis-ES, ap-south-2, in, production.in]"
  desc "Refresh Pulumi stack config (AMIs, region, domain, key name) without deploying"
  task :setup_pulumi_config, [:stack, :web_server_name, :db_server_name, :region, :env_variant, :env_name] do |t, args|
    Rake::Task['aws:environment'].reenable
    Rake::Task['aws:environment'].invoke(args[:env_name])
    args.with_defaults(region: ENV["AWS_REGION"], web_server_name: "AppServer", db_server_name: "DB-Redis-ES")
    # Same reason as aws:setup_infra: this creates the stack.
    ensure_pulumi_backend!(args[:env_name] || "#{args[:stack]}.#{args[:env_variant]}", stack_region: args[:region])
    setup_pulumi_config(args[:stack], args[:web_server_name], args[:db_server_name], args[:region], args[:env_variant])
  end

  # Automates the "always-true readiness" checklist from docs/operations/dr/dr_guide.md §1:
  # everything that must be true BEFORE a disaster for DR to work. Prints a
  # ✅/⚠️/❌ scorecard; exits non-zero if any hard failure — so it can run in
  # cron/CI later. Read-only: checks, never fixes.
  # ex: rake "aws:dr_readiness[production, in, ap-south-2, production.in]"
  #     rake "aws:dr_readiness"          # staging, in, $AWS_BACKUP_REGION
  desc "DR readiness scorecard: backups, AMIs, SSM, stack config, key pair, zone, drill recency"
  task :dr_readiness, [:stack, :env_variant, :region, :env_name] do |t, args|
    require 'yaml'
    require 'json'
    require 'time'
    require 'open3'

    # Load the full Rails app EXPLICITLY. A `=> :environment` prerequisite
    # inside `namespace :aws` resolves to our custom aws:environment task
    # (Rake scoping searches the current namespace first), NOT Rails'
    # top-level :environment — so app classes like DbBackupFreshnessJob were
    # never loaded. Rake::Task[...] lookup is absolute and unambiguous.
    Rake::Task["environment"].invoke

    args.with_defaults(stack: 'staging', env_variant: 'in')
    stack = args[:stack]
    env_variant = args[:env_variant]
    env_name = args[:env_name] || "#{stack}.#{env_variant}"

    Rake::Task['aws:environment'].reenable
    Rake::Task['aws:environment'].invoke(env_name)
    region = args[:region] || ENV["AWS_BACKUP_REGION"] ||
             raise("Pass a DR region or set AWS_BACKUP_REGION (shell or .env.#{env_name})")

    puts "🩺 DR readiness for #{stack} (#{env_variant}) → DR region #{region}\n\n"

    # Point at this env's state bucket before the checks read anything from
    # Pulumi. Non-fatal: a scorecard reports problems, it does not refuse to
    # run because of one — check 4b below records whatever state we end up in.
    ensure_pulumi_backend!(env_name, stack_region: region, fatal: false)

    results = [] # [status, label, detail]
    check = ->(label, status, detail = "") { results << [status, label, detail] }

    # --- 1. Backup freshness (primary + replica buckets) --------------------
    # Exact same checks the hourly alert runs — covers cadence, full-age,
    # replica presence, and bucket reachability in one shot
    begin
      # env_name is REQUIRED here. Without it the job falls back to
      # Rails.application.credentials, which locally are the default (staging)
      # keys — so a production scorecard checked production's backup buckets
      # using staging's IAM user and reported AccessDenied, or worse would have
      # silently reported on the wrong account had the permission existed.
      failures = DbBackupFreshnessJob.new.collect_failures(env_name: env_name)
      if failures.empty?
        check.("Backup freshness (primary + replica)", :ok, "within thresholds")
      else
        failures.each { |f| check.("Backup freshness", :fail, f) }
      end
    rescue NameError => e
      # Job class not loadable — almost always means the wrong git branch is
      # checked out (the class ships with the DR-hardening branch)
      check.("Backup freshness", :fail, "#{e.message} — are you on the right branch? (git branch --show-current)")
    rescue StandardError => e
      check.("Backup freshness", :fail, "check errored: #{e.message}")
    end

    # Replicas must be undeletable (openspec fix-backups-deletable): COMPLIANCE, 30 days
    begin
      replicas = replica_buckets_for_env
      check.("Replica backups locked", :fail, "no replica buckets found from the primaries' replication rules") if replicas.empty?
      replicas.each do |replica|
        grade = Dr::BackupLock.grade(replica[:bucket], Dr::BackupLock.read_config(Aws::S3::Client.new(region: replica[:region]), replica[:bucket]))
        check.("Replica backups locked", grade.status, grade.detail)
      end
    rescue StandardError => e
      check.("Replica backups locked", :fail, "check errored: #{e.message}")
    end

    # --- 2. AMIs present + recent in the DR region ---------------------------
    %w[AppServer DB-Redis-ES Observability].each do |name|
      ami = latest_ami(name, region)
      # latest_ami returns nil when nothing matches. Without this the next line
      # raises NoMethodError and the scorecard reports "undefined method
      # 'image_id' for nil", which says nothing about what is actually wrong or
      # how to fix it — the AMI was simply never copied to this region.
      if ami.nil?
        check.("AMI #{name} in #{region}", :fail,
               "no AMI tagged '#{name}' in #{region} — copy one with " \
               "rake \"aws:copy_ami[<source-ami-id>, #{region}, #{env_name}]\" " \
               "or bake+copy with rake \"aws:create_and_copy_ami[#{name}, #{region}, #{env_name}]\"")
        next
      end

      age_days = ((Time.now - Time.parse(ami.creation_date)) / 86_400).round
      status = age_days > 8 ? :warn : :ok # weekly bake → >8d means the cron missed
      check.("AMI #{name} in #{region}", status,
             "#{ami.image_id}, #{age_days}d old#{' — weekly bake overdue?' if status == :warn}")
    rescue StandardError => e
      check.("AMI #{name} in #{region}", :fail, e.message.lines.first.to_s.strip)
    end

    # --- 3. SSM backup params seeded in the DR region ------------------------
    rails_env = env_name.split(".").first
    prefix = "/irm/#{rails_env}/db_backup"
    # Per-name get-parameter (singular), deliberately: the operator IAM policy
    # grants ssm:GetParameter — get-parameters (plural) is a DIFFERENT IAM
    # action and gets AccessDenied even when every parameter exists
    missing = []
    errors = []
    %w[mysql_user mysql_password bucket bucket_region database_name].each do |key|
      _out, err, st = Open3.capture3("aws", "ssm", "get-parameter", "--name", "#{prefix}/#{key}",
                                     "--region", region, "--query", "Parameter.Name", "--output", "text")
      next if st.success?

      # AWS CLI error text starts with a blank line — strip the whole thing first
      if err.include?("ParameterNotFound")
        missing << key
      else
        errors << "#{key}: #{err.strip.lines.first.to_s.strip}"
      end
    end
    if missing.empty? && errors.empty?
      check.("SSM backup params in #{region}", :ok, "#{prefix}/* (5/5)")
    elsif errors.any?
      check.("SSM backup params in #{region}", :fail, errors.first)
    else
      check.("SSM backup params in #{region}", :fail,
             "missing #{missing.size}: #{missing.join(', ')} — run xtrabackup:seed_ssm_params[#{env_name}, #{region}]")
    end

    # --- 4. Pulumi stack config complete for the DR region -------------------
    stack_file = "../IRM-Infra/Pulumi.#{stack}-#{region}.yaml"
    stack_cfg = {}
    if File.exist?(stack_file)
      stack_cfg = YAML.load_file(stack_file)["config"] || {}
      keys = stack_cfg.keys.map { |k| k.split(":").last }
      missing = %w[web_server_ami db_server_ami observability_ami key_name region domain_name] - keys
      domain = stack_cfg["IRM-infra:domain_name"].to_s
      if missing.any?
        check.("Pulumi stack #{stack}-#{region}", :fail, "missing config keys: #{missing.join(', ')}")
      elsif !domain.start_with?("*.")
        check.("Pulumi stack #{stack}-#{region}", :fail, "domain_name '#{domain}' must start with '*.'")
      else
        check.("Pulumi stack #{stack}-#{region}", :ok, "config complete (#{domain})")
      end
    else
      # A failure: a recovery cannot create this stack unattended. ensure_pulumi_stack_config stops
      # without a domain and a key name, which only this file carries. It was a warning until
      # 2026-12-24, when US had no file and no key pair either, and nothing here said so.
      check.("Pulumi stack #{stack}-#{region}", :fail,
             "#{stack_file} not found — register the key pair in #{region}, then: DOMAIN_NAME='*.<domain>' AWS_KEY_NAME=<key> " \
             "rake \"aws:setup_pulumi_config[#{stack}, AppServer, DB-Redis-ES, #{region}, #{env_variant}, #{env_name}]\" and commit the file")
    end

    # --- 4b. Pulumi state backend reachable ----------------------------------
    # State access is a hard DR dependency: if the backend (or its login) is
    # broken, `pulumi up` is impossible for EVERY stack. Surface that on the
    # quarterly scorecard, not mid-incident. See IRM-Infra/PULUMI_STATE.md.
    begin
      out, err, st = Open3.capture3("pulumi stack ls --json", chdir: "../IRM-Infra")
      if st.success?
        names = JSON.parse(out).map { |s| s["name"] }
        # Which backend are we actually talking to? (personal cloud vs S3)
        who, = Open3.capture3("pulumi whoami --verbose", chdir: "../IRM-Infra")
        backend = who.lines.grep(/Backend URL/i).first.to_s.split(/URL:?\s*/i).last.to_s.strip
        # After the S3 migration, "reachable" is not enough: being logged into
        # ANOTHER env's bucket reads a different environment entirely, and the
        # replica bucket is read-only outside a real outage. Report which.
        expected = (pulumi_state_home(env_name, region).first rescue nil)
        replica  = (pulumi_state_buckets(env_name)[:replica] rescue nil)
        current_bucket = backend.start_with?("s3://") ? backend.sub(%r{\As3://}, "").split("?").first : nil

        if current_bucket && replica && current_bucket == replica
          check.("Pulumi state backend", :fail,
                 "logged into the REPLICA bucket #{current_bucket} — read-only outside a real outage; " \
                 "use s3://#{expected} (see IRM-Infra/PULUMI_STATE.md)")
        elsif current_bucket && expected && current_bucket != expected
          check.("Pulumi state backend", :fail,
                 "logged into #{current_bucket}, but #{env_name} state lives in #{expected} — " \
                 "pulumi reads would describe the wrong environment")
        elsif names.include?("#{stack}-#{region}")
          check.("Pulumi state backend", :ok, "stack #{stack}-#{region} present#{" on #{backend}" unless backend.empty?}")
        else
          # Only a warning here: setup_infra creates the stack itself from the stack file, and a
          # missing file already fails check 4. The backend being reachable is the check.
          check.("Pulumi state backend", :warn, "reachable#{" (#{backend})" unless backend.empty?} but stack #{stack}-#{region} not found — setup_infra will create it")
        end
      else
        check.("Pulumi state backend", :fail, "pulumi stack ls failed: #{err.to_s.strip.lines.first} — check `pulumi login` (see IRM-Infra/PULUMI_STATE.md)")
      end
    rescue StandardError => e
      check.("Pulumi state backend", :fail, e.message.to_s.lines.first.to_s.strip)
    end

    # --- 5. EC2 key pair exists in the DR region -----------------------------
    key_name = stack_cfg["IRM-infra:key_name"]
    if key_name
      begin
        Aws::EC2::Client.new(region: region).describe_key_pairs(key_names: [key_name])
        check.("Key pair '#{key_name}' in #{region}", :ok)
      rescue Aws::EC2::Errors::InvalidKeyPairNotFound
        check.("Key pair '#{key_name}' in #{region}", :fail, "create/import it (EC2 → Key Pairs) — Pulumi does not create key pairs")
      rescue StandardError => e
        check.("Key pair '#{key_name}' in #{region}", :fail, e.message.lines.first.to_s.strip)
      end
    else
      # Say so: a skipped check looks like a passed one
      check.("Key pair in #{region}", :fail, "not checked — the stack file names no key_name")
    end

    # --- 6. Route53 hosted zone for the domain --------------------------------
    if (domain ||= stack_cfg["IRM-infra:domain_name"].to_s) && domain.start_with?("*.")
      base_domain = domain.sub(/\A\*\./, "")
      out, err, st = Open3.capture3("aws", "route53", "list-hosted-zones-by-name",
                                    "--dns-name", base_domain, "--max-items", "1",
                                    "--query", "HostedZones[0].Name", "--output", "text")
      if st.success? && out.strip == "#{base_domain}."
        check.("Hosted zone #{base_domain}", :ok)
      else
        check.("Hosted zone #{base_domain}", :fail, st.success? ? "zone not found (got '#{out.strip}')" : err.lines.first.to_s.strip)
      end
    else
      check.("Hosted zone", :fail, "not checked — the stack file names no domain_name")
    end

    # --- 6b. Email in the DR region --------------------------------------------
    # Set up in advance by IRM-Infra's email stack; Amazon's approval takes days, so it cannot wait
    begin
      require "aws-sdk-sesv2"
      verified = lambda do |ses|
        ses.list_email_identities.flat_map(&:email_identities)
           .select { |i| i.identity_type == "DOMAIN" && i.verification_status == "SUCCESS" }.map(&:identity_name)
      end
      dr_email = Aws::SESV2::Client.new(region: region)
      entry = YAML.safe_load_file(AppRegion::CONFIG).dig(env_name, "regions", region, "email") || {}
      tracking = dr_email.list_configuration_sets.flat_map(&:configuration_sets).include?(entry["configuration_set"])
      grade = EmailService.grade_readiness(approved: dr_email.get_account.production_access_enabled, ready: entry["ready"] == true, tracking: tracking,
                                           live: verified.call(Aws::SESV2::Client.new(region: ENV.fetch("AWS_REGION"))), recovery: verified.call(dr_email))
      check.("Email in #{region}", grade.status, grade.detail)
    rescue StandardError => e
      check.("Email in #{region}", :fail, "check errored: #{e.message.lines.first.to_s.strip}")
    end

    # --- 7. Local prerequisites ------------------------------------------------
    {
      ".env.#{stack}.#{env_variant}" => Rails.root.join(".env.#{stack}.#{env_variant}"),
      "credentials #{env_name}.yml.enc" => Rails.root.join("config/credentials/#{env_name}.yml.enc"),
      "credentials #{env_name}.key" => Rails.root.join("config/credentials/#{env_name}.key"),
      "sibling ../IRM-Infra checkout" => Rails.root.join("../IRM-Infra")
    }.each do |label, path|
      check.("Local: #{label}", File.exist?(path) ? :ok : :fail, File.exist?(path) ? "" : "missing: #{path}")
    end

    # --- 8. Drill recency -------------------------------------------------------
    drill_log = Rails.root.join("docs/operations/dr/dr_drills.md")
    last_pass = File.exist?(drill_log) ? Dr::DrillLog.last_passed(File.read(drill_log), stack: stack, variant: env_variant) : nil
    if last_pass.nil?
      check.("DR drill recency (#{env_variant})", :warn, "no PASSED drill on record — run TEARDOWN=true rake \"aws:dr_drill[#{env_variant}]\"")
    else
      days = ((Time.now - last_pass) / 86_400).round
      check.("DR drill recency (#{env_variant})", days > 100 ? :warn : :ok,
             "last passed #{days}d ago#{' — quarterly cadence overdue' if days > 100}")
    end

    # --- Scorecard ---------------------------------------------------------------
    icons = { ok: "✅", warn: "⚠️ ", fail: "❌" }
    puts ""
    results.each { |s, l, d| puts "#{icons[s]} #{l}#{d.to_s.empty? ? '' : " — #{d}"}" }
    fails = results.count { |s, _, _| s == :fail }
    warns = results.count { |s, _, _| s == :warn }
    puts "\n#{fails.zero? ? '🟢' : '🔴'} #{results.size} checks: #{results.size - fails - warns} ok, #{warns} warnings, #{fails} failures"
    report_email_senders(env_name, region)
    abort "❌ NOT DR-ready — fix the failures above (see docs/operations/dr/dr_guide.md §1)" if fails.positive?
  end

  # Quarterly DR drill: proves the WHOLE recovery chain (AMIs present, Pulumi
  # stack deployable, S3 backups restorable, deploy + migrations + cutover)
  # by rebuilding a stack in the DR region, unattended, and measuring the time.
  # An untested DR plan is a hypothesis — this turns it into a measurement.
  #
  #   rake "aws:dr_drill[in]"                      # staging IN → AWS_BACKUP_REGION
  #   rake "aws:dr_drill[in, ap-south-2]"          # explicit region
  #   TEARDOWN=true rake "aws:dr_drill[in]"        # pulumi destroy after the drill
  #
  #   # production — same non-interactive sequence, real prod backups/creds:
  #   CONFIRM_PRODUCTION=true TEARDOWN=true \
  #     rake "aws:dr_drill[in, ap-south-2, production.in, production]"
  #
  # Notes:
  # - Commits only to a dr_drill_* branch; main is never touched. The task
  #   returns your working tree to the original branch afterwards.
  # - Without TEARDOWN=true the drill infra keeps running (and costing) —
  #   the teardown command is printed at the end.
  # - `stack` (4th arg) defaults to 'staging'. Passing 'production' rebuilds
  #   the REAL production Pulumi stack (production-<region>) in the DR region
  #   using live production backups and credentials — this is a genuine DR
  #   exercise against the production account, not a scaled-up staging test.
  #   It refuses to run unless CONFIRM_PRODUCTION=true is ALSO set, so a
  #   staging command copy-pasted with the extra arg can't silently fire
  #   against production.
  desc "Run an unattended DR drill (staging by default; production requires CONFIRM_PRODUCTION=true) and report RTO"
  task :dr_drill, [:env_variant, :region, :env_name, :stack] do |t, args|
    args.with_defaults(env_variant: 'in', stack: 'staging')
    env_variant = args[:env_variant]
    stack = args[:stack]

    if stack == 'production' && ENV['CONFIRM_PRODUCTION'] != 'true'
      abort "❌ Refusing to drill stack 'production' without CONFIRM_PRODUCTION=true set. " \
            "This rebuilds the real production Pulumi stack in the DR region using live " \
            "production backups and credentials — set the env var deliberately if that's " \
            "what you intend; it is not a typo-guard to silence casually."
    end

    env_name = args[:env_name] || "#{stack}.#{env_variant}"

    # Load .env.<env_name> + credentials BEFORE resolving the region, so an
    # AWS_BACKUP_REGION defined in the env file (not just the shell) is seen
    Rake::Task['aws:environment'].reenable
    Rake::Task['aws:environment'].invoke(env_name)

    region = args[:region] || ENV["AWS_BACKUP_REGION"] || raise("Pass a region or set AWS_BACKUP_REGION (shell or .env.#{env_name})")

    # A drill runs `pulumi up` against real infrastructure, so the backend must
    # be right BEFORE any of it starts: the wrong bucket would rebuild the wrong
    # environment, and a missing passphrase would fail the drill partway
    # through, after it had already provisioned. Fatal here, unlike the
    # dr_readiness scorecard which only reports. See aws_utils.rb.
    ensure_pulumi_backend!(env_name, stack_region: region)

    # Never drill the stack that serves users: the restore deletes its database
    # and TEARDOWN destroys it. A refusal is not a drill, so nothing is logged.
    dr_live_stack_guard!(stack, region, drill: true)
    dr_smoke_login!(env_name)

    # --- Refuse a colliding run BEFORE anything is logged ---------------------
    # A refusal here is not a drill: it writes no drill row and no report
    # (three "FAILED 0.1 min" rows on 2026-11-08 were collisions, not drills).
    #
    # 1. One drill per stack from this checkout. flock is released by the OS
    #    if this process dies, so it can never go stale itself.
    run_lock_path = Rails.root.join("tmp", "dr_drill_#{stack}-#{region}.lock")
    # rubocop:disable Style/FileOpen -- held open on purpose: closing it would release the lock
    run_lock = File.open(run_lock_path, File::RDWR | File::CREAT, 0o644)
    # rubocop:enable Style/FileOpen
    unless run_lock.flock(File::LOCK_EX | File::LOCK_NB)
      abort "❌ A DR drill for #{stack}-#{region} is already running from this checkout " \
            "(pid #{File.read(run_lock_path).strip.presence || 'unknown'}). Wait for it to finish — not logged as a drill."
    end
    run_lock.truncate(0)
    run_lock.write(Process.pid.to_s)
    run_lock.flush

    # 2. The Pulumi stack lock, which also catches runs from other machines
    #    and locks left behind by killed runs. Never cancelled automatically.
    # Signal 0 only asks "does this pid exist?": ESRCH = gone; EPERM = exists
    # but belongs to another user (still alive)
    pid_alive = lambda do |pid|
      Process.kill(0, pid)
      true
    rescue Errno::ESRCH
      false
    rescue Errno::EPERM
      true
    end
    lock = Dr::PulumiLock.classify(pulumi_stack_lock_files(env_name, "#{stack}-#{region}", region),
                                   stack: "#{stack}-#{region}", local_host: Socket.gethostname, alive: pid_alive)
    abort "❌ #{lock.message} — not logged as a drill." unless lock.state == :free
    puts "🔓 #{lock.message} (#{stack}-#{region})"

    original_branch = `git rev-parse --abbrev-ref HEAD`.strip
    branch_prefix = stack == 'staging' ? "dr_drill_#{env_variant}" : "dr_drill_#{stack}_#{env_variant}"
    drill_branch = "#{branch_prefix}_#{Time.now.strftime('%Y_%m_%d_%H%M')}"
    started_at = Time.now
    result = "FAILED"
    recovered_at = nil # when the rebuild was verified: the recovery time stops here

    puts "🚨 DR DRILL: rebuilding #{stack} (#{env_variant}) in #{region} on branch #{drill_branch}"
    # Capture the whole run — including the ensure block's summary and report
    # line — to docs/operations/dr/runs/<branch>.log, so the transcript exists without the
    # operator having to pipe through tee.
    with_dr_transcript(drill_branch) do
    begin
      # setup_infra writes the evidence report itself for a REAL recovery; for a
      # drill we defer it to the ensure block below so a FAILED drill produces a
      # report too — "we tried and it broke here" is itself audit-relevant.
      @dr_report_deferred = true
      # The full non-interactive DR sequence — the same code path a real
      # production DR uses, which is the point of the drill
      # DR_DRILL=true: every cap/rake step below inherits it, so the drill
      # restores and verifies the backup schedule but NEVER arms the drill
      # primary — the live box is still writing the same bucket, and an armed
      # drill box would be a second writer on the live chain.
      ENV["DR_DRILL"] = "true"
      setup_infra(stack, "AppServer", "DB-Redis-ES", region, env_variant, drill_branch)
      recovered_at = Time.now

      # The recovery is complete: now use the site as a person would, before anything is torn down.
      # A page that fails fails the drill, and the stack is kept so it can be looked at.
      dr_phase "After the recovery · Smoke test as a signed-in user"
      dr_smoke_test(stack, region, env_name)
      finish_dr_phase
      result = "PASSED"
    rescue StandardError => e
      # Into the transcript, so the log and the report say WHY the run stopped. Without this the
      # error reached only the terminal, after the transcript closed (2026-11-08 15:14 drill:
      # "stopped at step 9" and no reason anywhere on disk). Re-raised: the drill still fails.
      puts "\n#{Dr::ReportModel::STOP_MARK} #{e.class}: #{e.message.to_s.lines.first.to_s.strip}"
      where = Array(e.backtrace).find { |line| line.include?("/lib/") || line.include?("/app/") }
      puts "   at #{where}" if where
      raise
    ensure
      ENV.delete("DR_DRILL")
      # Without the smoke test, which a real recovery's users would not wait for
      recovery_ended = recovered_at || Time.now
      duration_min = ((recovery_ended - started_at) / 60).round(1)

      # Evidence FIRST, housekeeping second. Anything that can raise in here
      # replaces the exception that actually failed the drill and skips
      # everything below it — and the whole point of this ensure block is that a
      # failed drill still leaves a record. The git checkout below is exactly
      # such a statement, so it now runs last and swallows its own errors.

      # Append to the drill log — the audit trail that DR is tested, not assumed
      log_file = Rails.root.join("docs", "operations", "dr", "dr_drills.md")
      unless File.exist?(log_file)
        File.write(log_file, <<~HEADER)
          # DR Drill Log

          > **Rebuild (min)** is the time from the start of the recovery command to the
          > stack passing `recovery:verify`. It is *not* end-to-end RTO: it excludes
          > incident detection, the decision to declare a disaster, and DNS cutover plus
          > TTL propagation. Per-run evidence reports are in `docs/operations/dr/runs/`.

          | Date | Stack | Variant | Region | Result | Rebuild (min) | Branch |
          |---|---|---|---|---|---|---|
        HEADER
      end
      File.open(log_file, "a") do |f|
        f.puts "| #{started_at.strftime('%Y-%m-%d %H:%M')} | #{stack} | #{env_variant} | #{region} | #{result} | #{duration_min} | #{drill_branch} |"
      end

      # Evidence report for every outcome, pass or fail
      write_dr_report(stack: stack, region: region, env_variant: env_variant,
                      branch: drill_branch, result: result, started_at: started_at, drill: true, finished: recovery_ended)

      puts "\n#{result == 'PASSED' ? '✅' : '❌'} DR DRILL #{result} — measured rebuild time: #{duration_min} minutes (logged to docs/operations/dr/dr_drills.md)"
      puts "   NOTE: that figure excludes detection, disaster declaration, and DNS cutover/TTL —"
      puts "         it is rebuild time, not end-to-end RTO. See the report for the full scope."

      # Stop the drill's own app services BEFORE teardown. Otherwise `pulumi
      # destroy` removes the DB box (Redis) under running puma/sidekiq, and every
      # reconnect error is mailed (2026-11-08, 10:51 IST). This must happen
      # BEFORE the git checkout below: back on the original branch the deploy
      # file names the LIVE servers. The guard proves it still names exactly the
      # drill's app servers; anything else skips the stop. Warn-only — a stop
      # failure never blocks the teardown.
      teardown_stop = nil # recorded in the drill log's Teardown cell below
      if result == "PASSED" && ENV["TEARDOWN"] == "true"
        deploy_file = Rails.root.join("config", "deploy", "#{stack}_#{env_variant}.rb")
        deploy_text = File.exist?(deploy_file) ? File.read(deploy_file) : ""
        if Dr::DrillTeardown.targets_drill?(deploy_text, @dr_app_server_ips)
          puts "🛑 Stopping app services on the drill servers (#{@dr_app_server_ips.join(', ')}) before teardown"
          teardown_stop = :stopped
          # maintenance mode stops sidekiq + puma; clearing cron stops scheduled rake runs
          %w[nginx:switch_maintenance whenever:clear_crontab].each do |task|
            run_cmd("branch=#{drill_branch} LB=true bundle exec cap #{stack}_#{env_variant} #{task}")
          rescue StandardError => e
            teardown_stop = :failed
            puts "⚠️  #{task} on the drill servers failed (#{e.message.lines.first.to_s.strip}) — teardown continues"
          end
        else
          teardown_stop = :skipped
          puts "⚠️  Not stopping drill app services: #{deploy_file.basename} does not name exactly the drill " \
               "servers (#{Array(@dr_app_server_ips).join(', ').presence || 'unknown'}) — teardown continues"
        end
      end

      # Return the operator's working tree to where it was.
      #
      # Runs AFTER the evidence is on disk, and never raises: a drill that dies
      # between commit_dr_changes' `git checkout -B <drill_branch>` and its
      # commit leaves modified config files on the drill branch, and `git
      # checkout <original>` then fails with "local changes would be
      # overwritten". Raising here would discard the real failure and take the
      # drill log and the evidence report down with it — a worse outcome than
      # leaving the operator on the drill branch, which the message below
      # tells them how to fix.
      unless original_branch.empty?
        begin
          run_cmd("git checkout #{original_branch}")
        rescue StandardError => e
          puts "⚠️  Could not return to '#{original_branch}': #{e.message}"
          puts "   You are still on '#{drill_branch}'. The drill's config edits are here;"
          puts "   switch back with: git checkout #{original_branch}  (add --force to discard them)"
        end
      end

      destroyed = nil
      destroy_error = nil
      if result == "PASSED"
        if ENV["TEARDOWN"] == "true"
          puts "🧹 TEARDOWN=true — destroying drill infra..."
          begin
            # pulumi prints "- 46 deleted" in its summary
            out = run_cmd("pulumi destroy --stack #{stack}-#{region} --yes --color=always", "../IRM-Infra").to_s
            destroyed = Dr::DrillTeardown.destroyed_count(out)
            report_dr_leftovers(region)
          rescue StandardError => e
            destroyed = :failed
            destroy_error = e
          end
        else
          puts "⚠️  Drill infra is still RUNNING (and costing money) in #{region}."
          puts "   Tear down with: cd ../IRM-Infra && pulumi destroy --stack #{stack}-#{region} --yes"
        end
      end

      # What happened AFTER the report was written goes into this drill's row
      # of the drill log (the report cannot say: it is written before teardown)
      begin
        cell = Dr::DrillTeardown.summary(passed: result == "PASSED", teardown: ENV["TEARDOWN"] == "true",
                                         stop: teardown_stop, destroyed: destroyed)
        drills_log = Rails.root.join("docs/operations/dr/dr_drills.md")
        File.write(drills_log, Dr::DrillTeardown.add_teardown_cell(File.read(drills_log), drill_branch, cell))
        puts "🧾 Teardown recorded in dr_drills.md: #{cell}"
      rescue StandardError => e
        puts "⚠️  Could not record the teardown in dr_drills.md: #{e.message}"
      end
      # Last, so it is not buried in the drill's output
      report_email_senders(env_name, region)
      raise destroy_error if destroy_error
    end
    end
  end

  # The drill's last step, on its own: for a drill stack that was kept, or a real recovery before
  # aws:dns_cutover. Signs in as the demo user and opens the main pages. Read-only (smoke/README.md).
  #   rake "aws:dr_smoke[in, ap-south-2, staging.in, staging]"
  desc "Smoke test a rebuilt DR stack as a signed-in user, before any DNS change"
  task :dr_smoke, [:env_variant, :region, :env_name, :stack] do |_t, args|
    args.with_defaults(env_variant: "in", stack: "staging")
    env_name = args[:env_name] || "#{args[:stack]}.#{args[:env_variant]}"
    Rake::Task["aws:environment"].reenable
    Rake::Task["aws:environment"].invoke(env_name)
    region = args[:region] || ENV["AWS_BACKUP_REGION"] || raise("Pass a region or set AWS_BACKUP_REGION")
    ensure_pulumi_backend!(env_name, stack_region: region)
    dr_smoke_login!(env_name)
    dr_smoke_test(args[:stack], region, env_name)
  end

  # Shows which backup a recovery would restore right now, and why. Lists two buckets; changes nothing.
  #   rake "aws:dr_backup_source[production.in]"                     # what a real recovery would use
  #   SOURCE=recovery rake "aws:dr_backup_source[production.in]"     # as if the primary region were lost
  desc "Show which database backup a recovery would restore, and from which region (read-only)"
  task :dr_backup_source, [:env_name] do |_t, args|
    env_name = args[:env_name] || raise("Pass the environment, for example production.in")
    Rake::Task["aws:environment"].reenable
    Rake::Task["aws:environment"].invoke(env_name)
    mode = Dr::BackupSource.mode(stack: env_name.split(".").first, drill: false)
    choice = Dr::BackupSource.choose(Dr::BackupSource.sites(mode), Dr::BackupSource::S3Reader.new)
    choice.notes.each { |note| puts "   ↪ #{note}" }
    puts "🗄️ Backup chosen (#{mode}): #{choice.summary}"
  end

  # Destroys a drill stack that aws:dr_drill left up: a FAILED drill (always kept for diagnosis),
  # one run without TEARDOWN=true, or one whose destroy failed. Loads the keys, state backend and
  # passphrase that a hand-run `pulumi destroy` needs. Refuses a stack that is serving users.
  #   rake "aws:dr_drill_teardown[in, ap-south-2, staging.in, staging]"             # dry run
  #   EXECUTE=1 rake "aws:dr_drill_teardown[in, ap-south-2, staging.in, staging]"
  # production also needs CONFIRM_PRODUCTION=true
  desc "Destroy a DR drill stack left up after a drill (dry run; EXECUTE=1 destroys)"
  task :dr_drill_teardown, [:env_variant, :region, :env_name, :stack] do |_t, args|
    args.with_defaults(env_variant: "in", stack: "staging")
    stack = args[:stack]
    execute = ENV["EXECUTE"] == "1"
    env_name = args[:env_name] || "#{stack}.#{args[:env_variant]}"
    abort "❌ Tearing down a production drill needs CONFIRM_PRODUCTION=true" if execute && stack == "production" && ENV["CONFIRM_PRODUCTION"] != "true"

    Rake::Task["aws:environment"].reenable
    Rake::Task["aws:environment"].invoke(env_name)
    region = args[:region] || ENV["AWS_BACKUP_REGION"] || raise("Pass a region or set AWS_BACKUP_REGION")
    ensure_pulumi_backend!(env_name, stack_region: region)
    # Same refusal as the drill itself: never the live stack, no override
    dr_live_stack_guard!(stack, region, drill: true)

    out = run_cmd("pulumi destroy --stack #{stack}-#{region} #{execute ? '--yes' : '--preview-only'} --color=always", "../IRM-Infra")
    next puts("\nℹ️  Dry run — nothing destroyed. Re-run with EXECUTE=1.") unless execute

    puts "🧹 #{stack}-#{region}: #{Dr::DrillTeardown.destroyed_count(out) || '?'} resources destroyed"
    report_dr_leftovers(region)
  end

  # MANUAL-ONLY by design: DNS cutover is the moment a rebuilt region becomes
  # live — it must be an explicit human decision, so this task is never called
  # by aws:setup_infra or aws:dr_drill (drills have no DNS name to flip).
  # It moves EVERY record on the load balancer the app uses now (app, www, *, the bare domain), in one
  # change, after showing them and asking; the way back is saved first (Dr::DnsSwitch).
  # Prerequisite: a `pulumi up` on the target stack (output.json must carry
  # the ALB endpoint).
  # ex: rake "aws:dns_cutover[production, ap-south-2, in]"           # -> the whole site
  #     rake "aws:dns_cutover[production, ap-south-2, in, custom.caphive.com]"   # -> that name only
  desc "MANUAL: point the site's DNS records at a stack's load balancer (asks confirmation)"
  task :dns_cutover, [:stack, :region, :env_variant, :record_name] do |t, args|
    require 'yaml'
    require 'json'
    require 'open3'

    stack = args[:stack] or raise "stack required (production|staging)"
    region = args[:region] or raise "region required, e.g. ap-south-2"
    args[:env_variant] or raise "env_variant required (in|us)"

    # Domain from the target stack's Pulumi config — single source of truth
    stack_file = "../IRM-Infra/Pulumi.#{stack}-#{region}.yaml"
    raise "#{stack_file} not found" unless File.exist?(stack_file)

    domain = YAML.load_file(stack_file).dig("config", "IRM-infra:domain_name") or
      raise "domain_name missing in #{stack_file}"
    base_domain = domain.sub(/\A\*\./, "")
    # Same host convention as ses_bounce_tracking.derive_webhook_host:
    # production -> app.<domain>, staging -> dev.<domain>
    record_name = args[:record_name] || "#{stack == 'production' ? 'app' : 'dev'}.#{base_domain}"

    # ALB endpoint straight from the stack's own outputs (never a stale file)
    # Run days or minutes after the recovery, maybe from another terminal: load this env's keys and
    # records here rather than trust whatever the shell was last logged in to
    env_name = "#{stack}.#{args[:env_variant]}"
    Rake::Task['aws:environment'].reenable
    Rake::Task['aws:environment'].invoke(env_name)
    ensure_pulumi_backend!(env_name, stack_region: region)
    pulumi_output = pulumi_stack_output("#{stack}-#{region}")
    alb = pulumi_output["alb"] or
      raise "Stack #{stack}-#{region} has no 'alb' output — run pulumi up on it first (needs the updated outputs.py)"

    zone_id, records = dr_dns_zone(base_domain)
    old_lb = Dr::DnsSwitch.target_of(records, record_name)
    next puts("✅ #{record_name} already points at #{alb['dns_name']}. Nothing to change.") if Dr::LiveStack.same_lb?(old_lb, alb["dns_name"])

    # Everything on the old load balancer moves (app, www, *, the bare domain); a record named by hand moves alone
    new_lb = { new_lb: alb["dns_name"], new_zone_id: alb["zone_id"] }
    changes = old_lb ? Dr::DnsSwitch.changes(records, old_lb: old_lb, **new_lb) : []
    changes = changes.select { |c| Dr::DnsSwitch.same_name?(c.dig("ResourceRecordSet", "Name"), record_name) } if args[:record_name]
    # A new site has nothing to move yet: add its first record
    changes = [Dr::DnsSwitch.create(record_name, **new_lb)] if changes.empty?

    puts "➡️  Point these DNS records, now at #{old_lb || 'nothing'},\n    to #{alb['dns_name']} (#{stack}-#{region}):"
    changes.each { |c| puts "   • #{c.dig('ResourceRecordSet', 'Name').sub('\\052', '*')} (#{c.dig('ResourceRecordSet', 'Type')})" }
    puts "Users go to the new site from then on. Type 'yes' to switch, anything else changes nothing:"
    raise "Aborted by operator." unless STDIN.gets.to_s.strip.downcase == "yes"

    # The way back, on disk before anything changes
    undo_file = Rails.root.join("tmp", "dns_undo_#{base_domain}_#{Time.now.strftime('%Y_%m_%d_%H%M%S')}.json")
    File.write(undo_file, JSON.pretty_generate("Comment" => "Undo of aws:dns_cutover", "Changes" => Dr::DnsSwitch.undo(records, changes)))

    # One batch: Route 53 applies all of it or none
    change_batch = { "Comment" => "Switch to #{stack}-#{region} via rake aws:dns_cutover", "Changes" => changes }
    _out, err, status = Open3.capture3(
      "aws", "route53", "change-resource-record-sets",
      "--hosted-zone-id", zone_id,
      "--change-batch", change_batch.to_json
    )
    raise "DNS cutover failed, nothing was changed: #{err}" unless status.success?

    puts "✅ #{changes.size} records now point at #{stack}-#{region}. Users move over within about 5 minutes; check with: dig #{record_name}"
    puts "↩️  To go back: aws route53 change-resource-record-sets --hosted-zone-id #{zone_id} --change-batch file://#{undo_file}"
  end

  # Pre-cutover EDGE check: hits the recovered stack's ALB directly (no DNS
  # involved) with the real Host header — proving ALB → target group → nginx →
  # puma → MySQL end-to-end BEFORE aws:dns_cutover points customers at it.
  # Complements `cap <stage> recovery:verify`, which checks from INSIDE the
  # servers; this is the only check that exercises the load balancer itself.
  #   rake "aws:dr_verify_edge[staging, ap-south-2]"
  desc "Curl the recovered stack's ALB directly (run before aws:dns_cutover)"
  # ex: rake "aws:dr_verify_edge[production, ap-south-2, production.in]"
  task :dr_verify_edge, [:stack, :region, :env_name] do |t, args|
    require 'yaml'
    require 'json'
    require 'open3'

    stack = args[:stack] or raise "stack required (production|staging)"
    region = args[:region] or raise "region required, e.g. ap-south-2"
    # Standalone runs need the env's AWS keys (target health) and the Pulumi state passphrase
    # (the load balancer's address); a recovery has loaded both already
    if args[:env_name]
      Rake::Task['aws:environment'].invoke(args[:env_name])
      ensure_pulumi_backend!(args[:env_name], stack_region: region)
    end

    # The same checks a recovery ends with (aws_utils #dr_edge_checks): certificate valid for the
    # app host, targets healthy, load balancer → app → database, sign-in page over HTTPS
    if dr_edge_checks(stack, region).zero?
      puts "✅ Edge OK — safe to run aws:dns_cutover."
    else
      abort "❌ Edge check FAILED — see above. Fix it (and run `cap <stage> recovery:verify`) before any cutover."
    end
  end

  task :get_latest_ami, [:name_tag, :region, :env_name] do |t, args|
    Rake::Task['aws:environment'].reenable
    Rake::Task['aws:environment'].invoke(args[:env_name])
    args.with_defaults(region: ENV["AWS_REGION"])
    latest_ami = latest_ami(args[:name_tag], args[:region])
  end

  desc "Copy an AMI to a different region"
  task :copy_ami, [:ami_id, :destination_region, :env_name] do |t, args|
    Rake::Task['aws:environment'].reenable
    Rake::Task['aws:environment'].invoke(args[:env_name])
    # Prioritize ami_id from args, then from environment variable
    ami_id = args[:ami_id] || ENV["ami_id"]
    destination_region = args[:destination_region] || ENV["AWS_BACKUP_REGION"] # Default destination region

    # Ensure ami_id is present
    unless ami_id
      raise "AMI ID is missing. Please provide it as an argument (e.g., rake aws:copy_ami[ami-xxxxxxxxxxxxxxxxx]) or as an environment variable (e.g., ami_id=ami-xxxxxxxxxxxxxxxxx rake aws:copy_ami)."
    end

    copy_ami(ami_id, destination_region)
  end

  desc "Create an AMI and copy it to another region"
  task :create_and_copy_ami, [:instance_name, :destination_region, :env_name] do |t, args|
    Rake::Task['aws:environment'].reenable
    Rake::Task['aws:environment'].invoke(args[:env_name])
    args.with_defaults(destination_region: ENV["AWS_BACKUP_REGION"])

    # Create an AMI from the instance name
    puts "📦 Creating and copying AMI: #{args}"
    ami_id = create_ami_from_snapshot(args)
    # Copy the AMI to the destination region
    copy_ami(ami_id, args[:destination_region])
    # Clean up old AMIs
    cleanup_amis(args[:instance_name], Aws.config[:region])
    cleanup_amis(args[:instance_name], args[:destination_region])
  end

  desc "Create+copy AMIs for every weekly-baked instance (ENV: INSTANCES=comma,separated to override)"
  task :create_all_amis, [:env_name] do |_t, args|
    names = ENV["INSTANCES"].presence&.split(",")&.map(&:strip) || AwsUtils::BAKED_INSTANCE_NAMES
    failures = []
    names.each do |name|
      puts "\n=== baking #{name} ==="
      # reenable so the same task can run once per instance name; each
      # invocation does the full create → cross-region copy → cleanup cycle.
      Rake::Task["aws:create_and_copy_ami"].reenable
      Rake::Task["aws:create_and_copy_ami"].invoke(name, nil, args[:env_name])
    rescue StandardError => e
      # One failed bake (e.g. instance not running) must not abandon the rest —
      # collect and fail loudly at the end instead.
      puts "❌ bake failed for #{name}: #{e.class}: #{e.message}"
      failures << name
    end
    abort "\n❌ bakes failed for: #{failures.join(', ')} — re-run with INSTANCES=#{failures.join(',')}" if failures.any?
    puts "\n✅ all #{names.size} bakes complete"
  end

  desc "Delete old AMIs with the same name pattern"
  task :delete_old_amis, [:name_tag, :region, :env_name] do |t, args|
    Rake::Task['aws:environment'].reenable
    Rake::Task['aws:environment'].invoke(args[:env_name])
    args.with_defaults(region: ENV["AWS_REGION"])
    cleanup_amis(args[:name_tag], args[:region])
  end

  desc "Create an AMI from a named EC2 instance"
  task :create_ami, [:instance_name, :env_name] do |t, args|
    Rake::Task['aws:environment'].reenable
    Rake::Task['aws:environment'].invoke(args[:env_name])
    create_ami_from_snapshot(args)
  end

    task :environment, [:env_name] do |t, args|
    env_name = args[:env_name]

    if env_name
      env_file = ".env.#{env_name}"
      if File.exist?(env_file)
        Dotenv.overload(env_file)
        puts "✅ Overloaded environment variables from #{env_file}"
      else
        puts "⚠️  Environment file not found: #{env_file}"
      end
    end

    credentials = if env_name
                    key_path = Rails.root.join("config", "credentials", "#{env_name}.key")
                    unless File.exist?(key_path)
                      raise "Key file not found for environment '#{env_name}' at #{key_path}"
                    end
                    Rails.application.encrypted(
                      Rails.root.join("config", "credentials", "#{env_name}.yml.enc"),
                      key_path: key_path
                    )
                  else
                    Rails.application.credentials
                  end

    puts "🔑 Configuring AWS SDK for region #{ENV['AWS_REGION']}"
    Aws.config.update({
      region: ENV["AWS_REGION"],
      access_key_id: credentials[:AWS_ACCESS_KEY_ID],
      secret_access_key: credentials[:AWS_SECRET_ACCESS_KEY],
    })

    # Aws.config only reaches SDK clients created IN THIS PROCESS. Several
    # checks and every pulumi call shell out — `aws ssm get-parameter`,
    # `aws route53 list-hosted-zones-by-name`, `pulumi stack ls` — and a
    # subprocess inherits the shell's AWS environment, not Aws.config. Without
    # this, those calls silently ran as whoever the operator happened to be:
    # dr_readiness reported "security token is invalid" for SSM, "zone not
    # found" for Route53, and AccessDenied on the Pulumi state bucket, while
    # every in-process check passed against the right account.
    ENV["AWS_ACCESS_KEY_ID"]     = credentials[:AWS_ACCESS_KEY_ID].to_s
    ENV["AWS_SECRET_ACCESS_KEY"] = credentials[:AWS_SECRET_ACCESS_KEY].to_s
    ENV["AWS_DEFAULT_REGION"]    = ENV["AWS_REGION"].to_s

    # A session token or profile left over from an assumed role belongs to
    # DIFFERENT keys; pairing either with these static credentials is what
    # produces UnrecognizedClientException rather than a clean AccessDenied.
    ENV.delete("AWS_SESSION_TOKEN")
    ENV.delete("AWS_SECURITY_TOKEN")
    ENV.delete("AWS_PROFILE")
  end


  desc "Provision and replicate S3 buckets"
  task :provision_s3_buckets, [:env_name] do |t, args|
    Rake::Task['aws:environment'].reenable
    Rake::Task['aws:environment'].invoke(args[:env_name])
    require "aws-sdk-s3"

    source_bucket  = ENV.fetch("AWS_S3_BUCKET")
    db_backup_xtra_bucket = "#{source_bucket}-backup-xtra"
    replica_bucket = ENV.fetch("AWS_S3_BUCKET_REPLICA")
    # AWS_S3_BUCKET_REPLICA_XTRA overrides the conventional name for envs whose
    # replica backup bucket was created off-convention (e.g. IN production's
    # "docs.caphive.com.production-backup-xtra-ap-south2"). Must stay in sync
    # with DbBackupFreshnessJob, which monitors the same bucket.
    replica_db_backup_xtra_bucket = ENV.fetch("AWS_S3_BUCKET_REPLICA_XTRA", "#{replica_bucket}-backup-xtra")

    # Allow source & replica to live in different regions
    source_region  = ENV.fetch("AWS_S3_REGION")                            # e.g., "us-east-1"
    replica_region = ENV.fetch("AWS_S3_REPLICA_REGION", source_region)     # e.g., "us-east-1"


    # Build per-region clients
    s3 = {
      source:  Aws::S3::Client.new(region: source_region),
      replica: Aws::S3::Client.new(region: replica_region),
      db_backup_xtra: Aws::S3::Client.new(region: source_region),
      replica_db_backup_xtra: Aws::S3::Client.new(region: replica_region)
    }

    def ensure_bucket!(client:, bucket:, region:)
      begin
        client.head_bucket(bucket: bucket)
        puts "✅ Bucket '#{bucket}' already exists in (client) region #{region}."
      rescue Aws::S3::Errors::NotFound, Aws::S3::Errors::NoSuchBucket
        # Create with correct us-east-1 handling
        if region == "us-east-1"
          client.create_bucket(bucket: bucket)
        else
          client.create_bucket(
            bucket: bucket,
            create_bucket_configuration: { location_constraint: region }
          )
        end
        puts "🪣 Created bucket '#{bucket}' in #{region}."
      rescue Aws::S3::Errors::Http301Error => e
        # Existing bucket but different region than client; show the actual region to fix envs
        actual = e.context.http_response.headers["x-amz-bucket-region"] rescue nil
        raise "Bucket '#{bucket}' exists in region '#{actual}'. Use a client in that region."
      end

      # Versioning is required for replication
      client.put_bucket_versioning(
        bucket: bucket,
        versioning_configuration: { status: "Enabled" }
      )
      puts "📜 Enabled versioning on '#{bucket}'."
    end

    # Ensure both buckets exist + versioning on
    ensure_bucket!(client: s3[:source],  bucket: source_bucket,  region: source_region)
    ensure_bucket!(client: s3[:replica], bucket: replica_bucket, region: replica_region)
    ensure_bucket!(client: s3[:db_backup_xtra], bucket: db_backup_xtra_bucket, region: source_region)
    ensure_bucket!(client: s3[:replica_db_backup_xtra], bucket: replica_db_backup_xtra_bucket, region: replica_region)
    # Replicas are locked (COMPLIANCE, 30 days) so no key can delete what was
    # replicated (openspec fix-backups-deletable). Only with LOCK_REPLICAS=1:
    # turning Object Lock on is permanent, so it is never a side effect.
    if ENV["LOCK_REPLICAS"] == "1"
      [[s3[:replica], replica_bucket], [s3[:replica_db_backup_xtra], replica_db_backup_xtra_bucket]].each do |client, bucket|
        s3_ensure_object_lock!(client: client, bucket: bucket, execute: true) unless bucket == source_bucket || bucket == db_backup_xtra_bucket
      end
    end

    # --- Replication IAM role (idempotent) -----------------------------------
    # One role per env, allowed to read both source buckets and write both
    # replica buckets. create_role is guarded; put_role_policy is an upsert.
    def ensure_replication_role!(iam:, role_name:, source_buckets:, dest_buckets:)
      trust_policy = {
        Version: "2012-10-17",
        Statement: [{ Effect: "Allow", Principal: { Service: "s3.amazonaws.com" }, Action: "sts:AssumeRole" }]
      }
      begin
        iam.create_role(role_name: role_name, assume_role_policy_document: trust_policy.to_json)
        puts "🔐 Created S3 replication role '#{role_name}'."
      rescue Aws::IAM::Errors::EntityAlreadyExists
        puts "✅ Replication role '#{role_name}' already exists."
      end

      # Standard minimal permission set for S3 replication (source read side +
      # destination replicate side)
      permission_policy = {
        Version: "2012-10-17",
        Statement: [
          { Effect: "Allow",
            Action: ["s3:GetReplicationConfiguration", "s3:ListBucket"],
            Resource: source_buckets.map { |b| "arn:aws:s3:::#{b}" } },
          { Effect: "Allow",
            Action: ["s3:GetObjectVersionForReplication", "s3:GetObjectVersionAcl", "s3:GetObjectVersionTagging",
                     # Needed to replicate into an Object Lock (replica) bucket - fix-backups-deletable
                     *Dr::BackupLock::REPLICATION_ROLE_ACTIONS],
            Resource: source_buckets.map { |b| "arn:aws:s3:::#{b}/*" } },
          { Effect: "Allow",
            Action: ["s3:ReplicateObject", "s3:ReplicateDelete", "s3:ReplicateTags"],
            Resource: dest_buckets.map { |b| "arn:aws:s3:::#{b}/*" } }
        ]
      }
      iam.put_role_policy(role_name: role_name, policy_name: "s3-replication", policy_document: permission_policy.to_json)
      iam.get_role(role_name: role_name).role.arn
    end

    # --- Replication config (idempotent, never clobbers) ---------------------
    # If the source bucket already replicates to the expected destination we
    # leave the existing (possibly hand-tuned) config untouched. If it
    # replicates somewhere ELSE we warn and skip rather than overwrite —
    # already-configured regions are never silently changed.
    def ensure_replication!(client:, source_bucket:, dest_bucket:, role_arn:)
      # Some envs (e.g. staging) set AWS_S3_BUCKET_REPLICA equal to the source
      # bucket — S3 rejects self-replication. Skip loudly instead of aborting:
      # the env needs a real replica bucket configured for DR to mean anything.
      if source_bucket == dest_bucket
        puts "⚠️  Skipping replication for '#{source_bucket}': AWS_S3_BUCKET_REPLICA equals AWS_S3_BUCKET."
        puts "   Set a distinct replica bucket (+ AWS_S3_REPLICA_REGION) in the env to enable cross-region DR copies."
        return
      end

      dest_arn = "arn:aws:s3:::#{dest_bucket}"
      begin
        existing = client.get_bucket_replication(bucket: source_bucket).replication_configuration
        existing_dests = existing.rules.map { |r| r.destination.bucket }
        if existing_dests.include?(dest_arn)
          puts "✅ Replication #{source_bucket} → #{dest_bucket} already configured — leaving as-is."
        else
          puts "⚠️  #{source_bucket} already replicates to #{existing_dests.join(', ')} but not to #{dest_bucket}."
          puts "   Not overwriting an existing replication config — reconcile manually if this is unexpected."
        end
        return
      rescue Aws::S3::Errors::ReplicationConfigurationNotFoundError
        # No config yet — fall through and create it
      end

      client.put_bucket_replication(
        bucket: source_bucket,
        replication_configuration: {
          role: role_arn,
          rules: [{
            id: "irm-replicate-all",
            status: "Enabled",
            priority: 1,
            # Deletes are deliberately NOT replicated: a bad delete (or ransomware)
            # on the source must not propagate to the DR copy
            delete_marker_replication: { status: "Disabled" },
            filter: {}, # whole bucket
            destination: { bucket: dest_arn }
          }]
        }
      )
      puts "🔁 Replication configured: #{source_bucket} → #{dest_bucket}."
      puts "   ℹ️  Replication covers NEW objects only — backfill existing ones with"
      puts "   aws s3 sync s3://#{source_bucket} s3://#{dest_bucket} (or S3 Batch Replication)."
    end

    # --- CORS (idempotent, never clobbers) ------------------------------------
    # Existing CORS (possibly hand-tuned in already-live regions) is left alone;
    # only buckets with no CORS at all get the default rules.
    def ensure_cors!(client:, bucket:, origins:)
      begin
        client.get_bucket_cors(bucket: bucket)
        puts "✅ CORS already configured on '#{bucket}' — leaving as-is."
        return
      rescue Aws::S3::Errors::NoSuchCORSConfiguration
        # No CORS yet — apply the default below
      end

      client.put_bucket_cors(
        bucket: bucket,
        cors_configuration: {
          cors_rules: [{
            allowed_methods: %w[GET PUT POST HEAD],
            allowed_origins: origins,
            allowed_headers: ["*"],
            expose_headers: ["ETag"],
            max_age_seconds: 3000
          }]
        }
      )
      puts "🌐 CORS applied to '#{bucket}' (origins: #{origins.join(', ')})."
    end

    # Role + both replication pairs (app assets and xtrabackup DB backups —
    # the latter is what makes DB backups survive a region loss)
    require "aws-sdk-iam"
    iam = Aws::IAM::Client.new
    # IAM role names are capped at 64 chars — truncate defensively
    role_arn = ensure_replication_role!(
      iam: iam,
      role_name: "irm-s3-replication-#{source_bucket}"[0, 64],
      source_buckets: [source_bucket, db_backup_xtra_bucket],
      dest_buckets: [replica_bucket, replica_db_backup_xtra_bucket]
    )
    ensure_replication!(client: s3[:source], source_bucket: source_bucket, dest_bucket: replica_bucket, role_arn: role_arn)
    ensure_replication!(client: s3[:db_backup_xtra], source_bucket: db_backup_xtra_bucket, dest_bucket: replica_db_backup_xtra_bucket, role_arn: role_arn)

    # CORS on the app-assets buckets only (browser uploads/downloads); backup
    # buckets are never touched by browsers. Origins: S3_CORS_ORIGINS (comma-
    # separated) wins, else derived from BASE_DOMAIN, else "*" with a warning.
    cors_origins =
      if ENV["S3_CORS_ORIGINS"].to_s.strip != ""
        ENV["S3_CORS_ORIGINS"].split(",").map(&:strip)
      elsif ENV["BASE_DOMAIN"].to_s.strip != ""
        ["https://*.#{ENV['BASE_DOMAIN']}", "https://#{ENV['BASE_DOMAIN']}"]
      else
        puts "⚠️  Neither S3_CORS_ORIGINS nor BASE_DOMAIN set — defaulting CORS origins to '*'."
        ["*"]
      end
    ensure_cors!(client: s3[:source],  bucket: source_bucket,  origins: cors_origins)
    ensure_cors!(client: s3[:replica], bucket: replica_bucket, origins: cors_origins)

    # --- Retention lifecycle on the BACKUP buckets (idempotent, never clobbers)
    # Replaces the unimplemented ">30 days cleanup" TODO in db_backup_xtra.sh:
    # lifecycle rules run inside S3, so retention cannot silently stop when a
    # server is rebuilt or a cron dies. Applied to both backup buckets — S3 does
    # NOT replicate lifecycle actions, so the replica needs its own copy.
    # App-asset buckets are deliberately excluded (assets are kept forever).
    #
    # "Never clobbers" applies to RETENTION: an existing config's rules are
    # never modified or replaced. The expired-delete-marker cleanup rule is
    # ADDITIVE, though — appended to existing configs that lack it, with every
    # existing rule resent verbatim (put_bucket_lifecycle_configuration always
    # replaces the whole config, so appending requires resending them).

    # Strips nil members from an SDK rule struct converted via to_h so it can
    # be resent in a put request. Empty hashes are kept — `filter: {}` is
    # meaningful ("whole bucket") and required on a rule.
    def lifecycle_rule_to_request_h(value)
      case value
      when Hash  then value.transform_values { |v| lifecycle_rule_to_request_h(v) }.reject { |_, v| v.nil? }
      when Array then value.map { |v| lifecycle_rule_to_request_h(v) }
      else value
      end
    end

    def ensure_lifecycle!(client:, bucket:, days:)
      # Versioned buckets: when expiration (or any delete) removes an object,
      # S3 leaves a zero-byte delete marker on top; noncurrent_version_expiration
      # then purges the real bytes, and the markers linger FOREVER — thousands
      # of "ghost" 0 GB snapshot prefixes cluttering every restore listing.
      # expired_object_delete_marker removes markers whose versions are all
      # gone. It cannot share an expiration block with `days`, hence its own rule.
      marker_rule = {
        id: "irm-expired-delete-marker-cleanup",
        status: "Enabled",
        filter: {}, # whole bucket
        expiration: { expired_object_delete_marker: true }
      }

      begin
        existing = client.get_bucket_lifecycle_configuration(bucket: bucket).rules
        if existing.any? { |r| r.expiration&.expired_object_delete_marker }
          puts "✅ Lifecycle already configured on '#{bucket}' (incl. delete-marker cleanup) — leaving as-is."
        else
          client.put_bucket_lifecycle_configuration(
            bucket: bucket,
            lifecycle_configuration: {
              rules: existing.map { |r| lifecycle_rule_to_request_h(r.to_h) } + [marker_rule]
            }
          )
          puts "🧹 Appended expired-delete-marker cleanup rule to '#{bucket}' (#{existing.size} existing rule(s) preserved verbatim)."
        end
        return
      rescue Aws::S3::Errors::NoSuchLifecycleConfiguration
        # No lifecycle yet — apply the retention + marker-cleanup rules below
      end

      client.put_bucket_lifecycle_configuration(
        bucket: bucket,
        lifecycle_configuration: {
          rules: [{
            id: "irm-backup-retention-#{days}d",
            status: "Enabled",
            filter: {}, # whole bucket
            # Current backups expire after the retention window. A nightly full
            # means ~#{days} restore points are always available.
            expiration: { days: days },
            # The buckets are versioned (required for replication), so expired/
            # deleted objects linger as noncurrent versions and keep costing
            # money — purge those 30 days after they become noncurrent.
            noncurrent_version_expiration: { noncurrent_days: 30 },
            # xbcloud uploads via multipart; failed uploads leave invisible,
            # billed parts behind — abort them after a week.
            abort_incomplete_multipart_upload: { days_after_initiation: 7 }
          }, marker_rule]
        }
      )
      puts "🗓️  Lifecycle applied to '#{bucket}': expire after #{days}d, purge noncurrent versions after 30d, clean expired delete markers."
    end

    retention_days = ENV.fetch("DB_BACKUP_RETENTION_DAYS", "180").to_i
    ensure_lifecycle!(client: s3[:db_backup_xtra], bucket: db_backup_xtra_bucket, days: retention_days)
    ensure_lifecycle!(client: s3[:replica_db_backup_xtra], bucket: replica_db_backup_xtra_bucket, days: retention_days)

    # --- Default encryption at rest (idempotent, never clobbers) --------------
    # Buckets created after Jan 2023 get SSE-S3 automatically, but older ones
    # may have nothing — and the DB backups (full plaintext dumps of the
    # database) must never sit unencrypted. Any existing encryption config
    # (SSE-S3 or a hand-configured SSE-KMS) is left untouched; only buckets
    # with NO encryption get AES256. SSE-S3 over SSE-KMS deliberately: zero
    # key management, no extra KMS grants needed for replication, and the
    # instance-role IAM stays as scoped as Point 5 left it.
    # NOTE: applies to newly written objects only — pre-existing objects stay
    # as they were (they age out via the retention lifecycle anyway).
    def ensure_encryption!(client:, bucket:)
      begin
        client.get_bucket_encryption(bucket: bucket)
        puts "✅ Encryption already configured on '#{bucket}' — leaving as-is."
        return
      rescue Aws::S3::Errors::ServerSideEncryptionConfigurationNotFoundError
        # No encryption at all (pre-2023 bucket) — apply SSE-S3 below
      end

      client.put_bucket_encryption(
        bucket: bucket,
        server_side_encryption_configuration: {
          rules: [{ apply_server_side_encryption_by_default: { sse_algorithm: "AES256" } }]
        }
      )
      puts "🔒 Default SSE-S3 encryption applied to '#{bucket}'."
    end

    # All four buckets: assets + DB backups, source + replica
    ensure_encryption!(client: s3[:source],  bucket: source_bucket)
    ensure_encryption!(client: s3[:replica], bucket: replica_bucket)
    ensure_encryption!(client: s3[:db_backup_xtra], bucket: db_backup_xtra_bucket)
    ensure_encryption!(client: s3[:replica_db_backup_xtra], bucket: replica_db_backup_xtra_bucket)

    puts "✅ Buckets provisioned: versioning, cross-region replication, CORS and backup retention are all codified."
    puts "   Safe to re-run anytime — existing configs in live regions are never overwritten."
  end
  desc "Generate Prometheus configuration (prometheus.yml) with EC2 instance IPs"
  task :generate_prometheus_yml, [:env_name] do |t, args|
    Rake::Task['aws:environment'].reenable
    Rake::Task['aws:environment'].invoke(args[:env_name])
    require "yaml"

    ec2 = Aws::EC2::Client.new

    def fetch_instance_ips(ec2, filters)
      resp = ec2.describe_instances(filters: filters)
      resp.reservations.flat_map do |res|
        res.instances.map(&:private_ip_address).compact
      end
    end

    app_ips = fetch_instance_ips(ec2, [{ name: "tag:Name", values: ["AppServer"] }])
    db_ips  = fetch_instance_ips(ec2, [{ name: "tag:Name", values: ["DB-Redis-ES"] }])

    puts "📝 Generating Prometheus config with the following IPs:"
    puts "📦 App Server IPs: #{app_ips.join(", ")}"
    puts "📦 DB Server IPs: #{db_ips.join(", ")}"

    prometheus_config = {
      "global" => { "scrape_interval" => "15s" },
      "scrape_configs" => [
        {
          "job_name" => "rails_app",
          "static_configs" => [
            { "targets" => app_ips.map { |ip| "#{ip}:9394" } }
          ]
        },
        {
          "job_name" => "node",
          "static_configs" => [
            { "targets" => (app_ips + db_ips).uniq.map { |ip| "#{ip}:9100" } }
          ]
        },
        {
          "job_name" => "db_server",
          "static_configs" => [
            { "targets" => db_ips.flat_map { |ip| ["#{ip}:9104", "#{ip}:9114", "#{ip}:9121"] } }
          ]
        }
      ]
    }

    output_path = "config/initializers/observability/prometheus.yml"
    FileUtils.mkdir_p(File.dirname(output_path))
    require "yaml"

    # Building formatted YAML content manually for clarity and conventions
    yaml_lines = []
    yaml_lines << "global:"
    yaml_lines << "  scrape_interval: 15s  # How frequently to scrape targets (default is every 15s)"
    yaml_lines << ""
    yaml_lines << "scrape_configs:"

    rails_app_targets = app_ips.map { |ip| "'#{ip}:9394'" }.join(', ')
    node_targets = (app_ips + db_ips).uniq.map { |ip| "'#{ip}:9100'" }.join(', ')
    db_server_targets = db_ips.flat_map { |ip| ["'#{ip}:9104'", "'#{ip}:9114'", "'#{ip}:9121'"] }.join(', ')

    yaml_lines << "  - job_name: 'rails_app'"
    yaml_lines << "    static_configs:"
    yaml_lines << "      - targets: [#{rails_app_targets}]"
    yaml_lines << ""
    yaml_lines << "  - job_name: 'node'"
    yaml_lines << "    static_configs:"
    yaml_lines << "      - targets: [#{node_targets}]"
    yaml_lines << ""
    yaml_lines << "  - job_name: 'db_server'"
    yaml_lines << "    static_configs:"
    yaml_lines << "      - targets: [#{db_server_targets}]"

    formatted_yaml = yaml_lines.join("\n") + "\n"

    File.open(output_path, "w") do |f|
      f.puts "# Prometheus Configuration File"
      f.puts "# Generated automatically via rake aws:generate_prometheus_yml"
      f.puts "#"
      f.puts "# Port Reference:"
      f.puts "# 9394  - Rails Prometheus Exporter"
      f.puts "# 9100  - Node Exporter"
      f.puts "# 9104  - MySQL Exporter"
      f.puts "# 9114  - Elasticsearch Exporter"
      f.puts "# 9121  - Redis Exporter"
      f.puts "#"
      f.puts "# EC2 Instance Mapping:"
      f.puts "# AppServer IPs: #{app_ips.join(', ')}"
      f.puts "# DB_Redis_ES IPs: #{db_ips.join(', ')}"
      f.puts ""
      f.puts formatted_yaml
    end

    puts "✅ Generated annotated Prometheus config file at #{output_path}"
  end

  desc "Find and optionally delete unused security groups"
  task :cleanup_unused_security_groups, [:env_name] do |t, args|
    Rake::Task['aws:environment'].reenable
    Rake::Task['aws:environment'].invoke(args[:env_name])
    ec2 = Aws::EC2::Client.new(region: Aws.config[:region])
    puts "🔍 Fetching all security groups..."
    all_groups = ec2.describe_security_groups.security_groups

    used_group_ids = []
    puts "🔍 Collecting in-use security groups from network interfaces..."
    ec2.describe_network_interfaces.network_interfaces.each do |ni|
      used_group_ids.concat(ni.groups.map(&:group_id))
    end

    used_group_ids.uniq!
    unused = all_groups.reject do |sg|
      used_group_ids.include?(sg.group_id) || sg.group_name == "default"
    end

    if unused.empty?
      puts "✅ No unused security groups found."
      next
    end

    puts "⚠️  Found the following unused security groups:"
    unused.each do |sg|
      puts "- #{sg.group_id} (#{sg.group_name})"
    end

    print "❓ Do you want to delete these security groups? (y/N): "
    confirm = $stdin.gets.chomp
    if confirm.downcase == "y"
      unused.each do |sg|
        begin
          ec2.delete_security_group(group_id: sg.group_id)
          puts "🗑️  Deleted #{sg.group_id} (#{sg.group_name})"
        rescue Aws::EC2::Errors::DependencyViolation => e
          puts "⚠️  Could not delete #{sg.group_id} (in use or dependency violation)"
        end
      end
      puts "✅ Cleanup complete."
    else
      puts "❎ Cleanup aborted by user."
    end
  end

  desc "Find and optionally delete unused VPCs and subnets"
  task :cleanup_unused_vpcs_and_subnets, [:env_name] do |t, args|
    Rake::Task['aws:environment'].reenable
    Rake::Task['aws:environment'].invoke(args[:env_name])
    ec2 = Aws::EC2::Client.new(region: Aws.config[:region])

    # --- Find Unused Subnets ---
    puts "🔍 Fetching all subnets and network interfaces..."
    all_subnets = ec2.describe_subnets.subnets
    all_network_interfaces = ec2.describe_network_interfaces.network_interfaces
    used_subnet_ids = all_network_interfaces.map(&:subnet_id).uniq
    unused_subnets = all_subnets.reject { |s| used_subnet_ids.include?(s.subnet_id) }

    # --- Find Unused VPCs ---
    puts "🔍 Fetching all VPCs..."
    all_vpcs = ec2.describe_vpcs.vpcs.reject(&:is_default)
    # A VPC is considered in use if it has any network interfaces associated with it.
    # This is a strong indicator of active resources (instances, LBs, etc.).
    used_vpc_ids = all_network_interfaces.map(&:vpc_id).uniq
    unused_vpcs = all_vpcs.reject { |v| used_vpc_ids.include?(v.vpc_id) }

    if unused_subnets.empty? && unused_vpcs.empty?
      puts "✅ No unused subnets or VPCs found."
      next
    end

    puts "⚠️  Found the following unused resources:"
    unused_subnets.each do |s|
      subnet_name = s.tags.find { |t| t.key == "Name" }&.value || "N/A"
      puts "- Subnet: #{s.subnet_id} (Name: #{subnet_name}, VPC: #{s.vpc_id}, CIDR: #{s.cidr_block})"
    end
    unused_vpcs.each do |v|
      vpc_name = v.tags.find { |t| t.key == "Name" }&.value || "N/A"
      puts "- VPC: #{v.vpc_id} (Name: #{vpc_name}, CIDR: #{v.cidr_block})"
    end

    print "❓ Do you want to delete these resources? (y/N): "
    confirm = $stdin.gets.chomp
    if confirm.downcase == "y"
      # Delete subnets first
      unused_subnets.each do |s|
        begin
          ec2.delete_subnet(subnet_id: s.subnet_id)
          puts "🗑️  Deleted Subnet #{s.subnet_id}"
        rescue => e
          puts "⚠️  Could not delete Subnet #{s.subnet_id}: #{e.message}"
        end
      end

      # Then delete VPCs
      unused_vpcs.each do |v|
        begin
          ec2.delete_vpc(vpc_id: v.vpc_id)
          puts "🗑️  Deleted VPC #{v.vpc_id}"
        rescue Aws::EC2::Errors::DependencyViolation => e
          puts "⚠️  Could not delete VPC #{v.vpc_id}. It may still have dependencies (like Internet Gateways or Route Tables) that must be removed manually."
        rescue => e
          puts "⚠️  Could not delete VPC #{v.vpc_id}: #{e.message}"
        end
      end
      puts "✅ Cleanup complete."
    else
      puts "❎ Cleanup aborted by user."
    end
  end
  def find_groups_with_open_port(ec2_client, port)
    open_groups = []
    ec2_client.describe_security_groups.security_groups.each do |sg|
      sg.ip_permissions.each do |perm|
        next unless perm.from_port == port && perm.to_port == port && perm.ip_protocol == "tcp"

        if perm.ip_ranges.any? { |range| range.cidr_ip == "0.0.0.0/0" }
          open_groups << { id: sg.group_id, name: sg.group_name }
          break
        end
      end
    end
    open_groups
  end

  desc "Manage SSH access (port 22). Actions: list, suspend, resume. Use force=true for non-interactive mode. ex: bundle exec rake 'aws:manage_ssh[suspend,staging.in,true]'"
  task :manage_ssh, [:action, :env_name, :force] do |t, args|
    # Manually invoke the environment task with the provided env_name
    Rake::Task['aws:environment'].reenable
    Rake::Task['aws:environment'].invoke(args[:env_name])

    action = args[:action] || "list"
    puts "🔑 Managing SSH access with action: #{action} for region #{ENV['AWS_REGION']}"
    ec2 = Aws::EC2::Client.new()

    case action
    when "list"
      puts "🔍 Finding security groups with SSH (port 22) open to 0.0.0.0/0..."
      open_groups = find_groups_with_open_port(ec2, 22)

      if open_groups.empty?
        puts "✅ No security groups with unrestricted SSH access found."
      else
        puts "⚠️  Found the following security groups with open SSH access:"
        open_groups.each do |sg|
          puts "- #{sg[:id]} (#{sg[:name]})"
        end
      end

    when "suspend"
      puts "🔍 Finding security groups with SSH open to suspend..."
      open_groups = find_groups_with_open_port(ec2, 22)

      if open_groups.empty?
        puts "✅ No security groups with unrestricted SSH access to suspend."
        next
      end

      puts "⚠️  The following security groups have SSH open to the world:"
      open_groups.each { |sg| puts "- #{sg[:id]} (#{sg[:name]})" }

      force = args[:force].to_s.downcase == 'true'
      confirmed = if force
                    true
                  else
                    print "❓ Do you want to suspend SSH access (move to port 22222) for these groups? (y/N): "
                    $stdin.gets.chomp.downcase == "y"
                  end

      if confirmed
        open_groups.each do |sg|
          begin
            ec2.revoke_security_group_ingress(group_id: sg[:id], ip_permissions: [{ ip_protocol: "tcp", from_port: 22, to_port: 22, ip_ranges: [{ cidr_ip: "0.0.0.0/0" }] }])
            ec2.authorize_security_group_ingress(group_id: sg[:id], ip_permissions: [{ ip_protocol: "tcp", from_port: 22222, to_port: 22222, ip_ranges: [{ cidr_ip: "0.0.0.0/0" }] }])
            puts "🔒 Suspended SSH for #{sg[:id]} (#{sg[:name]})"
          rescue => e
            puts "❌ Failed to suspend SSH for #{sg[:id]}: #{e.message}"
          end
        end
        puts "✅ SSH suspension complete."
      else
        puts "❎ Aborted by user."
      end

    when "resume"
      puts "🔍 Finding security groups with suspended SSH to resume..."
      suspended_groups = find_groups_with_open_port(ec2, 22222)

      if suspended_groups.empty?
        puts "✅ No security groups with suspended SSH access found."
        next
      end

      puts "⚠️  The following security groups have suspended SSH access (on port 22222):"
      suspended_groups.each { |sg| puts "- #{sg[:id]} (#{sg[:name]})" }

      force = args[:force].to_s.downcase == 'true'
      confirmed = if force
                    true
                  else
                    print "❓ Do you want to resume SSH access (move back to port 22) for these groups? (y/N): "
                    $stdin.gets.chomp.downcase == "y"
                  end

      if confirmed
        suspended_groups.each do |sg|
          begin
            ec2.revoke_security_group_ingress(group_id: sg[:id], ip_permissions: [{ ip_protocol: "tcp", from_port: 22222, to_port: 22222, ip_ranges: [{ cidr_ip: "0.0.0.0/0" }] }])
            ec2.authorize_security_group_ingress(group_id: sg[:id], ip_permissions: [{ ip_protocol: "tcp", from_port: 22, to_port: 22, ip_ranges: [{ cidr_ip: "0.0.0.0/0" }] }])
            puts "🔓 Resumed SSH for #{sg[:id]} (#{sg[:name]})"
          rescue => e
            puts "❌ Failed to resume SSH for #{sg[:id]}: #{e.message}"
          end
        end
        puts "✅ SSH resumption complete."
      else
        puts "❎ Aborted by user."
      end
    else
      puts "❌ Invalid action '#{action}'. Available actions: list, suspend, resume."
    end
  end
end