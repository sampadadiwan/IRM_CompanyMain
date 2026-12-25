

namespace :db do
  # ---------------------------------------------------------------------------
  # DR restore path (the RIGHT way to restore the real primary/replica):
  # SSH from the app server to the DB box and run the backup script that is
  # BAKED into the DB AMI (/usr/local/bin/db_backup_xtra.sh — secret-free,
  # config from SSM via the instance role). No script generation, no IAM
  # creation, no service cleanup — those belong to DbRestoreService, whose job
  # is VERIFYING backups on a throwaway DbCheckInstance, not DR.
  # Runs on the app server (rake via cap recovery:load_db_from_backups):
  # the DB boxes are reachable only from there.
  # ---------------------------------------------------------------------------

  # Serializes the pre-bake-AMI fallback (script generation via a Rake task,
  # which is NOT safe to invoke from two threads at once) when primary and
  # replica restores run in parallel (db:restore_all_remote).
  RESTORE_FALLBACK_MUTEX = Mutex.new

  # Base64 is a bundled gem from Ruby 3.4 on — not loaded unless required
  require "base64"

  # Installs a root-owned file with the given content and mode, only when it
  # differs from what is on the box. Raises on failure: a restore that cannot
  # install the backup schedule must not report success.
  def dr_install_root_file(ssh, path, content, mode, prefix = "")
    return if ssh.exec!("sudo cat #{path} 2>/dev/null").to_s == content

    staged = "/tmp/#{File.basename(path)}.#{Process.pid}"
    result = ssh.exec!("echo #{Base64.strict_encode64(content)} | base64 -d > #{staged} && " \
                       "sudo install -m #{mode} -o root -g root #{staged} #{path} && rm -f #{staged} && echo OK").to_s
    raise "could not install #{path}: #{result.strip}" unless result.include?("OK")

    puts "#{prefix}✓ Installed #{path}"
  end

  # The baked backup schedule + log rotation (identical to the Packer recipe —
  # features/ops/dr_backup_schedule.feature H4 guards the two against drift).
  # Without the schedule file nothing ever runs the backup script, armed or not.
  def dr_install_backup_schedule(ssh, prefix = "")
    dr_install_root_file(ssh, Dr::BackupSchedule::CRON_PATH, Dr::BackupSchedule::CRON_CONTENT, "0644", prefix)
    dr_install_root_file(ssh, Dr::BackupSchedule::LOGROTATE_PATH, Dr::BackupSchedule::LOGROTATE_CONTENT, "0644", prefix)
  end

  # Streams `sudo db_backup_xtra.sh restore_primary` on the given DB host.
  # disarm_after: the script ARMS the backup cron on whatever it restores —
  # correct for the primary, wrong for the replica (one writer per chain).
  # bucket/bucket_region: optional source override (e.g. the DR-region replica
  # bucket when the primary region's S3 is gone) — forwarded to the script as
  # BUCKET_OVERRIDE/AWS_REGION_OVERRIDE, its highest-priority config source.
  # label: prefixes every output line (e.g. "[primary]") so two restores
  # streaming in parallel stay readable.
  # full/incr: the exact backup to restore. Without them the script picks the newest itself.
  def run_baked_restore(host, disarm_after: false, bucket: nil, bucket_region: nil, label: nil, full: nil, incr: nil)
    require 'net/ssh'
    raise "No DB host resolved — check credentials DB_HOST/DB_HOST_REPLICA" if host.to_s.empty?

    prefix = label ? "[#{label}] " : ""
    # Line-buffered, prefixed emitter: SSH hands us arbitrary chunks; split on
    # lines so parallel streams don't interleave mid-line
    emit = lambda do |data|
      data.to_s.each_line { |l| puts "#{prefix}#{l.chomp}" }
    end

    key_path = File.expand_path("~/.ssh/#{ENV.fetch('KEYNAME')}.pem")
    script = Dr::BackupSchedule::SCRIPT_PATH
    puts "#{prefix}→ Restoring via baked script on #{host} (this can take a while)"

    exit_code = nil
    # verify_host_key: :never — DR boxes get torn down and recreated with a
    # fresh SSH host key but frequently land back on the same private IP
    # (small subnet, low-order IP reuse); a strict host-key check rejects that
    # as a fingerprint mismatch even though it's a legitimate new box. Matches
    # config/deploy/staging_in.rb's ssh_options, which disables it for the
    # same reason.
    Net::SSH.start(host, "ubuntu", keys: [key_path], timeout: 15, verify_host_key: :never) do |ssh|
      # Clear staging left behind by a PREVIOUS failed restore, before anything
      # else touches the box.
      #
      # Each attempt stages the backup in /tmp/xb_<pid> — tens of GB on
      # production — and an aborted run never reaches the script's own
      # cleanup(). Two failures in a row therefore fill the disk to 0 bytes, at
      # which point the next attempt cannot even SCP this 24KB script onto the
      # box: DR becomes unrecoverable without someone SSHing in by hand, which
      # is the worst possible time to need manual intervention. Found on both
      # staging and production DB boxes during the 2026-08-29 drills.
      #
      # Runs over the already-open SSH session and needs no disk space itself.
      stale = ssh.exec!("sudo du -shc /tmp/xb_* 2>/dev/null | tail -1 | awk '{print $1}'").to_s.strip
      unless stale.empty?
        puts "#{prefix}🧹 Clearing #{stale} of staging left by a previous failed restore (/tmp/xb_*)"
        # Only while holding the script's own lock: if a backup or another
        # restore is running, that staging is in use, not stale
        cleared = ssh.exec!("sudo flock -n #{Dr::BackupSchedule::WRITER_LOCK} sh -c 'rm -rf /tmp/xb_*' && echo OK").to_s
        puts "#{prefix}⚠️  Not cleared: a backup or restore is running on #{host} and is using it" unless cleared.include?("OK")
      end

      # Old backup jobs cloned from the live box go FIRST, before anything
      # else can run on this box (see Dr::OldBackupJobs).
      Dr::OldBackupJobs.strip!(ssh, prefix: prefix)

      # Instances from pre-bake AMIs (no rebake since the backup tooling was
      # added to the Packer template) don't have the baked script — bridge by
      # generating the env-specific script here and installing it where the
      # baked one would be, so the baked schedule runs it. Same script, same
      # restore_primary entrypoint; only the delivery differs.
      # A script that no longer carries its placeholders is a GENERATED copy
      # from an earlier restore: replace it every time, so a rotated credential
      # never lingers. `sudo grep`: the script is root:root 0700, so a plain
      # read as ubuntu always fails — that once silently sent every restore
      # down the fallback path (found 2026-07-10).
      baked = ssh.exec!("sudo grep -qF '#{Dr::BackupSchedule::BAKED_PLACEHOLDER}' #{script} 2>/dev/null && echo yes").to_s.strip == "yes"
      unless baked
        puts "#{prefix}ℹ️ No baked #{script} on #{host} (pre-bake AMI) — installing the generated script there instead."
        require 'net/scp'
        local_script = Rails.root.join("tmp", "db_backup_xtra_#{Rails.env}.sh")
        # Mutex: parallel restores must not both invoke the generator task
        RESTORE_FALLBACK_MUTEX.synchronize do
          unless File.exist?(local_script)
            Rake::Task['xtrabackup:generate_backup_script'].invoke # substitutes secrets from credentials
          end
        end
        staged = "/home/ubuntu/db_backup_xtra.sh"
        Net::SCP.start(host, "ubuntu", keys: [key_path], timeout: 15, verify_host_key: :never) do |scp|
          scp.upload!(local_script.to_s, staged)
        end
        # Contains credentials — root-only, executable, at the baked path
        installed = ssh.exec!("sudo install -m 0700 -o root -g root #{staged} #{script} && rm -f #{staged} && echo OK").to_s
        raise "could not install the generated backup script at #{script} on #{host}: #{installed.strip}" unless installed.include?("OK")
      end

      # The primary gets its schedule BEFORE the restore: harmless until the
      # restore arms the box, and it lets the script truthfully report the
      # schedule live. The replica gets it only AFTER it is disarmed (below),
      # so no cron tick can catch it in the moment between arm and disarm.
      dr_install_backup_schedule(ssh, prefix) unless disarm_after

      # Script environment travels via `sudo env` (plain `sudo VAR=x` does
      # not pass environment assignments through)
      script_env = []
      # Optional source-bucket override
      if bucket
        script_env << "BUCKET_OVERRIDE=#{bucket}"
        script_env << "AWS_REGION_OVERRIDE=#{bucket_region}" if bucket_region
        puts "#{prefix}→ Restoring from OVERRIDE bucket: #{bucket}#{" (#{bucket_region})" if bucket_region}"
      end
      # A drill must never arm: the live box is alive and writes the same
      # bucket, so an armed drill box would be a second writer on the live chain
      # (never_arm? also covers a restore run by hand on a drill server)
      drill = Dr::BackupSchedule.never_arm?
      script_env << "DB_BACKUP_NO_ARM=1" if drill
      env_prefix = script_env.empty? ? "" : "env #{script_env.join(' ')} "

      # Stream the restore live so the operator sees xtrabackup progress
      ssh.open_channel do |ch|
        ch.exec("sudo #{env_prefix}#{script} #{full ? ['restore_from_primary', full, incr].compact.join(' ') : 'restore_primary'}") do |c, success|
          raise "Could not start restore on #{host}" unless success

          c.on_data { |_, data| emit.call(data) }
          c.on_extended_data { |_, _, data| emit.call(data) }
          c.on_request("exit-status") { |_, data| exit_code = data.read_long }
        end
      end
      ssh.loop

      raise "The restore exited with status #{exit_code} on #{host}" unless exit_code&.zero?

      # Whatever script ran (a baked copy older than reset_lsn_state keeps the
      # cloned live box's checkpoint), no pre-restore LSN checkpoint may survive:
      # an incremental against it could not be restored. Record the restore
      # time so dr:verify can prove it ("Backup checkpoint fresh").
      reset = ssh.exec!("sudo rm -rf #{Dr::BackupSchedule::LSN_DIRS.join(' ')} && sudo mkdir -p /var/lib/xtrabackup && " \
                        "date -u +%s | sudo tee #{Dr::BackupSchedule::RESTORED_AT_PATH} >/dev/null && echo OK").to_s
      raise "could not reset the backup checkpoint on #{host}: #{reset.strip}" unless reset.include?("OK")

      if drill && !disarm_after
        # Backstop for baked script copies older than DB_BACKUP_NO_ARM: the
        # drill primary keeps its schedule but must not be armed
        ssh.exec!("sudo rm -f #{Dr::BackupSchedule::ARMED_MARKER}")
        puts "#{prefix}→ Drill: backups left DISARMED on #{host} (the live box still owns the backup chain)"
      end

      if disarm_after
        # Replica must never write to the backup chain — remove the marker
        # restore_primary just created
        ssh.exec!("sudo rm -f #{Dr::BackupSchedule::ARMED_MARKER}")
        puts "#{prefix}→ Backup cron disarmed on #{host} (replica: single writer per chain)"
        # Same schedule as the primary, so a later promotion only has to arm
        # it; without the marker every run skips. A failure here must not fail
        # the DR: the replica never writes, so the schedule is a convenience.
        begin
          dr_install_backup_schedule(ssh, prefix)
        rescue StandardError => e
          puts "#{prefix}⚠️  Backup schedule not installed on the replica (#{e.message}) — install it before promoting this box"
        end
      end
    end
    puts "#{prefix}✅ Restore complete on #{host}"
  end

  # The backup this recovery restores (Dr::BackupSource). Raises when no complete one can be read,
  # which must happen BEFORE a restore starts: the script deletes the database first.
  # bucket/region given by hand: that bucket only, still checked for a complete backup.
  def dr_choose_backup(bucket: nil, region: nil)
    mode = bucket.present? ? "given" : Dr::BackupSource.mode(stack: Rails.env, drill: Dr::BackupSchedule.never_arm?)
    sites = if bucket.present?
              [Dr::BackupSource::Site.new(role: "given", bucket: bucket, region: region.presence || ENV.fetch("AWS_S3_REGION"))]
            else
              Dr::BackupSource.sites(mode)
            end
    keys = { access_key_id: Rails.application.credentials[:AWS_ACCESS_KEY_ID],
             secret_access_key: Rails.application.credentials[:AWS_SECRET_ACCESS_KEY] }.compact
    choice = Dr::BackupSource.choose(sites, Dr::BackupSource::S3Reader.new(keys))
    choice.notes.each { |note| puts "   ↪ #{note}" }
    # The run report reads this line (AwsUtils.setup_infra)
    puts "🗄️ Backup chosen (#{mode}): #{choice.summary}"
    choice
  end

  # The chosen backup by name, for run_baked_restore. Chosen here and never left to the script, which
  # deletes the database first and would then look in the bucket for NEW backups: empty after a recovery.
  def dr_restore_source(args)
    choice = dr_choose_backup(bucket: args[:bucket], region: args[:bucket_region])
    { bucket: choice.site.bucket, bucket_region: choice.site.region, full: choice.full, incr: choice.incr }
  end

  # Saves how fresh the restored data is on the primary, for dr:verify to judge (Dr::RestoredData).
  # Never raises: old data is a verdict for the checks, not a reason to stop a restore.
  def dr_record_restored_data(host)
    # The newest time the live site's heartbeat job saved before the backup was taken
    beats = User.joins(:roles).where(roles: { name: "support" }).pluck(:json_fields)
                .filter_map { |fields| fields.is_a?(Hash) && Time.zone.parse(fields["replication_health"].to_s) }
    # When the recovery command began (aws:setup_infra passes it); a restore by hand counts from now
    started = ENV["DR_STARTED_AT"].presence&.to_i || Time.current.to_i
    key_path = File.expand_path("~/.ssh/#{ENV.fetch('KEYNAME')}.pem")
    Net::SSH.start(host, "ubuntu", keys: [key_path], timeout: 15, verify_host_key: :never) do |ssh|
      backup = Dr::RestoredData.backup_time(ssh.exec!("sudo cat #{Dr::RestoredData::INFO_PATH}"))
      record = { started: started, backup: backup, heartbeat: beats.max&.to_i }.to_json
      # Only digits, names and nulls in the JSON, so single quotes are safe
      ssh.exec!("echo '#{record}' | sudo tee #{Dr::RestoredData::PATH} >/dev/null")
      puts "🕒 Restored data recorded: #{record}"
    end
  rescue StandardError => e
    puts "⚠️  Could not record how fresh the restored data is (#{e.class}: #{e.message})"
  end

  # Optional args pick the SOURCE bucket, e.g. restoring from the DR-region
  # replica during a true region loss:
  #   rake "db:restore_primary_remote[docs.altx.com.staging-replica-backup-xtra, ap-south-2]"
  # No args = the newest complete backup (Dr::BackupSource), as for db:restore_all_remote.
  desc "DR: restore the REAL primary by running the baked backup script on the DB server"
  task :restore_primary_remote, [:bucket, :bucket_region] => :environment do |t, args|
    run_baked_restore(Rails.application.credentials[:DB_HOST], **dr_restore_source(args))
    # Backup cron is now armed on the primary (restore_primary side effect) —
    # backups resume automatically on the next cron tick
  end

  desc "DR: restore the replica via the baked script, then re-point replication"
  task :restore_replica_remote, [:bucket, :bucket_region] => :environment do |t, args|
    run_baked_restore(Rails.application.credentials[:DB_HOST_REPLICA], disarm_after: true, **dr_restore_source(args))
    # Replica now holds the same dataset as the restored primary — connect the
    # replication stream from the correct binlog position
    AwsUtils.reset_replication('2')
    puts "DB replication reset completed."
  end

  # Primary and replica are separate boxes restoring the SAME chain from S3 —
  # the heavy work (download + xtrabackup prepare + datadir swap) is fully
  # independent, so running them in parallel cuts the longest DR phase from
  # primary+replica to max(primary, replica). The ONLY ordering constraint is
  # reset_replication at the end: it reads the PRIMARY's live binlog position
  # (SHOW BINARY LOG STATUS on 8.4+, SHOW MASTER STATUS on 8.0 — the fleet runs
  # both), so it must wait for BOTH restores to finish.
  # Safe because traffic is off (nginx maintenance mode) between restore and
  # replication setup — nothing writes to the primary in that window.
  desc "DR: restore primary AND replica in parallel, then re-point replication"
  task :restore_all_remote, [:bucket, :bucket_region] => :environment do |t, args|
    primary_host = Rails.application.credentials[:DB_HOST]
    replica_host = Rails.application.credentials[:DB_HOST_REPLICA]
    has_replica = replica_host.present? && replica_host != primary_host

    # One choice for both servers, made before either one deletes its database
    source = dr_restore_source(args)

    errors = Queue.new # thread-safe collector — either restore failing must fail the task
    threads = []
    threads << Thread.new do
      run_baked_restore(primary_host, label: "primary", **source)
    rescue StandardError => e
      # Keep the top of the backtrace: e.message alone hides WHERE it raised
      errors << "primary (#{primary_host}): #{e.message} [at #{e.backtrace&.first}]"
    end

    if has_replica
      threads << Thread.new do
        run_baked_restore(replica_host, disarm_after: true, label: "replica", **source)
      rescue StandardError => e
        errors << "replica (#{replica_host}): #{e.message} [at #{e.backtrace&.first}]"
      end
    else
      puts "ℹ️ No separate replica configured — restoring primary only."
    end

    threads.each(&:join)
    unless errors.empty?
      failures = Array.new(errors.size) { errors.pop }
      raise "Parallel restore FAILED (#{failures.size}/#{threads.size} restores errored): #{failures.join('; ')}"
    end

    # Now, while the site is still off and nothing has written to the restored data
    dr_record_restored_data(primary_host)

    if has_replica
      # Both boxes now hold the same dataset — point the replica at the
      # freshly restored primary and start the stream
      AwsUtils.reset_replication('2')
      puts "DB replication reset completed."
    end
  end

  # Run by aws:setup_infra at the end of a real recovery. Safe to repeat: while one runs, the unit's
  # name is taken; later, it only makes one more full.
  desc "DR: start a full backup on the primary in the background, so 30-minute backups have one to build on"
  task first_full_backup: :environment do
    require "net/ssh"
    raise "This is a drill server: it must never write backups" if Dr::BackupSchedule.never_arm?

    unit = "irm-first-full-backup"
    host = Rails.application.credentials[:DB_HOST]
    key_path = File.expand_path("~/.ssh/#{ENV.fetch('KEYNAME')}.pem")
    Net::SSH.start(host, "ubuntu", keys: [key_path], timeout: 15, verify_host_key: :never) do |ssh|
      # The script skips quietly on a server that is not armed: say so instead
      raise "Backups are not armed on #{host} (#{Dr::BackupSchedule::ARMED_MARKER} is missing)" unless ssh.exec!("test -f #{Dr::BackupSchedule::ARMED_MARKER} && echo yes").to_s.strip == "yes"

      # systemd keeps it running after this connection closes. The PATH and log are the schedule's own
      path = Dr::BackupSchedule::CRON_LINES.find { |line| line.start_with?("PATH=") }
      started = ssh.exec!("systemctl is-active --quiet #{unit} && echo RUNNING || " \
                          "sudo systemd-run --unit=#{unit} --collect --setenv=#{path} " \
                          "/bin/bash -c '#{Dr::BackupSchedule::SCRIPT_PATH} full >> /var/log/db_backup.log 2>&1' 2>&1 && echo STARTED").to_s
      raise "Could not start the backup on #{host}: #{started.strip}" unless started.match?(/^(RUNNING|STARTED)$/)

      puts "💾 First full backup #{started.include?('RUNNING') ? 'is already running' : 'started'} on #{host}. Progress: /var/log/db_backup.log there"
    end
  end

  desc "Reset MySQL replication: point the replica at the primary and restart the stream"
  task :reset_replication, [:server_id] => :environment do |t, args|
    args.with_defaults(server_id: '2')
    server_id = args[:server_id]
    AwsUtils.reset_replication(server_id)
    puts "DB replication reset completed."
  end

  # LEGACY: goes through DbRestoreService (the backup VERIFIER). Kept for
  # instances from pre-baked-AMI eras; the DR path is restore_primary_remote.
  desc "Restore primary database using DbRestoreService (legacy — prefer db:restore_primary_remote)"
  task :restore_primary_db => :environment do
    puts "Starting DB restore process..."
    DbRestoreService.run!(instance_name: "DB-Redis-ES", stop_instance_flag: false)
    # After a primary restore the replica's replication position is stale — reset it
    # so it re-syncs from the newly restored primary instead of replaying from an old offset.
    AwsUtils.reset_replication('2')
    puts "DB restore process completed."
  end

  # LEGACY: see restore_primary_db note above; DR path is restore_replica_remote.
  desc "Restore replica database using DbRestoreService (legacy — prefer db:restore_replica_remote)"
  task :restore_replica_db => :environment do
    puts "Starting DB restore process..."
    DbRestoreService.run!(instance_name: "DB-Redis-ES-Replica", stop_instance_flag: false)
    AwsUtils.reset_replication('2')
    puts "DB restore process completed."
  end

  # NOTE: a second `task :reset_replication` used to be defined here. Rake
  # MERGES same-named tasks (both blocks run on one invocation), so replication
  # was being reset twice per call. Keep exactly one definition (above).
end
