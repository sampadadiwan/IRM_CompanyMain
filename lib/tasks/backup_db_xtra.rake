# lib/tasks/xtrabackup.rake

require 'aws-sdk-s3'
require 'fileutils'

namespace :xtrabackup do
  module Helpers
    extend self

    def config(key, env_var)
      Rails.application.credentials.dig(*key) || ENV[env_var] || raise("Missing config for #{key.join('.')}")
    end

    def aws_region
      config(["AWS_S3_REGION"], "AWS_S3_REGION")
    end

    def s3_client
      @s3_client ||= Aws::S3::Client.new(
        access_key_id: aws_access_key_id,
        secret_access_key: aws_secret_access_key,
        region: aws_region
      )
    end

    def s3_resource
      @s3_resource ||= Aws::S3::Resource.new(client: s3_client)
    end

    def ensure_s3_bucket_exists
      bucket_name = s3_bucket
      bucket = s3_resource.buckets.find { |b| b.name == bucket_name }

      if bucket
        puts "S3 bucket #{bucket_name} already exists."
      else
        puts "Creating S3 bucket: #{bucket_name}"
        s3_resource.create_bucket({
                                    acl: "private",
                                    bucket: bucket_name,
                                    create_bucket_configuration: {
                                      location_constraint: aws_region
                                    }
                                  })
        puts "S3 bucket #{bucket_name} created successfully."
      end
    rescue StandardError => e
      abort("Failed to ensure S3 bucket exists: #{e.message}")
    end

    def mysql_user
      config(["DB_USER"], "DB_USER")
    end

    def mysql_password
      config(["DB_PASS"], "DB_PASS")
    end

    def aws_access_key_id
      config(["AWS_ACCESS_KEY_ID"], "AWS_ACCESS_KEY_ID")
    end

    def aws_secret_access_key
      config(["AWS_SECRET_ACCESS_KEY"], "AWS_SECRET_ACCESS_KEY")
    end

    def s3_bucket
      config(["AWS_S3_BUCKET"], "AWS_S3_BUCKET") + ".db-backup-xbcloud"
    end

    def xtrabackup_bin
      # config([:backups, :xtrabackup_bin], "XTRABACKUP_BIN")
      "xtrabackup"
    end

    def xbcloud_bin
      # config([:backups, :xbcloud_bin], "XBCLOUD_BIN")
      "xbcloud"
    end

    def backup_target_dir
      "/tmp/backup/full_#{Time.now.strftime('%Y-%m-%d_%H-%M-%S')}"
    end
  end

  desc "Run the xtrabackup script with environment variables set from Rails credentials and .env"
  task generate_backup_script: :environment do
    # Path to the original and temporary script
    original_script_path = Rails.root.join("lib/tasks/db_backup_xtra.sh")
    temp_script_path = Rails.root.join('tmp', "db_backup_xtra_#{Rails.env}.sh")
    puts "Generating backup script from #{original_script_path} to #{temp_script_path}"

    # Read the original script content
    script_content = File.read(original_script_path)

    # Replace placeholders with credentials
    backups = Dr::BackupBucket.here
    script_content.gsub!('__BUCKET__', backups.bucket)
    script_content.gsub!('__AWS_REGION__', backups.region)
    script_content.gsub!('__AWS_ACCESS_KEY_ID__', Rails.application.credentials.dig("AWS_ACCESS_KEY_ID").to_s)
    script_content.gsub!('__AWS_SECRET_ACCESS_KEY__', Rails.application.credentials.dig("AWS_SECRET_ACCESS_KEY").to_s)
    script_content.gsub!('__MYSQL_PASSWORD__', Rails.application.credentials.dig("DB_PASS").to_s)
    script_content.gsub!('__MYSQL_USER__', Rails.application.credentials.dig("DB_USER").to_s)
    # Database name from CONFIG, not from a live connection: during DR this
    # runs BEFORE the restore, against a virgin MySQL with no database yet —
    # `connection.current_database` raised NoDatabaseError there (found on the
    # first truly-fresh-AMI drill, 2026-07-10; earlier runs were masked by an
    # empty IRM_<env> that pre-SKIP_MIGRATE deploys had accidentally created).
    script_content.gsub!('__DATABASE_NAME__', ActiveRecord::Base.connection_db_config.database)

    # Write the modified content to a temporary script
    File.write(temp_script_path, script_content)
    FileUtils.chmod(0o755, temp_script_path)

    puts "Temporary script created at #{temp_script_path}"

    # Execute the temporary script
    # puts "Executing temporary script: #{temp_script_path} #{command}"
    # system("#{temp_script_path} #{command}")

    # # Clean up the temporary script
    # FileUtils.rm(temp_script_path)
  end

  desc "Prepare AWS ENV vars"
  task :setup_env do
    ENV["AWS_ACCESS_KEY_ID"]     = Helpers.aws_access_key_id
    ENV["AWS_SECRET_ACCESS_KEY"] = Helpers.aws_secret_access_key
    ENV["AWS_REGION"]            = Helpers.aws_region
  end

  # Seeds the SSM parameters the baked backup script reads at runtime (see
  # db_backup_xtra.sh + db_redis_es.ami.pkr.hcl). SSM parameters are REGIONAL:
  # run once per region that hosts DB instances — including the DR region, so
  # a recovered DB server finds its config without any manual seeding mid-DR.
  # Idempotent: --overwrite updates values in place (rotation = re-run).
  # ex: rake "xtrabackup:seed_ssm_params[production.in, ap-south-1]"
  #     rake "xtrabackup:seed_ssm_params[production.in, ap-south-2]"   # DR region
  desc "Seed SSM Parameter Store with DB backup config for baked AMIs (run per region)"
  task :seed_ssm_params, [:env_name, :region] => :environment do |t, args|
    require 'open3'

    env_name = args[:env_name] or raise "env_name required, e.g. production.in"
    region   = args[:region] || ENV["AWS_REGION"] or raise "region required, e.g. ap-south-1"

    # Load the env-specific .env + AWS SDK credentials (same mechanism as the
    # other aws:* tasks use)
    Rake::Task['aws:environment'].reenable
    Rake::Task['aws:environment'].invoke(env_name)

    # Decrypt the env-specific credentials pair (e.g. production.in.yml.enc) —
    # Rails.application.credentials would be the *current* RAILS_ENV's, which is
    # not necessarily the environment we are seeding for.
    creds = Rails.application.encrypted(
      Rails.root.join("config", "credentials", "#{env_name}.yml.enc"),
      key_path: Rails.root.join("config", "credentials", "#{env_name}.key")
    )

    rails_env = env_name.split(".").first # production.in -> production
    prefix = "/irm/#{rails_env}/db_backup"

    # Where a database running in this region sends its backups: a recovery region has its own bucket
    backups = Dr::BackupBucket.for_region(region, site_name: env_name)
    params = {
      "mysql_user"    => creds[:DB_USER] || ENV.fetch("DB_USER"),
      "mysql_password" => creds[:DB_PASS] || ENV.fetch("DB_PASS"),
      "bucket"        => backups.bucket,
      "bucket_region" => backups.region,
      "database_name" => "IRM_#{rails_env}"
    }

    params.each do |key, value|
      raise "Empty value for #{prefix}/#{key} — check credentials/.env for #{env_name}" if value.to_s.empty?

      put_backup_setting(prefix, key, value, region)
    end

    puts "🎉 SSM backup config seeded for #{env_name} in #{region}."
  end

  def put_backup_setting(prefix, key, value, region)
    # Argument-array form: the secret never passes through a shell
    _out, err, status = Open3.capture3(
      "aws", "ssm", "put-parameter",
      "--name", "#{prefix}/#{key}",
      "--value", value.to_s,
      "--type", "SecureString",
      "--overwrite",
      "--region", region
    )
    raise "Failed to seed #{prefix}/#{key} in #{region}: #{err}" unless status.success?

    puts "✅ Seeded #{prefix}/#{key} (#{region})" # value deliberately not printed
  end

  # Prepares, long before any outage, the bucket a recovered site sends its own backups to
  # (config/regions.yml `backups`), and points the recovery region's stored setting at it for good.
  # Drills are not affected: a restore names its bucket, and a drill never starts backups.
  # Safe to run again. Merge the code that reads `backups` first: without it, a restore by hand
  # that names no bucket would look for a backup in this empty one.
  #
  #   bundle exec rake "xtrabackup:provision_recovery_bucket[production.in]"             # dry run
  #   EXECUTE=1 bundle exec rake "xtrabackup:provision_recovery_bucket[production.in]"
  desc "Create the recovery region's bucket for new backups and point its setting there (dry run; EXECUTE=1)"
  task :provision_recovery_bucket, [:env_name] do |_t, args|
    require "aws-sdk-s3"
    env_name = args[:env_name] or raise "env_name required, e.g. production.in"
    Rake::Task["aws:environment"].reenable
    Rake::Task["aws:environment"].invoke(env_name)

    site = YAML.safe_load_file(AppRegion::CONFIG).fetch(env_name)
    region, entry = site["regions"].find { |name, values| name != site["home"] && values["backups"] }
    raise "config/regions.yml lists no `backups` for a recovery region of #{env_name}" unless region

    account = env_name.split(".").first
    caller_account = Aws::STS::Client.new(region: region).get_caller_identity.account
    raise "Credentials are for AWS account #{caller_account}, not #{account}'s" unless caller_account == PULUMI_STATE_ACCOUNTS.fetch(account)

    bucket = entry["backups"]
    prefix = "/irm/#{account}/db_backup"
    now = %w[bucket bucket_region].map do |key|
      Open3.capture3("aws", "ssm", "get-parameter", "--name", "#{prefix}/#{key}", "--with-decryption", "--region", region,
                     "--query", "Parameter.Value", "--output", "text").first.strip
    end
    puts "→ #{env_name}: a site recovered in #{region} will send its backups to s3://#{bucket}"
    puts "  Stored setting now: #{now.first} (#{now.last})"
    next puts("ℹ️  Dry run — nothing created or changed. Re-run with EXECUTE=1.") unless ENV["EXECUTE"] == "1"

    client = Aws::S3::Client.new(region: region)
    s3_ensure_bucket!(client: client, bucket: bucket, region: region)
    ensure_lifecycle!(client: client, bucket: bucket, days: ENV.fetch("DB_BACKUP_RETENTION_DAYS", "180").to_i)

    # Prove it stores and returns a file BEFORE anything is pointed at it; the test file is removed
    # for good (by version), so the bucket stays empty
    key = "setup-test/#{Time.now.utc.strftime('%Y%m%d%H%M%S')}"
    version = client.put_object(bucket: bucket, key: key, body: key).version_id
    raise "s3://#{bucket} did not return the test file it was given" unless client.get_object(bucket: bucket, key: key).body.read == key

    client.delete_object(bucket: bucket, key: key, version_id: version)
    puts "✅ A test file was stored, read back and removed"

    put_backup_setting(prefix, "bucket", bucket, region)
    put_backup_setting(prefix, "bucket_region", region, region)
    puts "ℹ️  To undo the setting: put back #{now.first} and #{now.last}"
  end

  # Retention cleanup for the xtrabackup S3 buckets, runnable by hand or from
  # cron. Belt-and-braces alongside the lifecycle rules that
  # rake aws:provision_s3_buckets applies — ensure_lifecycle! there is
  # deliberately "never clobbers", so a bucket that already carried ANY
  # lifecycle config never received the retention rule, which is exactly how
  # snapshots pile up unbounded.
  #
  # Chain-safety: each incremental is CUMULATIVE against the last full backup
  # (incr_backup in db_backup_xtra.sh reads its starting LSN from $LSNDIR,
  # which only full_backup writes; restore_latest_chain applies only the
  # newest incr). A restore chain is therefore "one full + any one incr taken
  # after it". We keep every full inside the retention window PLUS the newest
  # full at-or-before the cutoff (the retention window almost never opens
  # exactly at a full, so that straddling full is the base of the oldest
  # in-window incrementals — deleting it would orphan them). We then delete
  # only prefixes that BOTH sort lexically before that oldest kept full AND
  # are past the retention window — nothing a kept full depends on is ever
  # removed, no retained incr loses its base, and nothing newer than
  # retention_days is ever deleted (age is a hard floor). Net effect:
  # retention is "at least N days", reaching up to one full-interval further back.
  #
  # The buckets are versioned (required for replication), so a plain delete
  # would only add delete markers and the bytes would keep billing as
  # noncurrent versions. This task deletes SPECIFIC VERSION IDS (and delete
  # markers), which removes the data permanently and immediately.
  #
  # DRY RUN by default — set CONFIRM=1 to actually delete.
  #   rake "xtrabackup:cleanup_old_backups[production.in]"              # report only
  #   CONFIRM=1 rake "xtrabackup:cleanup_old_backups[production.in]"    # delete
  # Tunables (env vars):
  #   DB_BACKUP_RETENTION_DAYS  keep fulls newer than this (default 180, same
  #                             default as the lifecycle rule in aws.rake)
  #   DB_BACKUP_MIN_KEEP_FULLS  always keep at least this many fulls even if
  #                             they exceed retention (default 60 — fulls are
  #                             nightly, so ≈ the last 60 days of restore points)
  #   VERBOSE=1                 itemize kept fulls and (in dry run) each
  #                             deletable prefix; default output is stats-only
  #   SKIP_REPLICA=1            clean only the primary-region bucket. Deletes
  #                             do NOT replicate (delete_marker_replication is
  #                             disabled by design), so by default the replica
  #                             bucket is cleaned with the same policy.
  desc "Delete xtrabackup S3 backups older than the retention window (dry run unless CONFIRM=1)"
  task :cleanup_old_backups, [:env_name] => :environment do |t, args|
    require "aws-sdk-s3"

    env_name = args[:env_name] or raise "env_name required, e.g. production.in"
    Rake::Task['aws:environment'].reenable
    Rake::Task['aws:environment'].invoke(env_name)

    retention_days = ENV.fetch("DB_BACKUP_RETENTION_DAYS", "180").to_i
    min_keep_fulls = ENV.fetch("DB_BACKUP_MIN_KEEP_FULLS", "60").to_i
    execute        = ENV["CONFIRM"] == "1"
    raise "DB_BACKUP_RETENTION_DAYS must be positive" unless retention_days.positive?
    raise "DB_BACKUP_MIN_KEEP_FULLS must be at least 1" unless min_keep_fulls >= 1

    # Same bucket naming/region resolution as aws:provision_s3_buckets — the
    # two tasks must always target the same buckets.
    source_region = ENV.fetch("AWS_S3_REGION")
    targets = [
      { bucket: "#{ENV.fetch('AWS_S3_BUCKET')}-backup-xtra", region: source_region }
    ]
    unless ENV["SKIP_REPLICA"] == "1"
      # AWS_S3_BUCKET_REPLICA is REQUIRED here (same loud KeyError as
      # provisioning): a silent fallback would let a missing/typo'd env var
      # quietly skip the replica bucket, which — since deletes and lifecycle
      # actions never replicate — would then grow unbounded with green output.
      # Envs without a replica must say so explicitly via SKIP_REPLICA=1.
      replica_bucket = ENV.fetch("AWS_S3_BUCKET_REPLICA_XTRA") { "#{ENV.fetch('AWS_S3_BUCKET_REPLICA')}-backup-xtra" }
      replica_region = ENV.fetch("AWS_S3_REPLICA_REGION", source_region)
      if replica_bucket == targets.first[:bucket]
        # Staging sets replica == source — one bucket; announce rather than silently dedup
        puts "ℹ️  Replica bucket equals the source bucket — cleaning a single bucket."
      else
        targets << { bucket: replica_bucket, region: replica_region }
      end
    end

    # A backup prefix looks like "2026-08-31_230000-full/" or "...-incr/" —
    # TIMESTAMP is `date +%F_%H%M%S` run IN UTC on the DB hosts (same parsing
    # concern DbBackupFreshnessJob handles with an explicit UTC zone). The
    # cutoff is therefore computed in UTC and compared LEXICALLY: zero-padded
    # timestamps sort chronologically, so string compares are exact, immune to
    # the rake host's timezone (the app TZ is IST — Time.strptime here would
    # judge every snapshot ~5.5h older than it is, firing permanent deletes
    # early), and cannot crash on a calendar-invalid junk name.
    backup_prefix_re = /\A(\d{4}-\d{2}-\d{2}_\d{6})-(full|incr)\/\z/
    cutoff_key = (Time.now.utc - (retention_days * 86_400)).strftime("%Y-%m-%d_%H%M%S")

    failures = []
    targets.each do |target|
      client = Aws::S3::Client.new(region: target[:region])
      puts "\n📦 Bucket: #{target[:bucket]} (#{target[:region]})"

      # The S3 lifecycle rule is the OTHER retention enforcer and acts
      # server-side regardless of what this task decides. ensure_lifecycle! in
      # aws.rake never overwrites an existing config, so a bucket provisioned
      # under the old 90d default still expires backups at 90d — 30 days
      # short of the retention promised here. Detect and shout (read-only).
      begin
        lc_rules = client.get_bucket_lifecycle_configuration(bucket: target[:bucket]).rules
        min_expiry = lc_rules.select { |r| r.status == "Enabled" }.filter_map { |r| r.expiration&.days }.min
        if min_expiry && min_expiry < retention_days
          puts "  🚨 Bucket lifecycle expires backups after #{min_expiry}d — SHORTER than the #{retention_days}d retained here."
          puts "     S3 keeps deleting at #{min_expiry}d until the rule is updated (aws:provision_s3_buckets never overwrites existing rules)."
        end
      rescue Aws::S3::Errors::NoSuchLifecycleConfiguration
        puts "  ℹ️  No lifecycle configuration on this bucket — this task is the only retention enforcement."
      end

      # Enumerate top-level backup prefixes (one per full/incr snapshot).
      # list_object_versions rather than list_objects_v2: on a versioned
      # bucket the latter sees only CURRENT versions, so a prefix whose
      # objects were already expired/deleted (delete marker current) would be
      # invisible — exactly the noncurrent bytes this task exists to reclaim.
      prefixes = []
      client.list_object_versions(bucket: target[:bucket], delimiter: "/").each do |page|
        prefixes.concat(page.common_prefixes.map(&:prefix))
      end
      prefixes.uniq!

      known = prefixes.select { |p| p.match?(backup_prefix_re) }.sort
      (prefixes - known).each { |p| puts "  ⚠️  Skipping unrecognized prefix (left untouched): #{p}" }

      fulls = known.select { |p| p.end_with?("-full/") }
      if fulls.empty?
        puts "  ⚠️  No full backups found — nothing deleted (refusing to touch a bucket with no restorable chain)."
        next
      end

      # Fulls to keep: everything inside the retention window PLUS the newest
      # full at-or-before the cutoff — the "straddle" full. The oldest
      # in-window incrementals are based on it (the window almost never opens
      # exactly at a full), so deleting it would orphan restore points inside
      # the advertised retention. Never fewer than min_keep_fulls total
      # (protects a bucket where backups stopped running — old snapshots are
      # all we have, so age alone must not delete the last ones).
      in_window_fulls = fulls.select { |p| p[backup_prefix_re, 1] >= cutoff_key }
      straddle_full   = fulls.select { |p| p[backup_prefix_re, 1] < cutoff_key }.last
      kept_fulls = ([straddle_full] + in_window_fulls).compact
      kept_fulls = fulls.last(min_keep_fulls) if kept_fulls.size < min_keep_fulls

      # A snapshot is deleted only when BOTH hold:
      #   1. it sorts before the oldest kept full (chain-safety — nothing a
      #      kept full depends on is ever removed), AND
      #   2. its timestamp is past the retention window (age).
      # With the straddle full kept, everything before oldest_kept is normally
      # also aged out, so young_orphans is non-empty only when a base full is
      # GENUINELY missing from the bucket (deleted by an old lifecycle rule or
      # by hand) — those in-window-but-unrestorable incrs are still retained:
      # age is a hard floor, and they age out naturally on later runs.
      oldest_kept = kept_fulls.first
      deletable     = known.select { |p| p < oldest_kept && p[backup_prefix_re, 1] < cutoff_key }
      young_orphans = known.select { |p| p < oldest_kept && p[backup_prefix_re, 1] >= cutoff_key }

      # Itemized listings are opt-in (VERBOSE=1): the stats block below is the
      # default report. Kept incrs are only ever summarized by count even in
      # verbose mode (48/day × 120d ≈ thousands of lines).
      verbose = ENV["VERBOSE"] == "1"
      kept_incrs = known.count { |p| p.end_with?("-incr/") && p >= oldest_kept }
      puts "  Keeping #{kept_fulls.size} of #{fulls.size} full(s) + #{kept_incrs} incremental(s) after the oldest kept full."
      if verbose
        kept_fulls.each do |p|
          reason = if p == straddle_full
                     "base full for the oldest in-window incrs (straddles the #{retention_days}d cutoff)"
                   elsif p[backup_prefix_re, 1] >= cutoff_key
                     "within #{retention_days}d retention"
                   else
                     "min-keep floor (newest #{min_keep_fulls} fulls)"
                   end
          puts "    ✔ #{p.chomp('/')}  (#{reason})"
        end
      end
      if young_orphans.any?
        puts "  ⚠️  #{young_orphans.size} orphaned snapshot(s) within #{retention_days}d retained (their base full no longer " \
             "exists in the bucket — unrestorable, but age is a hard floor; they age out on later runs):"
        puts "       first: #{young_orphans.first.chomp('/')}"
        puts "       last:  #{young_orphans.last.chomp('/')}"
      end
      # At-a-glance stats: how many snapshots survive vs go, and the exact
      # boundaries of each range (first/last name), so the retention window is
      # verifiable from the summary alone without scanning the itemized lists.
      retained = known - deletable
      puts "  📊 Stats:"
      puts "     Retained: #{retained.size} snapshot(s)"
      puts "       first: #{retained.first.chomp('/')}"
      puts "       last:  #{retained.last.chomp('/')}"
      if deletable.empty?
        puts "     To delete: 0 snapshot(s)"
        puts "  ✅ Nothing older than the kept chain — no cleanup needed."
        next
      end
      puts "     To delete: #{deletable.size} snapshot(s)"
      puts "       first: #{deletable.first.chomp('/')}"
      puts "       last:  #{deletable.last.chomp('/')}"

      # Sizing needs one paginated list_object_versions per prefix (~2k
      # versions each) — over a year's backlog that is tens of thousands of
      # sequential S3 calls. A plain dry run therefore reports counts only and
      # skips the version walk entirely; sizes appear under VERBOSE=1 (slow)
      # or during the real deletion, where the walk is needed anyway.
      unless execute || verbose
        puts "  ℹ️  Sizes not computed (needs one S3 listing per prefix — set VERBOSE=1 to size, slow on big backlogs)."
        puts "  ℹ️  Dry run — re-run with CONFIRM=1 to delete."
        next
      end

      puts "  #{execute ? 'Deleting' : 'Sizing (dry run)'} #{deletable.size} snapshot prefix(es):"

      total_bytes = 0
      total_objects = 0
      deletable.each_with_index do |prefix, idx|
        # Collect every version + delete marker under the prefix so the bytes
        # are actually freed (versioned bucket — see header comment).
        versions = []
        prefix_bytes = 0
        client.list_object_versions(bucket: target[:bucket], prefix: prefix).each do |page|
          page.versions.each do |v|
            versions << { key: v.key, version_id: v.version_id }
            prefix_bytes += v.size.to_i
          end
          page.delete_markers.each { |m| versions << { key: m.key, version_id: m.version_id } }
        end
        total_bytes += prefix_bytes
        total_objects += versions.size

        # Everything deletable is past retention AND before the oldest kept
        # full (both enforced above), so a single reason label suffices. The
        # [i/N] counter doubles as a progress indicator on long backlogs.
        # Age is display-only (selection stays lexical): date part vs today's
        # UTC date, tolerant of a calendar-invalid name (shows "?").
        age_days = begin
          (Time.now.utc.to_date - Date.parse(prefix[0, 10])).to_i
        rescue ArgumentError
          "?"
        end
        puts format("    %s [%d/%d] %-32s %10.2f GB in %d object versions  (aged %sd — older than %dd)",
                    execute ? "🗑" : "•", idx + 1, deletable.size, prefix.chomp("/"),
                    prefix_bytes / 1024.0**3, versions.size, age_days, retention_days)
        next unless execute

        # delete_objects caps at 1000 keys per request
        versions.each_slice(1000) do |batch|
          resp = client.delete_objects(bucket: target[:bucket],
                                       delete: { objects: batch, quiet: true })
          # quiet mode returns only failures — surface them instead of moving on
          resp.errors.first(10).each { |e| puts "      ❌ #{e.key} (#{e.version_id}): #{e.code} #{e.message}" }
          if resp.errors.any?
            # State progress before bailing: deletions run oldest-first, so
            # everything up to this prefix is fully gone and a re-run resumes
            # here; only THIS prefix may be left partially deleted.
            puts format("  ⚠️  Progress before failure: removed %.2f GB / %d object versions; prefix '%s' is PARTIALLY deleted.",
                        total_bytes / 1024.0**3, total_objects, prefix.chomp("/"))
            raise "#{resp.errors.size} delete failures in #{prefix} (first error: #{resp.errors.first.code})"
          end
        end
      end

      verb = execute ? "Deleted" : "Would delete"
      puts format("  %s %s %.2f GB across %d object versions.", execute ? "✅" : "🔍", verb.downcase, total_bytes / 1024.0**3, total_objects)
      puts "  ℹ️  Dry run — re-run with CONFIRM=1 to delete." unless execute
    rescue StandardError => e
      # Isolate failures per bucket: a throttle, permission error, or missing
      # bucket on the primary must not silently skip the replica (or vice
      # versa). Partial deletion progress is safe — oldest-first order means a
      # re-run simply continues where this one stopped.
      failures << "#{target[:bucket]}: #{e.class}: #{e.message}"
      puts "  ❌ Aborted cleaning #{target[:bucket]}: #{e.class}: #{e.message}"
    end

    # Non-zero exit so cron/CI notices, but only after every bucket had its turn.
    raise "Cleanup failed for #{failures.size} bucket(s):\n  #{failures.join("\n  ")}" if failures.any?
  end
