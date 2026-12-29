# Settings for the load test server. Loaded from config/environments/development.rb only when LOAD_TEST=1,
# so it keeps the development credentials but behaves like production where timings depend on it.
# Design: docs/engineering/load_test_design.md

# Point both connections at the database copy. Set here, not in config/database.yml: irm-rs reads that file
# with a plain YAML parser and cannot run Ruby in it.
%w[DATABASE_URL PRIMARY_REPLICA_DATABASE_URL].each do |name|
  ENV[name] = "mysql2://root:root@127.0.0.1:3306/IRM_loadtest"
end

Rails.application.configure do
  # Load all code once and never check for changes
  config.enable_reloading = false
  config.eager_load = true
  config.action_view.cache_template_loading = true

  # Development's logging extras cost time on every query and render
  config.log_level = :info
  config.active_record.verbose_query_logs = false
  config.active_job.verbose_enqueue_logs = false
  config.active_record.migration_error = false
  config.action_view.annotate_rendered_view_with_filenames = false
  config.server_timing = false

  # Keep the load test's log apart from the dev server's
  config.logger = ActiveSupport::TaggedLogging.new(ActiveSupport::Logger.new(Rails.root.join("log/load_test.log")))

  # Cache as production does
  config.action_controller.perform_caching = true
  config.action_controller.enable_fragment_cache_logging = false
  config.cache_store = :solid_cache_store

  # Nothing leaves this machine: files on disk, mail kept in memory (which also stops error mails opening tabs)
  config.active_storage.service = :local
  config.action_mailer.delivery_method = :test

  config.after_initialize do
    # Own search indices: dev's have no prefix, and the copy reuses dev's record IDs
    Chewy.settings = Chewy.settings.merge(prefix: "loadtest")

    # The speed badge profiler adds work to every request
    Rack::MiniProfiler.config.enabled = false if defined?(Rack::MiniProfiler)

    # Queries over 200 ms go to the run folder. Literal values are blanked, so no names or emails are written.
    slow_log = ENV.fetch("LOAD_TEST_SLOW_LOG", Rails.root.join("log/load_test_slow.log").to_s)
    ActiveSupport::Notifications.subscribe("sql.active_record") do |_name, started, finished, _id, payload|
      ms = (finished - started) * 1000
      next if ms < 200

      sql = payload[:sql].gsub(/'(?:[^'\\]|\\.|'')*'|"(?:[^"\\]|\\.)*"/, "?").squish
      File.write(slow_log, "#{ms.round}ms #{sql[0, 2000]}\n", mode: "a")
    end
  end
end
