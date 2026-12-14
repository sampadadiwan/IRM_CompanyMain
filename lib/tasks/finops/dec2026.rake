# lib/tasks/finops/dec2026.rake
#
# Everything decided in the December 2026 FinOps review
# (docs/finops/2026-12/finops_review.html — see its "Decisions log"), as one task.
#
#   bundle exec rake "finops:dec2026[production.in]"            # DRY RUN (default) — read the plan
#   EXECUTE=1 bundle exec rake "finops:dec2026[production.in]"  # apply
#   # 1–2 days later, once the Singapore buckets have emptied themselves:
#   EXECUTE=1 bundle exec rake "finops:dec2026[production.in]"  # deletes the empty buckets
#
#   BACKUP_PROFILE=admin ...   # AWS Backup steps (3a, 3b) need an admin CLI profile:
#                              # the app's IAM user has no AWS Backup permissions.
#
# production.in and production.us share one AWS account, so one run covers both.
#
# Steps (each is idempotent — re-running only does what is still left):
#   1. Old AMIs (review A2): deregister 3 AMIs older than 180 days and delete their
#      snapshots. An AMI still used by any instance, or a snapshot shared with
#      another AMI, is skipped.
#   2. Orphaned CkycHost data disk (review A2): safety snapshot, then delete — only
#      if still unattached. The snapshot backs no AMI, so the weekly
#      aws:cost_cleanup_prod sweep removes it after 180 days.
#   3. Singapore (review B2), in this order so nothing new arrives mid-way:
#      a. remove AWS Backup copy actions to ap-southeast-1 vaults (prod regions)
#      b. delete S3 recovery points in Singapore vaults (Vault-Locked: skipped)
#      c. remove S3 replication rules aimed at Singapore buckets (other rules kept)
#      d. empty the Singapore buckets via lifecycle; delete each once empty
#   4. Prints what is left outside this task (Pulumi changes, open decisions).
#
# Neither Singapore copy is defined in IRM-Infra or aws:provision_s3_buckets, so
# nothing re-creates them. A failed step (e.g. AccessDenied) is reported and the
# remaining steps still run.
#
# Guards (shared with aws:cost_cleanup_prod): [env_name] must start with
# "production", the STS account must be the prod account, and the local Rails
# env must not be production.

require "json"
require "open3"

