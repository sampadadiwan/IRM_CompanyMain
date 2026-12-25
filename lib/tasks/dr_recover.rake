# frozen_string_literal: true

# A REAL recovery, in one command (docs/operations/dr/dr_guide.md §1). For a rehearsal: aws:dr_drill.
#
#   DRY_RUN=1 bundle exec rake "aws:dr_recover[production.in]"   # the facts, nothing changed
#   bundle exec rake "aws:dr_recover[production.in]"             # or production.us
#
# A person decides twice: typing the site's name starts it, typing yes lets users in. Stopped halfway?
# Run it again: finished steps are skipped (Dr::RecoveryJournal, tmp/dr_recovery/).
# There is no teardown here, on purpose.
#
# Settings, all optional:
#   SITE_IS_UP=<site>   go on although the site still answers (it is damaging data, or a planned move)
#   STOP_FIRST=true     stop the old site before the rebuild, not after: a longer outage, but no more
#                       work is saved there
#   RELEASE=<commit>    deploy this commit instead of the one that was live
#   RESTART=1           forget an unfinished recovery of another day
module DrRecover
  DIR = Rails.root.join("tmp/dr_recovery")
  Plan = Data.define(:site_name, :stack, :variant, :home, :region, :host, :documents)

  module_function

  # config: config/regions.yml. host: the site's address
  def plan(site_name, config:, host:)
    site = config[site_name] or raise ArgumentError, "config/regions.yml has no site called '#{site_name}'"
    region = (site["regions"].keys - [site["home"]]).first or raise ArgumentError, "#{site_name} has no recovery region"
    stack, variant = site_name.split(".")
    Plan.new(site_name: site_name, stack: stack, variant: variant, home: site["home"], region: region, host: host.call(stack, region),
             documents: site["regions"][region])
  end

  def journal(site_name) = Dr::RecoveryJournal.new(DIR.join("#{site_name}.json").to_s)

  # Does the site answer, from here, with its database? Three tries: one dropped request is not an outage
  def site_up?(host)
    3.times.any? do |try|
      sleep 3 if try.positive?
      code, = Open3.capture2("curl", "-s", "-o", File::NULL, "--max-time", "10", "-w", "%{http_code}", "https://#{host}/health_check/db_check.json")
      code == "200"
    end
  end

  def ask(question)
    puts question
    $stdout.flush
    $stdin.gets.to_s.strip
  end

  # The commit users were on, as each deploy records it; nil when never recorded
  def live_release(site_name)
    ref = "refs/tags/live/#{site_name}"
    out, _err, status = Open3.capture3("git", "ls-remote", "origin", ref)
    status.success? ? out[/\A\h{40}/] : nil
  end

  # [commit to deploy, why it]. A release from before this tooling cannot run the recovery's own steps
  def release(site_name)
    asked = ENV["RELEASE"].to_s.strip
    head = `git rev-parse HEAD`.strip
    return [asked, "as asked (RELEASE)"] unless asked.empty?

    live = live_release(site_name) or return [head, "this checkout: no live release is recorded for #{site_name}"]
    system("git", "fetch", "--quiet", "origin", live)
    return [live, "the release users were on"] if system("git", "cat-file", "-e", "#{live}:lib/tasks/dr_recover.rake", err: File::NULL)

    [head, "this checkout: the live release #{live[0, 10]} is older than the recovery command"]
  end
end

