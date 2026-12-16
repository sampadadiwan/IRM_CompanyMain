# Fixture for the Support Assistant code copy (S-3): the registrations the copy turns into scheduled_jobs.md
Sidekiq.configure_server do |config|
  config.queues = %w[default]
  in_region = ENV.fetch('AWS_REGION', '').start_with?('ap-south')

  unless Rails.env.local? || !DrillStack.register_timed_jobs?
    # business jobs: shown with their timing
    Sidekiq::Cron::Job.create(name: 'FixtureRemittanceStatusJob', cron: in_region ? '15 19 * * *' : '15 5 * * *', class: 'FixtureRemittanceStatusJob')
    Sidekiq::Cron::Job.create(name: 'FixtureReminderJob', cron: '*/15 * * * *', class: 'FixtureReminderJob')
    # ops jobs: never listed. Command for the box: bundle exec rake fixture:backup[/var/backups]
    Sidekiq::Cron::Job.create(name: 'S3CheckJob', cron: 'every 1 hour', class: 'S3CheckJob') if Rails.env.production?
    Sidekiq::Cron::Job.create(name: 'DbBackupFreshnessJob', cron: 'every 1 hour', class: 'DbBackupFreshnessJob')
  end
end