module FinopsDec2026
  module_function

  REGION = "ap-south-1".freeze
  # Older than 180 days, used by no instance, referenced nowhere in IRM / IRM-Infra.
  AMIS = {
    "ami-020181b44389e8f42" => "Prod-Redis-ES-DB (2023-07-22)",
    "ami-0de8935534661c778" => "Prod (2023-07-22)",
    "ami-05ae94d2f08fbc6c0" => "DB_Redis_ES_Prod (2025-03-23)"
  }.freeze
  # Data disk of a CkycHost instance Pulumi replaced on 2026-12-03 (delete_on_termination=False).
  VOLUMES = %w[vol-0b7a3dd4e909548cf].freeze

  SG_REGION = "ap-southeast-1".freeze
  # Regions whose backup plans may copy to Singapore.
  BACKUP_SOURCE_REGIONS = %w[ap-south-1 ap-south-2 us-east-1].freeze
  # Fields UpdateBackupPlan accepts per rule; GetBackupPlan also returns read-only ones (RuleId).
  RULE_INPUT_KEYS = %w[RuleName TargetBackupVaultName ScheduleExpression StartWindowMinutes
                       CompletionWindowMinutes Lifecycle RecoveryPointTags CopyActions
                       EnableContinuousBackup ScheduleExpressionTimezone IndexActions].freeze
  EMPTY_RULE_ID = "irm-drop-singapore-empty".freeze

  # Same dry-run/execute switch and output as aws:cost_cleanup_prod.
  def act(description, &) = AwsCostCleanupProd.act(description, &)

  def step(title)
    puts "\n-- #{title}"
    yield
  rescue StandardError => e
    puts "  ❌ #{title} failed: #{e.message.lines.first&.strip}"
  end

  # ---- 1. AMIs ----------------------------------------------------------

  def remove_ami(ec2, ami_id, label, account)
    image = ec2.describe_images(image_ids: [ami_id]).images.first
    return puts("  ⏭  #{ami_id} #{label}: already removed") unless image
    return puts("  ❌ #{ami_id}: owned by #{image.owner_id}, not this account — skipping") unless image.owner_id == account

    users = ec2.describe_instances(filters: [{ name: "image-id", values: [ami_id] }])
               .reservations.flat_map(&:instances).map { |i| "#{i.instance_id} (#{i.state.name})" }
    return puts("  ❌ #{ami_id}: still the image of #{users.join(', ')} — skipping") if users.any?

    snaps = image.block_device_mappings.filter_map { |m| m.ebs&.snapshot_id }
    act("deregister #{ami_id} #{label}") { ec2.deregister_image(image_id: ami_id) }
    snaps.each do |snap|
      others = ec2.describe_images(owners: ["self"], filters: [{ name: "block-device-mapping.snapshot-id", values: [snap] }])
                  .images.map(&:image_id) - [ami_id]
      next puts("  ⏭  #{snap}: also used by #{others.join(', ')} — keeping") if others.any?

      act("delete snapshot #{snap} (of #{ami_id})") { ec2.delete_snapshot(snapshot_id: snap) }
    end
  rescue Aws::EC2::Errors::InvalidAMIIDNotFound, Aws::EC2::Errors::InvalidAMIIDUnavailable
    puts "  ⏭  #{ami_id} #{label}: already removed"
  end

  # ---- 2. Volumes -------------------------------------------------------

  def remove_volume(ec2, vol_id)
    vol = ec2.describe_volumes(volume_ids: [vol_id]).volumes.first
    return puts("  ❌ #{vol_id}: #{vol.state}, attached to #{vol.attachments.map(&:instance_id).join(', ')} — skipping") unless vol.state == "available"

    puts "  #{vol_id}: #{vol.size} GB #{vol.volume_type}, encrypted=#{vol.encrypted}, created #{vol.create_time.to_date}, unattached"
    act("snapshot #{vol_id} (safety net; expires via the weekly 180-day sweep)") do
      snap = ec2.create_snapshot(volume_id: vol_id,
                                 description: "Safety snapshot before deleting #{vol_id} (FinOps Dec 2026)",
                                 tag_specifications: [{ resource_type: "snapshot",
                                                        tags: [{ key: "Name", value: "pre-delete-#{vol_id}" }] }])
      puts "     snapshot #{snap.snapshot_id} started"
    end
    act("delete volume #{vol_id}") { ec2.delete_volume(volume_id: vol_id) }
  rescue Aws::EC2::Errors::InvalidVolumeNotFound
    puts "  ⏭  #{vol_id}: already removed"
  end

  # ---- 3. Singapore -----------------------------------------------------

  # aws-sdk-backup is not in the bundle; aws:environment exports this env's keys
  # into ENV, so the CLI subprocess runs as the same account.
  #
  # The app's IAM user has no AWS Backup permissions (by design — stolen app keys
  # cannot delete recovery points). For the backup calls, BACKUP_PROFILE names an
  # admin CLI profile instead; the app keys are removed from that subprocess's
  # environment, because env keys would otherwise win over --profile.
  def aws_json(*args)
    env = {}
    if args.first == "backup" && ENV["BACKUP_PROFILE"].present?
      env = { "AWS_ACCESS_KEY_ID" => nil, "AWS_SECRET_ACCESS_KEY" => nil, "AWS_SESSION_TOKEN" => nil }
      args += ["--profile", ENV.fetch("BACKUP_PROFILE", nil)]
    end
    out, err, status = Open3.capture3(env, "aws", *args, "--output", "json")
    unless status.success?
      if args.first == "backup" && err.include?("AccessDenied")
        raise "#{args.first(2).join(' ')}: AccessDenied — the app keys cannot manage AWS Backup. " \
              "Re-run with BACKUP_PROFILE=<admin profile> (after `aws sso login --profile <it>`)"
      end
      raise "aws #{args.first(2).join(' ')}: #{err.strip}"
    end

    out.strip.empty? ? {} : JSON.parse(out)
  end

  def sg_vault?(arn) = arn.to_s.include?(":#{SG_REGION}:")

  # Pure: GetBackupPlan's BackupPlan -> [UpdateBackupPlan input without Singapore
  # copy actions, number removed].
  def plan_without_sg_copies(plan)
    removed = 0
    rules = plan.fetch("Rules").map do |r|
      rule = r.slice(*RULE_INPUT_KEYS)
      copies = rule["CopyActions"] || []
      kept = copies.reject { |c| sg_vault?(c["DestinationBackupVaultArn"]) }
      removed += copies.size - kept.size
      kept.empty? ? rule.except("CopyActions") : rule.merge("CopyActions" => kept)
    end
    [plan.slice("BackupPlanName", "AdvancedBackupSettings").merge("Rules" => rules), removed]
  end

  # 3a. Also prints each plan's vault lock state — input to the open AWS Backup decision.
  def drop_backup_copy_actions
    BACKUP_SOURCE_REGIONS.each do |region|
      plans = aws_json("backup", "list-backup-plans", "--region", region)["BackupPlansList"] || []
      plans.each do |p|
        plan = aws_json("backup", "get-backup-plan", "--region", region,
                        "--backup-plan-id", p["BackupPlanId"])["BackupPlan"]
        vaults = plan["Rules"].map { |r| r["TargetBackupVaultName"] }.uniq.map do |v|
          info = aws_json("backup", "describe-backup-vault", "--region", region, "--backup-vault-name", v)
          "#{v} (locked=#{info['Locked'] ? "yes, min #{info['MinRetentionDays']}d" : 'NO'})"
        end
        puts "  #{region} plan '#{plan['BackupPlanName']}' → vault #{vaults.join(', ')}"

        new_plan, removed = plan_without_sg_copies(plan)
        next if removed.zero?

        act("remove #{removed} Singapore copy action(s) from plan '#{plan['BackupPlanName']}' (#{region})") do
          aws_json("backup", "update-backup-plan", "--region", region,
                   "--backup-plan-id", p["BackupPlanId"], "--backup-plan", new_plan.to_json)
        end
      end
    end
  end

  # 3b.
  def delete_sg_recovery_points
    vaults = aws_json("backup", "list-backup-vaults", "--region", SG_REGION)["BackupVaultList"] || []
    puts "  no backup vaults in #{SG_REGION}" if vaults.empty?
    vaults.each do |v|
      name = v["BackupVaultName"]
      next puts("  ⚠️  vault #{name} is Vault-Locked — its recovery points expire on schedule; skipping") if v["Locked"]

      points = aws_json("backup", "list-recovery-points-by-backup-vault", "--region", SG_REGION,
                        "--backup-vault-name", name, "--by-resource-type", "S3")["RecoveryPoints"] || []
      gb = points.sum { |rp| rp["BackupSizeInBytes"].to_i } / 1e9
      puts "  vault #{name}: #{points.size} S3 recovery point(s), #{gb.round(1)} GB"
      points.each do |rp|
        act("delete recovery point #{rp['RecoveryPointArn'].split(':').last} " \
            "(#{rp['ResourceArn'].to_s.split(':').last}, #{rp['CreationDate']})") do
          aws_json("backup", "delete-recovery-point", "--region", SG_REGION,
                   "--backup-vault-name", name, "--recovery-point-arn", rp["RecoveryPointArn"])
        end
      end
    end
  end

  # name => region for every bucket in the account.
  # ListBuckets returns each bucket's region; asking per bucket from one client
  # makes the SDK log a cross-region redirect warning for every bucket.
  def bucket_regions
    s3 = Aws::S3::Client.new(region: "us-east-1")
    s3.list_buckets.buckets.to_h do |b|
      region = b.bucket_region.presence ||
               s3_for(SG_REGION).get_bucket_location(bucket: b.name).location_constraint.presence || "us-east-1"
      [b.name, region]
    end
  end

  def s3_for(region)
    (@s3 ||= {})[region] ||= Aws::S3::Client.new(region: region)
  end

  # 3c.
  def drop_replication_rules(regions)
    sg_arns = regions.select { |_, r| r == SG_REGION }.keys.map { |b| "arn:aws:s3:::#{b}" }
    found = 0
    regions.reject { |_, r| r == SG_REGION }.each do |bucket, region|
      client = s3_for(region)
      cfg = begin
        client.get_bucket_replication(bucket: bucket).replication_configuration
      rescue Aws::S3::Errors::ReplicationConfigurationNotFoundError
        next
      end
      sg_rules, kept = cfg.rules.partition { |r| sg_arns.include?(r.destination.bucket) }
      next if sg_rules.empty?

      found += 1
      ids = sg_rules.map { |r| r.id || "(no id)" }.join(", ")
      if kept.empty?
        act("delete replication config on #{bucket} (its only rule(s) → Singapore: #{ids})") do
          client.delete_bucket_replication(bucket: bucket)
        end
      else
        keep = kept.map { |r| r.destination.bucket.delete_prefix("arn:aws:s3:::") }.join(", ")
        act("remove Singapore rule(s) #{ids} from #{bucket}; keep → #{keep}") do
          client.put_bucket_replication(bucket: bucket,
                                        replication_configuration: { role: cfg.role, rules: kept.map(&:to_h) })
        end
      end
    end
    puts "  no replication rules point at Singapore" if found.zero?
  end

  # 3d.
  def empty_and_delete_sg_buckets(regions)
    sg = regions.select { |_, r| r == SG_REGION }.keys
    puts "  no buckets in #{SG_REGION}" if sg.empty?
    s3 = s3_for(SG_REGION)
    sg.each do |bucket|
      listing = s3.list_object_versions(bucket: bucket, max_keys: 1)
      if listing.versions.empty? && listing.delete_markers.empty?
        act("delete empty bucket #{bucket}") { s3.delete_bucket(bucket: bucket) }
        next
      end

      current = begin
        s3.get_bucket_lifecycle_configuration(bucket: bucket).rules.map(&:id)
      rescue Aws::S3::Errors::NoSuchLifecycleConfiguration
        []
      end
      next puts("  #{bucket}: emptying in progress — re-run in a day to delete it") if current.include?(EMPTY_RULE_ID)

      act("set expire-everything lifecycle on #{bucket} (replaces: #{current.join(', ').presence || 'none'}); " \
          "re-run in 1–2 days to delete it") do
        s3.put_bucket_lifecycle_configuration(bucket: bucket, lifecycle_configuration: { rules: [
                                                { id: EMPTY_RULE_ID, status: "Enabled", filter: {},
                                                  expiration: { days: 1 },
                                                  noncurrent_version_expiration: { noncurrent_days: 1 },
                                                  abort_incomplete_multipart_upload: { days_after_initiation: 1 } },
                                                { id: "#{EMPTY_RULE_ID}-markers", status: "Enabled", filter: {},
                                                  expiration: { expired_object_delete_marker: true } }
                                              ] })
      end
    end
  end

  # ---- 4. What this task does not do -------------------------------------

  def print_remaining
    puts <<~TXT

      -- Not done by this task (see docs/finops/2026-12/finops_review.html)
        Pulumi (IRM-Infra), after reviewing `pulumi preview`:
          • B4 Observability → private subnet, no public IP (compute.py already changed;
            replaces the instance — Prometheus history is lost)
          • A1 S3 gateway endpoints (network.py already changed; free, no replacement)
        Open decisions:
          • AWS Backup in Mumbai: keep (app keys cannot delete it); consider Vault Lock (state printed in 3a)
          • Hourly instead of 30-minute incrementals (60-min RPO)
          • Orphaned Hyderabad bucket docs.caphive.com.production.ap-south-2-backup-xtra (verify, A4)
    TXT
  end