end


# ---------------------------------------------------------------------------
# Upload format switch — "xbcloud" (one S3 object per xbstream chunk, the
# original) or "single" (one object per backup). Why it exists and what each
# format looks like: "Upload format" at the top of lib/tasks/db_backup_xtra.sh.
#
# Two kinds of backup writer run on DB boxes, and both are handled:
#   live writer  — the long-lived box's /home/ubuntu/backup_db.sh, an OLDER
#                  generated copy of db_backup_xtra.sh run from the ubuntu
#                  crontab. The switch block is PATCHED into it in place (only
#                  that block + its 5 upload/download lines; nothing else in the
#                  live writer changes). It reads /etc/irm-backup-upload-format.
#   baked script — /usr/local/bin/db_backup_xtra.sh on DR-built boxes (config
#                  from SSM). The repo copy is installed. It reads SSM
#                  /irm/<env>/db_backup/upload_format.
# upload_format writes BOTH places, so one command flips whichever is writing.
#
# Rollout:
#   1. rake "xtrabackup:install_format_switch[staging.in]"            # dry run
#      EXECUTE=1 rake "xtrabackup:install_format_switch[staging.in]"  # patch/install
#   2. EXECUTE=1 rake "xtrabackup:upload_format[staging.in,single]"   # turn on
#      (refuses unless every writer on every DB box can restore both formats)
#   3. Switch back any time — the next cron tick uploads the old way; backups
#      already written as one object stay restorable (restores detect each
#      backup's format and never read the switch):
#      EXECUTE=1 rake "xtrabackup:upload_format[staging.in,xbcloud]"
#   Show state (read-only): rake "xtrabackup:upload_format[staging.in]"
#
# Reaches the DB boxes through an app server, like ops:data_box_limits
# (dbx_remote). Account-checked against DR_ASSESS_ENVIRONMENTS first.
# ---------------------------------------------------------------------------

