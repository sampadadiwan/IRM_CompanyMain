require Rails.root.join('lib/drill_stack')
require 'sidekiq'
require 'etc' # page size lookup for SidekiqJobMemoryMetrics RSS reads

# Server middleware that attributes memory consumption to individual job classes.
# prometheus_exporter's built-in Sidekiq instrumentation only reports counts and
# durations per job — memory (ruby_rss / ruby_heap_*) is only known per PROCESS.
# This middleware measures each job execution and pushes two counters, which the
# Sidekiq Grafana dashboard (graphana/*/sidekiq.dashboard.json) charts by job_name:
#
#   ruby_sidekiq_job_rss_growth_bytes   — positive RSS delta across the job run.
#                                         A leaky job class accumulates a large total.
#   ruby_sidekiq_job_allocated_objects  — objects allocated during the job run.
#                                         High churn = GC pressure even without a leak.
#
# Accuracy caveat: Sidekiq runs 5 concurrent threads (plus single-threaded capsules),
# and both RSS and GC.stat are process-wide, so deltas from overlapping jobs bleed
# into each other. Attribution is therefore approximate — but over hours of traffic
# the leaky/heavy job classes still dominate their own counters, which is what the
# dashboard needs. RSS shrinking mid-job (GC/malloc_trim) is clamped to 0, not negated.
class SidekiqJobMemoryMetrics
  # Registered lazily so the class can load before PrometheusExporter's client exists.
  # Counters are remote metrics — observe() ships them to the shared exporter, which
  # applies the global "ruby_" prefix (same reason ruby_rss is "rss" in code).
  def self.rss_growth_counter
    @rss_growth_counter ||= PrometheusExporter::Client.default.register(
      :counter, 'sidekiq_job_rss_growth_bytes',
      'Cumulative positive RSS growth (bytes) observed across job executions, by job class'
    )
  end

  def self.allocations_counter
    @allocations_counter ||= PrometheusExporter::Client.default.register(
      :counter, 'sidekiq_job_allocated_objects',
      'Cumulative Ruby objects allocated during job executions, by job class'
    )
  end

  def call(worker, msg, queue)
    rss_before       = current_rss_bytes
    allocated_before = GC.stat(:total_allocated_objects)
    yield
  ensure
    # Metrics must never fail a job or mask its exception — hence rescue-all here.
    begin
      # Reuse the patched get_name below so ActiveJob wrappers resolve to the real
      # class (DocGenJob), matching the job_name label on the built-in job metrics.
      labels = {
        job_name: PrometheusExporter::Instrumentation::Sidekiq.get_name(worker.class.to_s, msg),
        queue:    queue,
      }
      rss_delta = current_rss_bytes - rss_before
      self.class.rss_growth_counter.observe(rss_delta, labels) if rss_delta.positive?
      self.class.allocations_counter.observe(GC.stat(:total_allocated_objects) - allocated_before, labels)
    rescue StandardError
      nil
    end
  end

  private

  # RSS from /proc/self/statm (resident pages × page size) — no shell-out, ~µs cost.
  # Falls back to 0 (making deltas 0, never negative garbage) on non-Linux/dev edge cases.
  def current_rss_bytes
    @page_size ||= Etc.sysconf(Etc::SC_PAGE_SIZE)
    File.read('/proc/self/statm').split[1].to_i * @page_size
  rescue StandardError
    0
  end
end