end

namespace :finops do
  desc "Apply the December 2026 FinOps decisions: old AMIs, orphaned disk, Singapore copies (ENV: EXECUTE)"
  task :dec2026, [:env_name] => :environment do |_t, args|
    abort 'Usage: bundle exec rake "finops:dec2026[production.in]"  (EXECUTE=1 to apply)' if args[:env_name].blank?

    Rake::Task["aws:environment"].reenable
    Rake::Task["aws:environment"].invoke(args[:env_name])
    %w[aws-sdk-ec2 aws-sdk-s3].each { |g| require g }

    ident = Aws::STS::Client.new(region: "us-east-1").get_caller_identity
    AwsCostCleanupProd.guard!(args[:env_name], ident.account)

    mode = AwsCostCleanupProd.execute? ? "EXECUTE" : "DRY RUN"
    puts "== finops:dec2026 [#{args[:env_name]}] account #{ident.account} — #{mode} =="

    ec2 = Aws::EC2::Client.new(region: FinopsDec2026::REGION)
    FinopsDec2026.step("1. Old AMIs + their snapshots (#{FinopsDec2026::REGION})") do
      FinopsDec2026::AMIS.each { |id, label| FinopsDec2026.remove_ami(ec2, id, label, ident.account) }
    end
    FinopsDec2026.step("2. Orphaned CkycHost data disk (#{FinopsDec2026::REGION})") do
      FinopsDec2026::VOLUMES.each { |id| FinopsDec2026.remove_volume(ec2, id) }
    end

    FinopsDec2026.step("3a. AWS Backup: copy actions to Singapore") { FinopsDec2026.drop_backup_copy_actions }
    FinopsDec2026.step("3b. AWS Backup: recovery points in Singapore") { FinopsDec2026.delete_sg_recovery_points }
    regions = nil
    FinopsDec2026.step("3. S3: locating buckets") { regions = FinopsDec2026.bucket_regions }
    if regions
      FinopsDec2026.step("3c. S3: replication rules → Singapore") { FinopsDec2026.drop_replication_rules(regions) }
      FinopsDec2026.step("3d. S3: Singapore replica buckets") { FinopsDec2026.empty_and_delete_sg_buckets(regions) }
    end

    FinopsDec2026.print_remaining
    puts AwsCostCleanupProd.execute? ? "== done ==" : "== dry run complete — re-run with EXECUTE=1 to apply =="
  end
end