XB_FORMATS = %w[single xbcloud].freeze
XB_SCRIPT_REPO_PATH = "lib/tasks/db_backup_xtra.sh".freeze
XB_LIVE_FLAG_PATH = "/etc/irm-backup-upload-format".freeze
XB_BLOCK_START = "# >>> upload-format switch >>>\n".freeze
XB_BLOCK_END = "# <<< upload-format switch <<<\n".freeze

# The live writer's exact upload/download lines and what each becomes,
# [old, new, expected count]. Checked against staging's May 2026 copy; a live
# writer whose lines differ is refused (STATE=anchor_mismatch), never guessed at.
XB_LIVE_ANCHORS = [
  [%(    cat "${backup_file}" | xbcloud "${XB_ARGS[@]}" put "$FULL_NAME" 2>&1\n),
   %(    upload_backup "${backup_file}" "$FULL_NAME"\n), 1],
  [%(        cat "${incr_backup_file}" | xbcloud "${XB_ARGS[@]}" put "$INCR_NAME" 2>&1\n),
   %(        upload_backup "${incr_backup_file}" "$INCR_NAME"\n), 2],
  [%(  retry 3 xbcloud "${XB_ARGS[@]}" get "$key" | xbstream -x -C "$dir"\n),
   %(  fetch_backup "$key" "$dir"\n), 1],
  [%(  retry 3 xbcloud "${XB_ARGS[@]}" get "$key" \\\n    | xbstream -x -C "$incr_tmp_dir"\n),
   %(  fetch_backup "$key" "$incr_tmp_dir"\n), 1]
].freeze