Sidekiq.configure_server do |config|
  # edits the default capsule
  config.queues = %w[critical high default low chewy agents]

  config.concurrency = 5

  # define a new capsule which processes jobs from the `serial and doc_gen` queue one at a time
  config.capsule("single-threaded") do |cap|
    cap.concurrency = 1
    cap.queues = %w[serial doc_gen ai_checks]
  end

  # New capsule for db_restore jobs
  config.capsule("db_restore") do |cap|
    cap.concurrency = 1 # run only one restore job at a time
    cap.queues = %w[db_restore]
  end

  # SidekiqCanaryJob's own thread. On a shared capsule the canary queues behind
  # whatever is running, so five long imports/exports would read as "Sidekiq is
  # not processing" and fire a false critical alert. Here it proves the process
  # is fetching and executing jobs; a backlog is the queue-latency alert's job.
  config.capsule("canary") do |cap|
    cap.concurrency = 1
    cap.queues = %w[canary]
  end

  # Support Console turns: each job holds an HTTP stream to the support machine for up to
  # 15 minutes, so they get their own threads instead of starving the default capsule. Three
  # keeps Bedrock spend bounded and stays under support_ro's 4 replica connections.
  config.capsule("support_console") do |cap|
    cap.concurrency = 3
    cap.queues = %w[support_console]
  end

  # Per-region LOCAL time anchors for the fixed-time cron strings below.
  # config/schedule.rb gets env_variant at DEPLOY time via Capistrano/whenever
  # (see maintenance_bake_at there); this file is a plain initializer loaded
  # at RAILS BOOT from the identical codebase in every region, so that
  # variable doesn't exist here. AWS_REGION — baked into .env.production.{in,us}
  # and already used the same way by db_backup_xtra.sh / the xtrabackup rake
  # tasks — is the runtime equivalent. All cron strings below are UTC (Fugit's
  # default with no TZ= prefix, confirmed by the WeeklyTaskDigestJob comment),
  # so a flat UTC time landed these jobs at ~6:30-8:30am IST — mid-morning in
  # India — same issue the maintenance window in schedule.rb had.
  in_region = ENV.fetch('AWS_REGION', '').start_with?('ap-south')

  # Not on a DR drill copy either: timed jobs there would remind or digest real users from the
  # copy, and DbRestoreJob would launch a verifier server (openspec fix-dr-drill-contacts-users)
  unless Rails.env.local? || !DrillStack.register_timed_jobs?

    # Daily off-peak maintenance block, LOCAL midnight-to-1:30am, staggered
    # 15 minutes apart so seven jobs don't all hit the DB in the same tick.
    # Ordered so data-generating jobs run before things that read what they
    # just produced, and non-essential cleanup/verification runs last:
    #   00:00 RecurringTaskGeneratorJob — today's recurring tasks exist before
    #         anything downstream looks for them
    #   00:15 MultiSiteUserSyncAllJob   — user data other jobs may reference
    #   00:20 FairValueDueJob           — prices and rates that reached their date overnight
    #                                     recompute fair values (PF-G3); before TrackingCurrencyJob,
    #                                     which writes the same fair-value fields; own slot, not
    #                                     shared with MultiSiteUserSyncAllJob (B4 review item 10)
    #   00:30 TrackingCurrencyJob
    #   00:45 CapitalRemittanceStatusJob — reads updated currency data
    #   01:00 DailyMorningJob           — general DB cleanup, after the above
    #   01:15 WebsiteLeadPurgeJob       — non-essential retention purge
    #   01:30 FaqVerificationJob        — non-essential link/staleness check, last
    # UTC per slot (FairValueDueJob: in 18:50, us 04:50): in -> 18:30/18:45/19:00/19:15/19:30/19:45/20:00 (day
    # before); us -> 04:30/04:45/05:00/05:15/05:30/05:45/06:00 (same day).
    recurring_task_cron        = in_region ? '30 18 * * *' : '30 4 * * *'
    multi_site_sync_cron       = in_region ? '45 18 * * *' : '45 4 * * *'
    tracking_currency_cron     = in_region ? '0 19 * * *'  : '0 5 * * *'
    # PF-G3: 00:20 IST (18:50 UTC) for IN, 04:50 UTC for US, 10 minutes before TrackingCurrencyJob (both write the fair-value fields)
    fair_value_due_cron        = in_region ? '50 18 * * *' : '50 4 * * *'
    capital_remittance_cron    = in_region ? '15 19 * * *' : '15 5 * * *'
    daily_morning_cron         = in_region ? '30 19 * * *' : '30 5 * * *'
    website_lead_purge_cron    = in_region ? '45 19 * * *' : '45 5 * * *'
    faq_verification_cron      = in_region ? '0 20 * * *'  : '0 6 * * *'

    # 6:00am LOCAL, after the maintenance block above has finished: in ->
    # 00:30 UTC same day; us -> 10:30 UTC splits the EDT/EST difference (same
    # "split the difference" approach as sidekiq_restart_at in
    # config/schedule.rb).
    workflow_reminder_cron = in_region ? '30 0 * * *' : '30 10 * * *'
    Sidekiq::Cron::Job.create(name: 'WorkflowAutoReminderJob', cron: workflow_reminder_cron, class: 'WorkflowAutoReminderJob')
    # capital-call-journey: re-checks every journey every 15 minutes so progress is picked up and
    # approvers are told promptly even when nobody opens the record (WorkflowEvaluateJob)
    Sidekiq::Cron::Job.create(name: 'WorkflowEvaluateJob', cron: '*/15 * * * *', class: 'WorkflowEvaluateJob')
    # integration-connections D6: requeue lost event deliveries, move 24h-failing connections to Sync failing
    Sidekiq::Cron::Job.create(name: 'IntegrationSweepJob', cron: '*/5 * * * *', class: 'IntegrationSweepJob')
    # add-jarvis-outbox card ⑧: hourly at :07 - expire, withdraw what no longer applies, expire proposals, re-queue stuck approvals
    Sidekiq::Cron::Job.create(name: 'AgentOutboxUpkeepJob', cron: '7 * * * *', class: 'AgentOutboxUpkeepJob')
    # CKYC 2.0 (openspec/changes/archive/2026-12-24-ckyc-2-0-digio): India only, and only with CKYC_VERSION=2 (the rule of Ckyc.v2?,
    # repeated as the app isn't loaded yet). Otherwise their entries are removed, so a server switched back
    # to CKYC 1.0 (restore-ckyc-1-0) stops scheduling them. Registrations: send retries + registry status (⑧);
    # decision expiry at 03:15 IST.
    ckyc_v2_jobs = { 'CkycStatusPollJob' => '*/5 * * * *', 'CkycDecisionExpiryJob' => '45 21 * * *' }
    if in_region && ENV['CKYC_VERSION'].to_s.strip == '2'
      ckyc_v2_jobs.each { |name, cron| Sidekiq::Cron::Job.create(name:, cron:, class: name) }
    else
      ckyc_v2_jobs.each_key { |name| Sidekiq::Cron::Job.destroy(name) }
    end
    # Certificate expiry runs under both versions (restore-ckyc-1-0 D18): 1.0's key is watched through the
    # connection's signing certificate. India only, as CKYC is. At 03:00 IST (21:30 UTC).
    if in_region
      Sidekiq::Cron::Job.create(name: 'CkycCertificateExpiryJob', cron: '30 21 * * *', class: 'CkycCertificateExpiryJob')
    else
      Sidekiq::Cron::Job.destroy('CkycCertificateExpiryJob')
    end
    # CKYC 1.0 and direct KRA leave through tinyproxy on each client's own server: emails ops when one stops working.
    # India only; checks the server IPs saved on the connections, so it does nothing until there is one.
    if in_region
      Sidekiq::Cron::Job.create(name: 'CkycProxyCheckJob', cron: '*/5 * * * *', class: 'CkycProxyCheckJob')
    else
      Sidekiq::Cron::Job.destroy('CkycProxyCheckJob')
    end
    # fund-compliance-monitoring: hourly tick; each entity's runs start at 02:00 and its digest at 08:00 in
    # the entity's own time zone, so one UTC-agnostic hourly cron serves every region (task 1.12, R67).
    Sidekiq::Cron::Job.create(name: 'ComplianceScheduleJob', cron: '5 * * * *', class: 'ComplianceScheduleJob')
    # Evergreen jobs follow the same per-region LOCAL anchors as the jobs above (review fix 10, 10 Oct
    # 2026). They used flat UTC times, which in the US region put the investor reminders and team
    # alerts at ~11:30pm Eastern the evening before.
    # Evergreen funds: generate upcoming dealing dates (and their journeys) daily (open-ended-funds H16).
    # 01:45 LOCAL, right after the maintenance block ends at 01:30: in -> 20:15 UTC (day before);
    # us -> 06:15 UTC.
    dealing_date_generate_cron = in_region ? '15 20 * * *' : '15 6 * * *'
    Sidekiq::Cron::Job.create(name: 'DealingDateGenerateJob', cron: dealing_date_generate_cron, class: 'DealingDateGenerateJob')
    # Evergreen funds: daily reminders, cut-off summaries and overdue checks (open-ended-funds § Notifications).
    # 08:00 LOCAL, before the working day: in -> 02:30 UTC; us -> 12:30 UTC (splits EDT/EST, as above).
    evergreen_notifications_cron = in_region ? '30 2 * * *' : '30 12 * * *'
    Sidekiq::Cron::Job.create(name: 'EvergreenNotificationsJob', cron: evergreen_notifications_cron, class: 'EvergreenNotificationsJob')
    # Drives ALL support agent schedules (AgentSchedule → AgentRunnerJob): scans
    # due schedules and enqueues runs. Was never cron-registered before, so no
    # scheduled agent (incl. the SideLetterObligationAgent daily enforcement
    # pass) ever fired outside manual runs. NOTE: on first deploy this activates
    # any stored enabled schedules whose next_run_at has already passed.
    Sidekiq::Cron::Job.create(name: 'SchedulerPollingJob', cron: 'every 10 minutes', class: 'SchedulerPollingJob')
    # LP mobile app: Expo push receipts (dead phones) and delivery-log retention (lp-mobile-app X10).
    # Does nothing in a region without an Expo access token.
    Sidekiq::Cron::Job.create(name: 'ExpoPushReceiptsJob', cron: '*/15 * * * *', class: 'ExpoPushReceiptsJob')
    # ReportSchedules can be due any hour of the day, so this stays on an
    # always-on hourly cadence rather than joining the off-peak block above.
    # Was `runner "ReportBuilderSchedulerJob.perform_later"` from
    # config/schedule.rb — a full Rails boot 24x/day just to enqueue one job;
    # sidekiq-cron can invoke the job class directly.
    Sidekiq::Cron::Job.create(name: 'ReportBuilderSchedulerJob', cron: 'every 1 hour', class: 'ReportBuilderSchedulerJob')
    # "Describe it" drafts left unsaved for 7 days (report-builder-assistant E10); 02:30 UTC, off-peak
    Sidekiq::Cron::Job.create(name: 'ReportDraftCleanupJob', cron: '30 2 * * *', class: 'ReportDraftCleanupJob')
    # M11 (OWASP 2026-11) security event trail (design card ⑧). The Monday review pack at 07:00 LOCAL:
    # in -> 01:30 UTC Monday; us -> 12:00 UTC Monday (splits EDT/EST, as above). It mails the region's
    # SECURITY_EVENTS_WEEKLY_TO and sends nothing when that is unset.
    Sidekiq::Cron::Job.create(name: 'SecurityEventWeeklyPackJob', cron: in_region ? '30 1 * * 1' : '0 12 * * 1', class: 'SecurityEventWeeklyPackJob')
    # Nightly retention purge (13 months), off-peak LOCAL: in -> 21:15 UTC (02:45 IST); us -> 07:15 UTC
    Sidekiq::Cron::Job.create(name: 'SecurityEventPurgeJob', cron: in_region ? '15 21 * * *' : '15 7 * * *', class: 'SecurityEventPurgeJob')
    # Fund financial statements: "Changed since locked" for every locked statement, one at a time, off-peak LOCAL
    # 02:15: in -> 20:45 UTC (day before); us -> 06:45 UTC. Screens only read the stored result (FinancialStatementDriftJob).
    Sidekiq::Cron::Job.create(name: 'FinancialStatementDriftJob', cron: in_region ? '45 20 * * *' : '45 6 * * *', class: 'FinancialStatementDriftJob')

    Sidekiq::Cron::Job.create(name: 'RecurringTaskGeneratorJob', cron: recurring_task_cron, class: 'RecurringTaskGeneratorJob')
    # Weekly task digest — Friday (docs/modules/tasks/weekly_task_digest_prd.md). Server
    # clocks are UTC regardless of region (see the sidekiq_restart_at comment in
    # config/schedule.rb), so this expression is UTC: 11:30 UTC Friday is 5:00pm IST
    # and 7:30am US Eastern. Override per region with WEEKLY_TASK_DIGEST_CRON rather
    # than editing this line. The job itself sends nothing until an entity turns on
    # entity_setting.weekly_task_digest_enabled.
    Sidekiq::Cron::Job.create(name: 'WeeklyTaskDigestJob', cron: ENV.fetch('WEEKLY_TASK_DIGEST_CRON', '30 11 * * 5'), class: 'WeeklyTaskDigestJob')
    Sidekiq::Cron::Job.create(name: 'MultiSiteUserSyncAllJob', cron: multi_site_sync_cron, class: 'MultiSiteUserSyncAllJob')
    # Confirms both regions still share CROSS_INSTANCE_SECRET. Hourly and always-on rather
    # than in the off-peak block above: a divergence breaks EVERY region switch, and the
    # 90-minute cache TTL on the result assumes an hourly cadence.
    Sidekiq::Cron::Job.create(name: 'CrossSiteTrustCheckJob', cron: ENV.fetch('CROSS_SITE_TRUST_CRON', 'every 1 hour'), class: 'CrossSiteTrustCheckJob')
    # PF-G3: a price or rate that reaches its date overnight (or a rate edited in place) recomputes the
    # holdings it prices; runs before TrackingCurrencyJob, which writes the same fair-value fields
    Sidekiq::Cron::Job.create(name: 'FairValueDueJob', cron: fair_value_due_cron, class: 'FairValueDueJob')
    Sidekiq::Cron::Job.create(name: 'TrackingCurrencyJob', cron: tracking_currency_cron, class: 'TrackingCurrencyJob')
    # fund-market-data: ECB publishes its reference rates around 16:00 CET on TARGET business days;
    # load them at 15:30 UTC on weekdays in both regions (FxFeedJob skips weekends itself).
    Sidekiq::Cron::Job.create(name: 'FxFeedJob', cron: '30 15 * * 1-5', class: 'FxFeedJob')
    # fund-market-data: NSE/BSE publish their daily bhavcopy by about 19:00 IST and AMFI its NAVs by
    # about 21:00 IST; load prices at 16:00 UTC (21:30 IST) on weekdays.
    Sidekiq::Cron::Job.create(name: 'PriceFeedJob', cron: '0 16 * * 1-5', class: 'PriceFeedJob')
    # fund-market-data: one reminder 5 business days before an open derivative contract expires
    Sidekiq::Cron::Job.create(name: 'DerivativeExpiryJob', cron: '30 3 * * *', class: 'DerivativeExpiryJob')
    # debt-fund-management: refresh every loan's position (overdue, accrued) and send the morning summary, 07:00 LOCAL:
    # in -> 01:30 UTC; us -> 11:00 UTC (06:00 in winter)
    Sidekiq::Cron::Job.create(name: 'LoanDailyJob', cron: in_region ? '30 1 * * *' : '0 11 * * *', class: 'LoanDailyJob')
    # us-spv-filings: work out what each US SPV owes (01:00 US Eastern, once the US day has turned), then remind an hour
    # later; the SEC's public record is read weekly, on Sunday. Only firms with the SPV feature on
    Sidekiq::Cron::Job.create(name: 'SpvFilingNightlyJob', cron: '0 6 * * *', class: 'SpvFilingNightlyJob')
    Sidekiq::Cron::Job.create(name: 'SpvFilingReminderJob', cron: '0 7 * * *', class: 'SpvFilingReminderJob')
    Sidekiq::Cron::Job.create(name: 'SpvFormDSweepJob', cron: '0 8 * * 0', class: 'SpvFormDSweepJob')
    # us-spv-investor-onboarding: members' evidence and W-8s about to run out, and investor limits, 03:00 US Eastern
    Sidekiq::Cron::Job.create(name: 'SpvComplianceNightlyJob', cron: '0 8 * * *', class: 'SpvComplianceNightlyJob')
    # support-console: purge conversations 90 days after their last message (and their machine
    # transcripts), and close turns left running by a restart.
    Sidekiq::Cron::Job.create(name: 'SupportConsoleRetentionJob', cron: '0 21 * * *', class: 'SupportConsoleRetentionJob')
    # support-console: stop the support machine after 15 minutes with no questions (the next one starts it)
    Sidekiq::Cron::Job.create(name: 'SupportConsoleIdleStopJob', cron: 'every 10 minutes', class: 'SupportConsoleIdleStopJob')
    # add-support-assistant: delete read-log rows after 90 days, once a day (a full pass over the table)...
    Sidekiq::Cron::Job.create(name: 'SupportAssistantReadRetentionJob', cron: '0 21 * * *', class: 'SupportAssistantReadRetentionJob',
                              args: ['purge'])
    # ...and close Support Assistant turns a restart left running, so the chat's question box works again
    Sidekiq::Cron::Job.create(name: 'SupportAssistantStaleTurnsJob', cron: 'every 10 minutes', class: 'SupportAssistantReadRetentionJob',
                              args: ['stale_turns'])
    # add-jarvis-voice-spike: delete Jarvis turn and lookup records past each firm's retention (default 90 days), once a day
    Sidekiq::Cron::Job.create(name: 'JarvisRetentionJob', cron: '30 21 * * *', class: 'JarvisRetentionJob')
    # add-jarvis-slow-brain: fail deep runs a dead worker left running for over 6 minutes (the user sees the failure card)
    Sidekiq::Cron::Job.create(name: 'JarvisDeepRunSweepJob', cron: 'every 10 minutes', class: 'JarvisDeepRunSweepJob')
    # add-jarvis-wow: every 15 minutes note overdue calls, expired KYCs, large payments and new documents for the Jarvis briefing
    Sidekiq::Cron::Job.create(name: 'JarvisBriefingSweepJob', cron: '*/15 * * * *', class: 'JarvisBriefingSweepJob')

    # Used to cleanup various models in the DB
    Sidekiq::Cron::Job.create(name: 'DailyMorningJob', cron: daily_morning_cron, class: 'DailyMorningJob')
    # Update the overdue status of remittances
    Sidekiq::Cron::Job.create(name: 'CapitalRemittanceStatusJob', cron: capital_remittance_cron, class: 'CapitalRemittanceStatusJob')
    # Was `rake "website_leads:purge"` from config/schedule.rb — see
    # WebsiteLeadPurgeJob for why it moved here.
    Sidekiq::Cron::Job.create(name: 'WebsiteLeadPurgeJob', cron: website_lead_purge_cron, class: 'WebsiteLeadPurgeJob')
    # Flags published user-guide FAQs whose paths or links broke, or that are overdue for re-verification.
    Sidekiq::Cron::Job.create(name: 'FaqVerificationJob', cron: faq_verification_cron, class: 'FaqVerificationJob')
    # Check the S3 bucket for the backup
    Sidekiq::Cron::Job.create(name: 'S3CheckJob', cron: 'every 1 hour', class: 'S3CheckJob') if Rails.env.production?
    # Alert when DB backups (xtrabackup buckets, primary + cross-region replica)
    # go stale — catches dead cron, unarmed marker, broken replication, IAM drift.
    # Deliberately NOT production-gated: staging backups silently died on
    # 2026-06-08 and the gap went unnoticed for a month until a DR drill
    # restored a 30-day-old database. Staging monitors its own buckets.
    Sidekiq::Cron::Job.create(name: 'DbBackupFreshnessJob', cron: 'every 1 hour', class: 'DbBackupFreshnessJob')
    # Records that a job actually ran; "Sidekiq Canary Stale" fires when it stops.
    # See SidekiqCanaryJob for why process liveness alone missed stuck workers.
    Sidekiq::Cron::Job.create(name: 'SidekiqCanaryJob', cron: '* * * * *', class: 'SidekiqCanaryJob')

    # Sunday 11:59pm LOCAL: in -> 18:29 UTC the same Sunday; us -> 04:29 UTC
    # Monday (the local instant is close enough to midnight that the +4:30h
    # US split pushes it across into the next UTC day — the day-of-week
    # field has to shift too, not just the hour).
    esign_cleanup_cron = in_region ? '29 18 * * 0' : '29 4 * * 1'
    # Cleanup the old logs for ESign
    Sidekiq::Cron::Job.create(name: 'EsignLogCleanupJob', cron: esign_cleanup_cron, class: 'EsignLogCleanupJob')
    # SkippedNotificationReportJob is NOT cron-scheduled — ApplicationMailer#record_notification_skip
    # enqueues it directly (with a delay) the moment a recipient is actually skipped, so it never
    # runs on a timer when nothing happened. See that method for details.

    if Rails.env.production?
      # Snapshot the funds at the end of every quarter March, June, September and December
      Sidekiq::Cron::Job.create(name: 'FundSnapshotJob', cron: '0 2 31 3,12 *', class: 'FundSnapshotJob')
      Sidekiq::Cron::Job.create(name: 'FundSnapshotJob', cron: '0 2 30 6,9 *', class: 'FundSnapshotJob')
      Sidekiq::Cron::Job.create(name: 'ReplicationHealthJob', cron: 'every 5 minutes', class: 'ReplicationHealthJob')
    end

    Sidekiq::Cron::Job.create(name: 'DbRestoreJob', cron: 'every 4 hours', class: 'DbRestoreJob') if Rails.env.production? # Rails.env.staging? works # rubocop:disable Rails/UnknownEnv

    # Sidekiq::Cron::Job.create(name: 'Weekly Compliance Checks', cron: '59 23 * * 0', class: 'Com')
  end