namespace :aws do
  # The servers of a site in one region, as Dr::OldSite sees them; nil when that region does not answer
  def dr_site_servers(region)
    dr_old_region_client(region).describe_instances.reservations.flat_map(&:instances).map do |i|
      Dr::OldSite::Server.new(id: i.instance_id, name: i.tags.find { |t| t.key == "Name" }&.value, state: i.state.name)
    end
  rescue Seahorse::Client::NetworkingError
    nil
  rescue Aws::EC2::Errors::ServiceError => e
    # AWS answered and refused: a wrong key, not an outage. Only its own errors (5xx) mean it is down
    raise if e.context&.http_response&.status_code.to_i.between?(400, 499)

    nil
  end

  # Gives up in seconds on a region that is down
  def dr_old_region_client(region)
    require "aws-sdk-ec2"
    Aws::EC2::Client.new(region: region, http_open_timeout: 5, http_read_timeout: 15, retry_mode: "standard", max_attempts: 2)
  end

  # Stops the old site's app servers, then its databases. Returns :stopped (also when nothing was
  # running), :refused or :unreachable
  def dr_stop_old_site(site_name, region, users_go_to:, confirmed: nil, execute: false)
    verdict = Dr::OldSite.check(site_name: site_name, region: region, users_go_to: users_go_to, confirmed: confirmed)
    puts "#{verdict.allowed ? '🛡️ ' : '❌'} #{verdict.message}"
    return :refused unless verdict.allowed

    servers = dr_site_servers(region)
    if servers.nil?
      puts "📵 #{region} does not answer, so nothing could be stopped"
      return :unreachable
    end
    groups = Dr::OldSite.to_stop(servers)
    left = servers.reject { |s| groups.flatten.include?(s) || Dr::OldSite::LIVE_STATES.exclude?(s.state) }
    puts "   Not part of the site, left running: #{left.map { |s| "#{s.name} (#{s.id})" }.join(', ')}" if left.any?
    if groups.flatten.empty?
      puts "✅ None of #{site_name}'s servers is running in #{region}"
      return :stopped
    end
    groups.flatten.each { |s| puts "   • stop #{s.name} (#{s.id})" }
    unless execute
      puts "ℹ️  Dry run — nothing was stopped. Re-run with EXECUTE=1."
      return :refused
    end

    # The way back, on disk before anything changes
    ids = groups.flatten.map(&:id)
    FileUtils.mkdir_p(DrRecover::DIR)
    File.write(DrRecover::DIR.join("#{site_name}-stopped-#{Time.now.strftime('%Y_%m_%d_%H%M%S')}.json"), JSON.pretty_generate(region: region, servers: ids))
    groups.each { |group| dr_stop_servers(dr_old_region_client(region), group.map(&:id)) }
    puts "✅ Stopped #{ids.size} servers of #{site_name} in #{region}. Nothing was deleted: their disks stay"
    puts "↩️  To start them again: aws ec2 start-instances --region #{region} --instance-ids #{ids.reverse.join(' ')}"
    :stopped
  rescue Seahorse::Client::NetworkingError
    puts "📵 #{region} stopped answering halfway; run it again"
    :unreachable
  end

  def dr_stop_servers(client, ids)
    return if ids.empty?

    client.stop_instances(instance_ids: ids)
    begin
      client.wait_until(:instance_stopped, { instance_ids: ids }, max_attempts: 20, delay: 9)
    rescue Aws::Waiters::Errors::TooManyAttemptsError
      # A hung server after 3 minutes: the same as switching it off. MySQL recovers from that by itself
      puts "   still stopping after 3 minutes; switching off: #{ids.join(', ')}"
      client.stop_instances(instance_ids: ids, force: true)
      client.wait_until(:instance_stopped, { instance_ids: ids }, max_attempts: 40, delay: 9)
    end
  end

  # Stops, never deletes, a site's old servers once users have left them (Dr::OldSite). Its other
  # servers (monitoring, client CKYC boxes) are named and left alone.
  #   bundle exec rake "aws:dr_stop_old_site[production.in, ap-south-1]"              # dry run
  #   EXECUTE=1 bundle exec rake "aws:dr_stop_old_site[production.in, ap-south-1]"
  # WAIT=true keeps trying, for up to 3 days, until the region answers.
  desc "Stop (never delete) the servers of a site users have left (dry run; EXECUTE=1 stops them)"
  task :dr_stop_old_site, [:site_name, :region] do |_t, args|
    site_name = args[:site_name] or raise "Pass the site, for example production.in"
    region = args[:region] or raise "Pass the region whose servers to stop, for example ap-south-1"
    plan = DrRecover.plan(site_name, config: YAML.safe_load_file(AppRegion::CONFIG), host: method(:dr_app_host))
    raise "#{region} is not one of #{site_name}'s regions" unless [plan.home, plan.region].include?(region)

    Rake::Task["aws:environment"].reenable
    Rake::Task["aws:environment"].invoke(site_name)
    deadline = Time.now + 3.days
    loop do
      # Asked again every time: users may have been sent back meanwhile
      result = dr_stop_old_site(site_name, region, users_go_to: dr_app_dns_target(plan.stack, plan.region),
                                                   confirmed: ENV["STOP_LIVE"].presence, execute: ENV["EXECUTE"] == "1")
      break if result == :stopped || ENV["EXECUTE"] != "1"

      abort "Not stopped." unless result == :unreachable && ENV["WAIT"] == "true" && Time.now < deadline

      sleep 60
    end
  end

  # What a person needs to know before declaring an outage. Prints; returns whether the site answers
  def dr_outage_facts(plan)
    up = DrRecover.site_up?(plan.host)
    puts "#{up ? '🟢' : '🔴'} https://#{plan.host} #{up ? 'ANSWERS, with its database' : 'does not answer from here'}"
    servers = dr_site_servers(plan.home)
    puts servers.nil? ? "🔴 AWS does not answer in #{plan.home}" : "🟢 AWS answers in #{plan.home}: #{Dr::OldSite.to_stop(servers).flatten.size} of the site's servers are running"

    choice = Dr::BackupSource.choose(Dr::BackupSource.sites(Dr::BackupSource.mode(stack: plan.stack, drill: false)), Dr::BackupSource::S3Reader.new)
    age = ((Time.now.utc - Time.strptime("#{choice.taken_at} UTC", "%Y-%m-%d_%H%M%S %Z")) / 60).round
    puts "🗄️ Newest usable backup: #{age} minutes old. Work saved after it would be lost"
    puts "   #{choice.summary}"
    puts plan.documents["ready"] ? "🟢 Documents: #{plan.documents['documents']} (#{plan.region})" : "⚠️  Documents would still be read from #{plan.home}"
    puts plan.documents.dig("email", "ready") ? "🟢 Email: through #{plan.region}" : "⚠️  Email would still be sent through #{plan.home}: none if that is down"
    up
  end

  # The site at its real address answers from the new load balancer, as seen from here
  def dr_wait_for_dns(host, load_balancer)
    require "resolv"
    40.times do
      # A new resolver each time: one keeps its first answer
      new_ips = Resolv::DNS.open { |dns| dns.getaddresses(load_balancer) }.map(&:to_s)
      now = Resolv::DNS.open { |dns| dns.getaddresses(host) }.map(&:to_s)
      return puts("✅ #{host} now leads to the new site") if now.any? && (now - new_ips).empty?

      sleep 15
    end
    puts "⚠️  From here #{host} still leads to the old site after 10 minutes; others may already be on the new one"
  end

  # Smoke test with an upload, and a real email. Returns lines for the person deciding; never raises
  def dr_user_checks(plan, public: false)
    lines = []
    lines << begin
      "✅ Pages and an upload: #{dr_smoke_test(plan.stack, plan.region, plan.site_name, upload: true, public: public)}"
    rescue StandardError => e
      "❌ Pages or the upload FAILED, see above (#{e.message.lines.first.to_s.strip[0, 120]})"
    end
    unless public
      lines << begin
        run_cmd("bundle exec cap #{plan.stack}_#{plan.variant} recovery:test_email")
        "✅ Amazon accepted a test email: look for it in the support inbox"
      rescue StandardError => e
        "❌ The test email FAILED (#{e.message.lines.first.to_s.strip[0, 120]})"
      end
    end
    lines.each { |line| puts line }
  end

  # On the recovery branch: the recovery region becomes the live one in the settings, and a pull request
  # is opened for a person to merge. Until then a deploy from main would go to the dead servers.
  def dr_open_recovery_pr(plan, branch)
    entry = plan.documents
    files = Rails.root.glob("docs/operations/dr/runs/#{branch}.{html,md}").map { |f| f.relative_path_from(Rails.root).to_s }
    if entry["backups"]
      env_file = ".env.#{plan.site_name}"
      old_backups = Dr::BackupBucket.for_region(plan.home, site_name: plan.site_name).bucket
      config = Dr::RegionSwap.regions_text(File.read(AppRegion::CONFIG), site_name: plan.site_name, new_home: plan.region,
                                                                         old_home_backups: entry["backups"].sub(plan.region, plan.home))
      env = Dr::RegionSwap.env_text(File.read(env_file), old_live_backups: old_backups)
      File.write(AppRegion::CONFIG, config)
      File.write(env_file, env)
      files += ["config/regions.yml", env_file]
    else
      puts "ℹ️  #{plan.site_name} has no backup bucket of its own in #{plan.region}, so its regions are not swapped in the settings"
    end
    run_cmd("git add #{files.join(' ')}") if files.any?
    run_cmd(%(git commit -m "#{plan.site_name} now lives in #{plan.region}")) unless system("git", "diff", "--cached", "--quiet")
    run_cmd("git push -u origin #{branch}")
    body = "#{plan.site_name} was recovered into #{plan.region}. This branch holds its new server addresses and region settings.\n\n" \
           "Merge it before the next deploy: `main` still names the old servers.\nThen: `rake \"aws:dr_protect[#{plan.site_name}]\"`"
    out, err, status = Open3.capture3("gh", "pr", "create", "--base", "main", "--head", branch, "--title", "#{plan.site_name} recovered into #{plan.region}", "--body", body)
    return out.strip if status.success?

    puts "⚠️  The pull request was not opened (#{err.lines.first.to_s.strip}). Open it by hand from the branch #{branch}"
    "branch #{branch}, pushed; open the pull request by hand"
  end

  desc "REAL recovery of a site into its recovery region: rebuild, check, stop the old site, switch DNS (DRY_RUN=1: facts only)"
  task :dr_recover, [:site_name] do |_t, args|
    site_name = args[:site_name] or raise "Pass the site, for example production.in"
    plan = DrRecover.plan(site_name, config: YAML.safe_load_file(AppRegion::CONFIG), host: method(:dr_app_host))
    Rake::Task["aws:environment"].reenable
    Rake::Task["aws:environment"].invoke(site_name)
    journal = DrRecover.journal(site_name)
    if journal.started? && ENV["RESTART"] == "1"
      journal.finish
      journal = DrRecover.journal(site_name)
    end
    abort "❌ An unfinished recovery of #{site_name} from #{Time.at(journal['started'])} exists. RESTART=1 forgets it." if journal.stale?

    abort "❌ DR_DRILL is set in this shell: the new site would be built as a rehearsal. Unset it first." if ENV["DR_DRILL"]

    puts "\n🚨 REAL RECOVERY of #{site_name}: #{plan.home} → #{plan.region}"
    puts "   Already done in this recovery: #{journal.data['done'].keys.join(', ')}" if journal.started?
    commit, why = journal["release"] || DrRecover.release(site_name)
    unless journal.done?("rebuild")
      up = dr_outage_facts(plan)
      puts "📦 Code: #{commit[0, 10]}, #{why}"
      next puts("\nℹ️  Dry run — nothing was changed.") if ENV["DRY_RUN"] == "1"

      abort "\n❌ #{site_name} still answers. If you mean to move it anyway: SITE_IS_UP=#{site_name}" if up && ENV["SITE_IS_UP"] != site_name
    end
    next puts("\nℹ️  Dry run — nothing was changed.") if ENV["DRY_RUN"] == "1"

    # Everything that could stop it later, checked before a person declares anything
    abort "❌ This checkout has uncommitted changes, which a recovery would mix in. Commit or stash them first." unless `git status --porcelain --untracked-files=no`.empty?
    dr_smoke_login!(site_name)
    ensure_pulumi_backend!(site_name, stack_region: plan.region)
    # Only while it cannot be live: once users are on the new site, this would rightly refuse it
    dr_live_stack_guard!(plan.stack, plan.region, drill: false) unless journal.done?("rebuild")

    unless journal.done?("declared")
      answer = DrRecover.ask("\nThis builds #{site_name} in #{plan.region} from the backup above. Users are not moved yet.\nType #{site_name} to declare the outage, anything else changes nothing:")
      abort "Nothing was changed." unless answer == site_name
      journal["release"] = [commit, why]
      journal["branch"] = "dr_#{plan.stack == 'production' ? 'prod' : plan.stack}_#{plan.variant}_#{Time.now.strftime('%Y_%m_%d_%H%M')}"
      journal.step("declared") { "by #{ENV['USER']}" }
    end
    branch = journal["branch"]
    original_branch = `git rev-parse --abbrev-ref HEAD`.strip

    with_dr_transcript("#{branch}#{"-#{Time.now.strftime('%H%M')}" if journal.done?('rebuild')}") do
      if ENV["STOP_FIRST"] == "true" && !journal.done?("old_site_stopped")
        stopped = dr_stop_old_site(site_name, plan.home, users_go_to: nil, confirmed: site_name, execute: true)
        journal.step("old_site_stopped") { "before the rebuild" } if stopped == :stopped
      end

      if journal.done?("rebuild")
        run_cmd("git checkout #{branch}")
      else
        journal.step("rebuild") do
          # Tried before and stopped halfway: keep its branch, whose commits are already on GitHub
          started = system("git", "show-ref", "--verify", "--quiet", "refs/heads/#{branch}")
          run_cmd(started ? "git checkout #{branch}" : "git checkout -b #{branch} #{commit}")
          setup_infra(plan.stack, "AppServer", "DB-Redis-ES", plan.region, plan.variant, branch)
        end
      end

      unless journal.done?("users_in")
        lines = dr_user_checks(plan)
        puts "\n#{'─' * 70}\nThe new site is ready. Its report: docs/operations/dr/runs/#{branch}.html"
        lines.each { |line| puts "  #{line}" }
        answer = DrRecover.ask("Type yes to stop the old site and send users to the new one. Anything else changes nothing; run this again to be asked again:")
        abort "Users were not moved. The new site keeps running." unless answer.casecmp?("yes")
        journal.step("users_in") { "by #{ENV['USER']}" }
      end

      unless journal.done?("old_site_stopped")
        stopped = dr_stop_old_site(site_name, plan.home, users_go_to: nil, confirmed: site_name, execute: true)
        journal.step("old_site_stopped") { "before DNS" } if stopped == :stopped
      end
      alb = pulumi_stack_output("#{plan.stack}-#{plan.region}").fetch("alb")
      journal.step("dns") do
        dr_switch_dns("#{plan.stack}-#{plan.region}", plan.host.split(".", 2).last, plan.host, alb, confirmed: true)
        plan.host
      end
      unless journal.done?("old_site_stopped") || journal.done?("keeps_trying")
        # The region is down. It comes back when nobody is watching, so this keeps trying by itself
        log = DrRecover::DIR.join("#{site_name}-stopping.log")
        pid = Process.spawn({ "EXECUTE" => "1", "WAIT" => "true" }, "bundle", "exec", "rake", "aws:dr_stop_old_site[#{site_name},#{plan.home}]",
                            in: File::NULL, out: [log.to_s, "a"], err: %i[child out], pgroup: true)
        Process.detach(pid)
        journal.step("keeps_trying") { "pid #{pid}, #{log}" }
        puts "⏳ Trying every minute to stop the old site, until #{plan.home} answers (process #{pid}, log #{log}). Keep this computer on."
      end

      unless journal.done?("checked_live")
        dr_wait_for_dns(plan.host, alb["dns_name"])
        lines = dr_user_checks(plan, public: true)
        journal.step("checked_live") { lines.join("; ") }
      end
      link = journal.step("pull_request") { dr_open_recovery_pr(plan, branch) }

      minutes = (Time.now.to_i - journal["started"]) / 60
      puts "\n#{'█' * 70}\n  #{site_name} is live in #{plan.region}, #{minutes} minutes after this command first ran\n#{'█' * 70}"
      puts "  #{journal['notes']['checked_live']}"
      puts "  Old site: #{journal.done?('old_site_stopped') ? 'stopped' : "NOT stopped yet: #{journal['notes']['keeps_trying']}"}"
      puts "  👉 Merge before the next deploy: #{link}"
      puts "  👉 Then protect the new region: bundle exec rake \"aws:dr_protect[#{site_name}]\""
      journal.finish
    end
  ensure
    system("git", "checkout", "--quiet", original_branch) || puts("⚠️  This checkout is still on the recovery branch; go back with: git checkout #{original_branch}") if original_branch && `git rev-parse --abbrev-ref HEAD`.strip != original_branch
  end

  # Is the site's second region ready to take over? Read-only. After a recovery it shows what is left to do
  # before the site is protected again; on an ordinary day everything is ✅.
  desc "Which copies protect a site now, and what is left to do after a recovery (read-only)"
  task :dr_protect, [:site_name] do |_t, args|
    require "aws-sdk-s3"
    site_name = args[:site_name] or raise "Pass the site, for example production.in"
    plan = DrRecover.plan(site_name, config: YAML.safe_load_file(AppRegion::CONFIG), host: method(:dr_app_host))
    Rake::Task["aws:environment"].reenable
    Rake::Task["aws:environment"].invoke(site_name)
    left = 0
    show = lambda do |good, text, fix|
      left += 1 unless good
      puts "#{good ? '✅' : '❌'} #{text}#{"\n      → #{fix}" unless good}"
    end

    target = dr_app_dns_target(plan.stack, plan.region)
    serving = [plan.home, plan.region].find { |r| target.to_s.include?(".#{r}.") }
    show.call(serving == plan.home, "The settings call #{plan.home} the live region; users are sent to #{serving || 'an unknown region'}", "merge the recovery's pull request, then deploy")

    servers = dr_site_servers(plan.region)
    running = servers && Dr::OldSite.to_stop(servers).flatten
    show.call(running && running.empty?, "The site's servers in #{plan.region}: #{running ? "#{running.size} running" : 'the region does not answer'}",
              "EXECUTE=1 bundle exec rake \"aws:dr_stop_old_site[#{site_name}, #{plan.region}]\"")

    s3 = Aws::S3::Client.new(region: plan.home)
    copies = {
      "Documents" => [ENV.fetch("AWS_S3_BUCKET"), ENV.fetch("AWS_S3_BUCKET_REPLICA")],
      "Backups" => [Dr::BackupBucket.live(site_name: site_name).bucket, ENV["AWS_S3_BUCKET_REPLICA_XTRA"].presence || "#{ENV.fetch('AWS_S3_BUCKET_REPLICA')}-backup-xtra"]
    }
    copies.each do |what, (from, to)|
      rules = begin
        s3.get_bucket_replication(bucket: from).replication_configuration.rules
      rescue Aws::S3::Errors::ReplicationConfigurationNotFoundError, Aws::S3::Errors::NoSuchBucket
        []
      end
      copied = rules.any? { |rule| rule.status == "Enabled" && rule.destination.bucket == "arn:aws:s3:::#{to}" }
      show.call(copied, "#{what}: #{from} #{copied ? 'is copied' : 'is NOT copied'} to #{to}", "see \"Protect the new region\" in docs/operations/dr/dr_automation_plan.md")
    end
    puts left.zero? ? "\n🟢 Copies are in place. Images, settings and keys: rake \"aws:dr_readiness[#{plan.stack}, #{plan.variant}, #{plan.region}, #{site_name}]\"" : "\n🔴 #{left} left to do"
  end
end

namespace :dr do
  # Sent straight away, not queued, with the app's own delivery settings, so a refusal by Amazon shows here
  desc "Send one plain test email the way this server sends email (default: SUPPORT_EMAIL_TO)"
  task :test_email, [:to] => :environment do |_t, args|
    raise "This is a drill server: it sends no email" if DrillStack.drill?

    to = args[:to].presence || ENV.fetch("SUPPORT_EMAIL_TO")
    region = EmailService.current.region.presence || ENV["AWS_REGION"]
    mail = ActionMailer::Base.mail(from: ENV.fetch("SUPPORT_EMAIL_FROM"), to: to, subject: "Recovery check: email from #{Rails.env}.#{ENV['CURRENT_SITE'].to_s.downcase} works",
                                   body: "Sent by a recovery check at #{Time.now.utc.strftime('%b %d, %Y %H:%M')} UTC through #{region}. Nothing to do.", content_type: "text/plain")
    mail.message.raise_delivery_errors = true
    mail.deliver_now
    puts "📧 Accepted by Amazon in #{region}"
  end
end