# The switch block as it appears in the repo script (markers included).
def xb_repo_block
  script = Rails.root.join(XB_SCRIPT_REPO_PATH).read
  start = script.index(XB_BLOCK_START) or abort "❌ #{XB_SCRIPT_REPO_PATH} has no '#{XB_BLOCK_START.strip}' block"
  script[start...(script.index(XB_BLOCK_END, start) + XB_BLOCK_END.size)]
end

# The block for a LIVE writer: the repo block plus one line that reads the
# switch from the box's flag file (an explicit env value still wins, for a
# manual one-off run).
def xb_live_block
  xb_repo_block.sub(XB_BLOCK_START, XB_BLOCK_START +
    "# Live writer: the switch is the one word in #{XB_LIVE_FLAG_PATH} (rake xtrabackup:upload_format)\n" \
    "BACKUP_UPLOAD_FORMAT=\"${BACKUP_UPLOAD_FORMAT:-$(cat #{XB_LIVE_FLAG_PATH} 2>/dev/null || true)}\"\n")
end

# The SSM parameter the baked script reads. Per rails env; SSM is regional,
# so production.in and production.us never share a value.
def xb_format_param(env_name)
  "/irm/#{env_name.split('.').first}/db_backup/upload_format"
end

# Current SSM value in <region>, or nil when unset (= xbcloud).
def xb_format_read(name, region)
  out, err, status = Open3.capture3("aws", "ssm", "get-parameter", "--name", name,
                                    "--query", "Parameter.Value", "--output", "text", "--region", region)
  return out.strip if status.success?
  return nil if err.include?("ParameterNotFound")

  abort "❌ Could not read #{name} in #{region}: #{err.strip.lines.first}"