end

Sidekiq.default_configuration[:max_retries] = 2

Sidekiq.configure_server do |config|
  require 'prometheus_exporter/instrumentation'

  # prometheus_exporter knows how to unwrap the old ActiveJob wrapper class name but not the
  # new one used by Rails 7+ with Sidekiq 7+. Extend get_name to handle both so the real
  # job class (e.g. DocGenJob) appears in Prometheus instead of "Sidekiq::ActiveJob::Wrapper".
  #
  # Strings are hardcoded rather than referencing gem constants (JOB_WRAPPER_CLASS_NAME,
  # DELAYED_CLASS_NAMES) because those constants vary across prometheus_exporter versions
  # and cause NameError when the production gem version differs from development.
  PrometheusExporter::Instrumentation::Sidekiq.class_eval do
    ACTIVEJOB_WRAPPER_NAMES = [
      "ActiveJob::QueueAdapters::SidekiqAdapter::JobWrapper", # Rails <7 / old Sidekiq adapter
      "Sidekiq::ActiveJob::Wrapper",                          # Sidekiq 7+ native ActiveJob wrapper
    ].freeze

    DELAYED_WRAPPER_NAMES = %w[
      Sidekiq::Extensions::DelayedClass
      Sidekiq::Extensions::DelayedModel
      Sidekiq::Extensions::DelayedMailer
    ].freeze

    def self.get_name(class_name, msg)
      if ACTIVEJOB_WRAPPER_NAMES.include?(class_name)
        get_job_wrapper_name(msg)
      elsif DELAYED_WRAPPER_NAMES.include?(class_name)
        get_delayed_name(msg, class_name)
      else
        class_name
      end
    end
  end

  config.server_middleware do |chain|
    chain.add PrometheusExporter::Instrumentation::Sidekiq
    # Per-job memory attribution (RSS growth + allocations) — see class comment above.
    chain.add SidekiqJobMemoryMetrics
  end
  config.death_handlers << PrometheusExporter::Instrumentation::Sidekiq.death_handler
  config.on :startup do
    PrometheusExporter::Instrumentation::Process.start type: 'sidekiq'
    PrometheusExporter::Instrumentation::SidekiqProcess.start
    PrometheusExporter::Instrumentation::SidekiqQueue.start
    PrometheusExporter::Instrumentation::SidekiqStats.start
    # YJIT state and memory for this process (see YjitMetrics in config/initializers/prometheus.rb)
    YjitMetrics.start(type: 'sidekiq')
  end
end

# Sidekiq.redis(&:flushdb)