end

# Env + account guard + the SSH route to the DB boxes. Returns
# { env:, hosts: [[role, host], ...], run_on: ->(host) { ->(script) { ... } } }.
def xb_db_box_context(env_name)
  # 1. Environment and account: nothing is touched if the keys belong elsewhere
  env = dr_assess_resolve_env(env_name)
  dr_account_guard!(env)

  # 2. The DB boxes: primary and replica, from this env's credentials
  creds = Rails.application.encrypted(Rails.root.join("config/credentials/#{env_name}.yml.enc"),
                                      key_path: Rails.root.join("config/credentials/#{env_name}.key"))
  hosts = [["primary", creds[:DB_HOST].to_s], ["replica", creds[:DB_HOST_REPLICA].to_s]]
          .reject { |_role, host| host.empty? }.uniq { |_role, host| host }
  abort "❌ No DB_HOST in config/credentials/#{env_name}.yml.enc. Nothing touched." if hosts.empty?

  # 3. The route in: first app server in the stage file that answers SSH
  cap_key = dr_assess_cap_key(env[:deploy_file])
  app_ips = File.read(env[:deploy_file]).scan(Dr::DrillTeardown::SERVER_LINE).flatten.uniq
  app_host = dr_fix_live_app_host(app_ips, cap_key) or abort "❌ No app server in #{env[:deploy_file].basename} answers SSH. Nothing touched."
  abort "❌ KEYNAME is not set in .env.#{env_name}. Nothing touched." if env[:db_keyname].empty?
  ctx = { app_host: app_host, cap_key: cap_key, keyname: env[:db_keyname] }
  puts "🔌 via app server #{app_host}"

  { env: env, hosts: hosts, run_on: ->(host) { ->(script, timeout: 30) { dbx_remote(ctx, host, script, timeout: timeout) } } }
end

# Read-only look at one DB box: which writers it has and whether each already
# carries the switch. Never prints file contents (a live writer has
# credentials inlined).
def xb_inspect_box(run)
  marker = XB_BLOCK_START.strip
  out = run.call(<<~BASH)
    # Live writers: every backup_db.sh-style script named in the ubuntu or root crontab
    live=$( { crontab -l 2>/dev/null; sudo crontab -l 2>/dev/null; } | grep -v '^#' | grep -oE '[^ ]*backup_db[^ ]*\\.sh' | sort -u | tr '\\n' ' ')
    echo "LIVE=$live"
    for f in $live; do
      echo "LIVE_AWARE[$f]=$(grep -qF '#{marker}' "$f" 2>/dev/null && echo yes || echo no)"
    done
    b=#{Dr::BackupSchedule::SCRIPT_PATH}
    echo "BAKED_SHA=$(sudo sha256sum $b 2>/dev/null | cut -d' ' -f1)"
    echo "BAKED_AWARE=$(sudo grep -qF '#{marker}' $b 2>/dev/null && echo yes || echo no)"
    echo "SSM_PREFIX=$(sudo bash -c '. /etc/db_backup.env 2>/dev/null; echo "${SSM_PREFIX:-}"')"
    echo "FLAG=$(cat #{XB_LIVE_FLAG_PATH} 2>/dev/null)"
    echo "BUSY=$(pgrep -f '(backup_db|db_backup_xtra)[^ ]*\\.sh (full|incr|restore)' >/dev/null && echo yes || echo no)"
  BASH
  # KEY=value lines only — ignore anything else the SSH hop prints
  h = out.lines.filter_map { |l| l.strip.split("=", 2) if l.include?("=") }.to_h
  live = h["LIVE"].to_s.split
  { live: live.index_with { |f| h["LIVE_AWARE[#{f}]"] == "yes" },
    baked_sha: h["BAKED_SHA"].to_s, baked_aware: h["BAKED_AWARE"] == "yes",
    ssm_prefix: h["SSM_PREFIX"].to_s, flag: h["FLAG"].to_s, busy: h["BUSY"] == "yes" }
end

# Every writer on the box can restore both formats (a box with no writer passes).
def xb_box_ready?(box)
  box[:live].values.all? && (box[:baked_sha].empty? || box[:baked_aware])
end

# Patches the switch block into one live writer, ON the box (the script holds
# credentials, so it never leaves the box). python3 does exact-string edits:
#   first time — swaps the 5 anchored lines, inserts the block before
#                restore_full(), refuses if any anchor count is off;
#   later      — replaces just the block between its markers.
# Keeps the untouched original once as <file>.pre-format-switch and the last
# version as <file>.prev; bash -n before an atomic rename (a cron run that
# starts meanwhile reads the whole old or the whole new file). Prints STATE=...
def xb_patch_live(run, path, execute:)
  anchors = Base64.strict_encode64(JSON.generate(XB_LIVE_ANCHORS))
  block = Base64.strict_encode64(xb_live_block)
  run.call(<<~BASH, timeout: 60)
    set -euo pipefail
    if [ "#{execute ? 1 : 0}" = 1 ] && pgrep -f '(backup_db|db_backup_xtra)[^ ]*\\.sh (full|incr|restore)' >/dev/null; then echo "STATE=busy"; exit 0; fi
    python3 - '#{path}' '#{anchors}' '#{block}' '#{execute ? 'apply' : 'check'}' <<'PY'
    import base64, json, os, shutil, subprocess, sys, tempfile
    path, anchors, block, mode = sys.argv[1], json.loads(base64.b64decode(sys.argv[2])), base64.b64decode(sys.argv[3]).decode(), sys.argv[4]
    START, END = "#{XB_BLOCK_START.strip}\\n", "#{XB_BLOCK_END.strip}\\n"
    s = open(path).read()
    # 1. Already patched: compare / refresh just the block
    if START in s:
        i = s.index(START); j = s.index(END, i) + len(END)
        if s[i:j] == block:
            print("STATE=current"); sys.exit(0)
        new, state = s[:i] + block + s[j:], "update"
    # 2. First patch: every anchor exactly as often as expected, then the block
    else:
        new = s
        for old, repl, n in anchors:
            c = new.count(old)
            if c != n:
                print("STATE=anchor_mismatch %r found %d, expected %d" % (old.strip()[:70], c, n)); sys.exit(0)
            new = new.replace(old, repl)
        if new.count("\\nrestore_full() {") != 1:
            print("STATE=anchor_mismatch restore_full() not found exactly once"); sys.exit(0)
        k = new.index("\\nrestore_full() {") + 1
        new, state = new[:k] + block + "\\n" + new[k:], "patch"
    # 3. The result must parse before it can replace anything
    fd, tmp = tempfile.mkstemp(dir=os.path.dirname(path), prefix=".backup_db.")
    os.write(fd, new.encode()); os.close(fd)
    if subprocess.run(["bash", "-n", tmp]).returncode != 0:
        os.unlink(tmp); print("STATE=syntax_error"); sys.exit(0)
    if mode != "apply":
        os.unlink(tmp); print("STATE=would_" + state); sys.exit(0)
    # 4. Keep copies, then rename into place with the original's mode
    if not os.path.exists(path + ".pre-format-switch"):
        shutil.copy2(path, path + ".pre-format-switch")
    shutil.copy2(path, path + ".prev")
    os.chmod(tmp, os.stat(path).st_mode & 0o7777)
    os.replace(tmp, path)
    print("STATE=" + {"patch": "patched", "update": "updated"}[state])
    PY
  BASH
end

namespace :xtrabackup do
  desc "Patch/install the upload-format switch into every DB box's backup writer (dry run; EXECUTE=1 applies)"
  task :install_format_switch, [:env_name] => :environment do |_t, args|
    require "base64"
    require "digest"
    require "json"
    require "open3"
    require "zlib"
    env_name = args[:env_name].to_s
    abort "Usage: rake \"xtrabackup:install_format_switch[staging.in]\" — #{DR_ASSESS_ENVIRONMENTS.keys.join(', ')}" unless DR_ASSESS_ENVIRONMENTS.key?(env_name)
    execute = ENV["EXECUTE"] == "1"
    puts "\n📦 Upload-format switch · #{env_name} · #{execute ? 'EXECUTE' : 'dry run'}"

    # 1. The repo script: must be the secret-free baked form and carry the block
    script = Rails.root.join(XB_SCRIPT_REPO_PATH).read
    abort "❌ #{XB_SCRIPT_REPO_PATH} is not the baked form (no #{Dr::BackupSchedule::BAKED_PLACEHOLDER})." unless script.include?(Dr::BackupSchedule::BAKED_PLACEHOLDER)
    sha = Digest::SHA256.hexdigest(script)
    xb_repo_block # aborts when the markers are missing

    ctx = xb_db_box_context(env_name)
    failures = []
    flags = [] # each box's switch value, for the closing line

    ctx[:hosts].each do |role, host|
      run = ctx[:run_on].call(host)
      box = xb_inspect_box(run)
      flags << (box[:flag].presence || "xbcloud")
      puts "\n🖥  #{host} (#{role})"
      puts "   ⚠️  a backup is running now — EXECUTE would wait for the next run; retry in a few minutes" if box[:busy]
      puts "   no backup writer on this box — nothing to do" if box[:live].empty? && box[:baked_sha].empty?

      # 2. Live writers (crontab backup_db.sh): patch the block in, on the box
      box[:live].each_key do |path|
        out = xb_patch_live(run, path, execute: execute)
        state = out[/STATE=(.*)/, 1].to_s
        case state
        when "current" then puts "   ✅ #{path}: switch already in place"
        when "would_patch", "would_update" then puts "   → #{path}: would #{state.delete_prefix('would_')} the switch block (parses OK)"
        when "patched", "updated" then puts "   ✅ #{path}: #{state} (original kept as #{path}.pre-format-switch)"
        else
          failures << "#{host} #{path}: #{state.presence || out.strip.lines.last} — not changed"
          puts "   ❌ #{failures.last}"
        end
      end

      # 3. Baked script (DR-built boxes): install the repo copy
      next if box[:baked_sha].empty?
      next puts("   ✅ #{Dr::BackupSchedule::SCRIPT_PATH}: already the repo version") if box[:baked_sha] == sha

      if box[:ssm_prefix].empty?
        failures << "#{host}: #{Dr::BackupSchedule::SCRIPT_PATH} is a generated copy (no SSM_PREFIX) — not touched"
        next puts("   ⛔ #{failures.last}")
      end
      puts "   → #{Dr::BackupSchedule::SCRIPT_PATH}: will install the repo version (old kept as .prev)"
      next unless execute

      payload = Base64.strict_encode64(Zlib.gzip(script))
      out = run.call(<<~BASH, timeout: 60)
        set -euo pipefail
        f=#{Dr::BackupSchedule::SCRIPT_PATH}
        if pgrep -f '(backup_db|db_backup_xtra)[^ ]*\\.sh (full|incr|restore)' >/dev/null; then echo BUSY; exit 0; fi
        tmp=$(mktemp)
        echo #{payload} | base64 -d | gunzip > "$tmp"
        [ "$(sha256sum "$tmp" | cut -d' ' -f1)" = "#{sha}" ] || { rm -f "$tmp"; echo SHA_MISMATCH; exit 0; }
        bash -n "$tmp" || { rm -f "$tmp"; echo SYNTAX_ERROR; exit 0; }
        sudo cp -p "$f" "$f.prev"
        sudo install -m 0700 -o root -g root "$tmp" "$f.new"
        sudo mv -f "$f.new" "$f"
        rm -f "$tmp"
        echo "INSTALLED $(sudo sha256sum "$f" | cut -d' ' -f1)"
      BASH
      if out.include?("INSTALLED #{sha}")
        puts "   ✅ #{Dr::BackupSchedule::SCRIPT_PATH}: installed"
      else
        failures << "#{host}: #{out.strip.lines.last&.strip.presence || 'no answer'} — not installed"
        puts "   ❌ #{failures.last}"
      end
    end

    puts "\nℹ️  Dry run — nothing changed. Re-run with EXECUTE=1." unless execute
    if execute && failures.empty?
      # Report the switch as it really is — installing never changes it
      if flags.uniq == ["single"]
        puts "\n✅ Done. The switch is ON (single) — unchanged by this install."
      else
        puts "\n✅ Done. The switch is #{flags.uniq.join('/')} — turn it on with: EXECUTE=1 rake \"xtrabackup:upload_format[#{env_name},single]\""
      end
      puts "↩️  Undo the patch on a box: mv /home/ubuntu/backup_db.sh.pre-format-switch /home/ubuntu/backup_db.sh"
      puts "   — only while the switch is xbcloud and no single-object backup is still needed (the old script cannot restore those)."
    end
    abort "\n❌ #{failures.size} not done:\n   #{failures.join("\n   ")}" if failures.any?
  end

  desc "Show or set the backup upload format: single | xbcloud (dry run; EXECUTE=1 applies)"
  task :upload_format, %i[env_name format region] => :environment do |_t, args|
    require "base64"
    require "open3"
    env_name = args[:env_name].to_s
    format = args[:format].to_s.strip
    abort "Usage: rake \"xtrabackup:upload_format[staging.in,single|xbcloud]\" — #{DR_ASSESS_ENVIRONMENTS.keys.join(', ')}" unless DR_ASSESS_ENVIRONMENTS.key?(env_name)
    abort "❌ format must be one of #{XB_FORMATS.join(', ')} (or empty to just show it)" unless format.empty? || XB_FORMATS.include?(format)
    execute = ENV["EXECUTE"] == "1"

    # 1. Env, account guard, SSH route; then the region for SSM
    ctx = xb_db_box_context(env_name)
    region = args[:region].presence || ctx[:env][:region]
    name = xb_format_param(env_name)

    # 2. Current state: SSM (baked script) + every box (live writers' flag file)
    current_ssm = xb_format_read(name, region)
    puts "\n🔀 #{env_name}"
    puts "   SSM #{name} (#{region}) = #{current_ssm || '(not set → xbcloud)'}"
    boxes = ctx[:hosts].map do |role, host|
      box = xb_inspect_box(ctx[:run_on].call(host))
      writers = box[:live].map { |f, aware| "#{f}#{' (no switch yet)' unless aware}" }
      writers << "#{Dr::BackupSchedule::SCRIPT_PATH}#{' (no switch yet)' unless box[:baked_aware]}" unless box[:baked_sha].empty?
      puts "   #{host} (#{role}): #{XB_LIVE_FLAG_PATH} = #{box[:flag].presence || '(not set → xbcloud)'}; writers: #{writers.join(', ').presence || 'none'}"
      [role, host, box]
    end
    next if format.empty?

    # 3. Turning single ON needs every writer able to restore single-object
    #    backups first — otherwise a box could upload what it cannot restore.
    if format == "single"
      not_ready = boxes.reject { |_r, _h, box| xb_box_ready?(box) }
      if not_ready.any?
        abort "❌ #{not_ready.map { |r, h, _b| "#{h} (#{r})" }.join(', ')} not ready. " \
              "Run EXECUTE=1 rake \"xtrabackup:install_format_switch[#{env_name}]\" first. Nothing changed."
      end
    end

    next puts "\nℹ️  Dry run — would set #{format} in SSM (#{region}) and #{XB_LIVE_FLAG_PATH} on #{boxes.size} box(es). Re-run with EXECUTE=1." unless execute

    # 4. SSM (plain String — not a secret), read back
    _out, err, status = Open3.capture3("aws", "ssm", "put-parameter", "--name", name, "--value", format,
                                       "--type", "String", "--overwrite", "--region", region)
    abort "❌ Could not write #{name}: #{err.strip.lines.first}" unless status.success?
    abort "❌ SSM read back #{xb_format_read(name, region).inspect}, expected #{format}" unless xb_format_read(name, region) == format
    puts "\n✅ SSM #{name} = #{format}"

    # 5. Flag file on every box, read back
    failures = boxes.filter_map do |role, host, _box|
      out = ctx[:run_on].call(host).call("echo #{format} | sudo tee #{XB_LIVE_FLAG_PATH} >/dev/null && sudo chmod 0644 #{XB_LIVE_FLAG_PATH} && cat #{XB_LIVE_FLAG_PATH}")
      next puts("✅ #{host} (#{role}): #{XB_LIVE_FLAG_PATH} = #{format}") if out.strip == format

      "#{host} (#{role}): flag file reads #{out.strip.inspect}"
    end
    abort "❌ #{failures.join('; ')}" if failures.any?

    puts "\nThe next backup (incrementals :00/:30, full 23:00) uses #{format}."
    puts "Switch back: EXECUTE=1 rake \"xtrabackup:upload_format[#{env_name},#{format == 'single' ? 'xbcloud' : 'single'}]\""
    puts "SSM is regional: a box rebuilt in the DR region reads that region's value (unset = xbcloud)."
  end
end
