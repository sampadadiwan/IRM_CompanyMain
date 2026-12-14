require 'net/http'
require 'uri'
require 'json'
require 'base64'
require 'yaml'
require 'fileutils'

namespace :grafana do
  desc "Apply all Grafana provisioning — contact points, alert rules, dashboard patches"
  task provision: :environment do
    GrafanaProvisioner.new.run_all
  end

  namespace :provision do
    desc "Apply contact points and notification policy only"
    task contact_points: :environment do
      p = GrafanaProvisioner.new
      p.provision_contact_points
      p.provision_notification_policy
    end

    desc "Apply alert rules only (idempotent — deletes and recreates rules in the folder)"
    task alert_rules: :environment do
      GrafanaProvisioner.new.provision_alert_rules
    end

    desc "Patch dashboards (fix queries, add panels/variables) and save JSON to config/grafana/dashboards/"
    task dashboards: :environment do
      GrafanaProvisioner.new.provision_dashboards
    end

    desc "Save current live dashboard JSON to config/grafana/dashboards/ without patching (for initial backup)"
    task save: :environment do
      GrafanaProvisioner.new.save_dashboards
    end

    desc "Create/update the CapHive Overview dashboard (current-state stat panels for all systems)"
    task overview_dashboard: :environment do
      GrafanaProvisioner.new.provision_overview_dashboard
    end

    desc "Create/update read-only viewer users defined in grafana_provision.yml (requires GRAFANA_VIEWER_PASSWORD)"
    task viewer_users: :environment do
      GrafanaProvisioner.new.provision_viewer_users
    end
  end
end

class GrafanaProvisioner
  CONFIG_FILE  = Rails.root.join('config', 'initializers', 'observability', 'grafana_provision.yml')
  GRAPHANA_DIR = Rails.root.join('config', 'initializers', 'observability', 'graphana')

  # Map Grafana dashboard UID → filename used in dash_dir (matches pre-existing naming convention)
  DASH_FILENAMES = {
    'rYdddlPWk'      => 'node.dashboard.json',
    'L-0CZ_WVk'      => 'rails.dashboard.json',
    'caphive-sidekiq' => 'sidekiq.dashboard.json',
    'mysql-overview'  => 'mysql.dashboard.json',
  }.freeze

  # MySQL Overview's replication queries, by panel title then target refId.
  # mysqld_exporter names the replica metrics after SHOW REPLICA STATUS columns, and the naming
  # depends on the exporter: IN emits the old *_master / slave_* names, US the *_source / replica_*
  # names. The board was hand-made per region and drifted - IN's "Binlog Accumulation" queried
  # mysql_slave_status_master_log_pos, which neither region emits, so it read "No data" (2026-11-10).
  # Every query here is "new name or old name": one board, right in both regions, and still right
  # after an exporter upgrade - the same approach as the "MySQL Replication Lag Critical" alert rule.
  MYSQL_REPLICA_SELECTOR = '{instance=~"$instance"}'.freeze
  # One replica metric under either naming, e.g. seconds_behind_source / seconds_behind_master
  MYSQL_REPLICA_METRIC = lambda do |source_name, master_name|
    "mysql_slave_status_#{source_name}#{MYSQL_REPLICA_SELECTOR} or mysql_slave_status_#{master_name}#{MYSQL_REPLICA_SELECTOR}"
  end
  MYSQL_LAG = MYSQL_REPLICA_METRIC.call('seconds_behind_source', 'seconds_behind_master')
  MYSQL_IO_RUNNING = MYSQL_REPLICA_METRIC.call('replica_io_running', 'slave_io_running')
  MYSQL_SQL_RUNNING = MYSQL_REPLICA_METRIC.call('replica_sql_running', 'slave_sql_running')
  # Relay-log bytes received but not yet applied: read position - executed position
  MYSQL_BINLOG_GAP =
    "(mysql_slave_status_read_source_log_pos#{MYSQL_REPLICA_SELECTOR} - mysql_slave_status_exec_source_log_pos#{MYSQL_REPLICA_SELECTOR}) or " \
    "(mysql_slave_status_read_master_log_pos#{MYSQL_REPLICA_SELECTOR} - mysql_slave_status_exec_master_log_pos#{MYSQL_REPLICA_SELECTOR})".freeze
  MYSQL_OVERVIEW_REPLICATION = {
    'Replication Lag' => { 'A' => "max(#{MYSQL_LAG})" },
    'Replication Lag (Seconds Behind Master)' => { 'A' => MYSQL_LAG },
    'IO Thread Running' => { 'A' => MYSQL_IO_RUNNING },
    'SQL Thread Running' => { 'A' => MYSQL_SQL_RUNNING },
    'Replication I/O & SQL Thread Status' => { 'A' => MYSQL_IO_RUNNING, 'B' => MYSQL_SQL_RUNNING },
    'Binlog Accumulation (Primary → Replica gap)' => { 'A' => MYSQL_BINLOG_GAP }
  }.freeze

  # graphana.caphive.com and graphana.caphive.us are two SEPARATE Grafana instances (IN and US
  # regions), each with their own Prometheus/servers. Saving both to the same JSON files silently
  # clobbers whichever was pushed second — dash_dir is namespaced per-region by host to prevent that.
  REGION_BY_HOST = {
    'graphana.caphive.com' => 'in',
    'graphana.caphive.us'  => 'us',
  }.freeze

  def initialize
    @cfg = {
      url:  ENV.fetch('GRAFANA_URL',  'https://graphana.caphive.com'),
      user: ENV.fetch('GRAFANA_USER', 'admin'),
      pass: ENV.fetch('GRAFANA_PASS', ''),
    }
    @spec = YAML.safe_load_file(CONFIG_FILE, symbolize_names: true)
    puts "Target: #{@cfg[:url]}"
  end

  def region
    host = URI.parse(@cfg[:url]).host.to_s
    REGION_BY_HOST[host] || host.gsub(/[^a-z0-9]+/i, '_')
  end

  def dash_dir
    GRAPHANA_DIR.join(region)
  end

  def run_all
    provision_contact_points
    provision_notification_policy
    provision_alert_rules
    provision_dashboards
    provision_overview_dashboard
    provision_viewer_users
    puts "\nDone. Commit config/initializers/observability/ to version control."
  end

  # ── Contact points ──────────────────────────────────────────────────────────

  def provision_contact_points
    puts "\n=== Contact Points ==="
    existing = get('/api/v1/provisioning/contact-points')
    # get/put/post swallow HTTP errors and return the error body, so a wrong GRAFANA_PASS
    # would otherwise look like an empty list and every contact point "Created".
    raise "Cannot list contact points on #{@cfg[:url]}: #{existing.inspect.truncate(300)}" unless existing.is_a?(Array)

    resolved_points = @spec[:contact_points].map do |cp|
      # Expand ${VAR_NAME} placeholders so secrets stay out of the YAML
      resolved = deep_expand_env(cp, strict: true)
      found    = existing.find { |e| e['name'] == cp[:name].to_s }
      if found
        put("/api/v1/provisioning/contact-points/#{found['uid']}", resolved)
        puts "  Sent update: #{cp[:name]}"
      else
        post('/api/v1/provisioning/contact-points', resolved)
        puts "  Sent create: #{cp[:name]}"
      end
      resolved
    end

    verify_webhook_contact_points!(resolved_points)
  end

  # Reads the webhook contact points back from Grafana's live Alertmanager config and
  # raises unless each carries exactly what was sent. The HTTP helpers ignore status
  # codes, so a rejected PUT (bad setting, 401) printed "Updated" and left the old,
  # broken contact point in place — the way the WhatsApp webhook ran for months with an
  # ignored header and an empty token. authorization_credentials is a secure field that
  # Grafana never returns; secureFields only says whether it is set.
  VERIFIED_WEBHOOK_SETTINGS = %i[url httpMethod authorization_scheme username].freeze
  # Secure fields: Grafana never returns the value, only secureFields.<name> == true.
  # password carries the token today (Bearer is broken in 9.3.2, see grafana_provision.yml).
  VERIFIED_WEBHOOK_SECURE_FIELDS = %i[authorization_credentials password].freeze

  def verify_webhook_contact_points!(resolved_points)
    config = get('/api/alertmanager/grafana/config/api/v1/alerts')
    receivers = Array(config.dig('alertmanager_config', 'receivers'))
    raise "Cannot read the Alertmanager config on #{@cfg[:url]} to verify contact points" if receivers.empty?

    resolved_points.select { |cp| cp[:type].to_s == 'webhook' }.each do |cp|
      live = receivers.find { |r| r['name'] == cp[:name].to_s }&.dig('grafana_managed_receiver_configs', 0)
      raise "Contact point '#{cp[:name]}' is missing on #{@cfg[:url]} after provisioning" unless live

      settings = cp[:settings] || {}
      VERIFIED_WEBHOOK_SETTINGS.each do |key|
        next unless settings.key?(key)
        next if live.dig('settings', key.to_s).to_s == settings[key].to_s

        raise "Contact point '#{cp[:name]}' on #{@cfg[:url]}: #{key} is #{live.dig('settings', key.to_s).inspect}, " \
              "expected #{settings[key].inspect} — the update was rejected"
      end
      # Every secure field the spec sends must be stored on the live contact point
      VERIFIED_WEBHOOK_SECURE_FIELDS.each do |key|
        next unless settings.key?(key)
        next if live.dig('secureFields', key.to_s) == true

        raise "Contact point '#{cp[:name]}' on #{@cfg[:url]}: #{key} is not set — the update was rejected"
      end

      puts "  Verified: #{cp[:name]} -> #{live.dig('settings', 'url')}"
    end
  end

  # Recursively expand ${VAR_NAME} in all string values, from ENV or — for the webhook
  # URL and token — from the region being provisioned (see region_placeholder).
  #
  # strict: a missing value aborts. Contact points are expanded strictly: a missing value
  # used to become "", which Grafana accepts — that is how the WhatsApp contact point went
  # live with an empty webhook token and answered every alert 401 (found 2026-09-27).
  # Viewer users stay lenient: they deliberately skip when GRAFANA_VIEWER_PASSWORD is unset.
  def deep_expand_env(obj, strict: false)
    case obj
    when Hash   then obj.transform_values { |v| deep_expand_env(v, strict:) }
    when Array  then obj.map { |v| deep_expand_env(v, strict:) }
    when String then obj.gsub(/\$\{([A-Z0-9_]+)\}/) { placeholder_value(::Regexp.last_match(1), strict:) }
    else obj
    end
  end

  # IN and US are independent environments: each Grafana alerts through its OWN region's
  # app, authenticated with that app's token. Keyed by #region (from GRAFANA_URL's host).
  REGION_TARGETS = {
    'in' => { env_name: 'production.in', app_url: 'https://app.caphive.com' },
    'us' => { env_name: 'production.us', app_url: 'https://app.caphive.us' }
  }.freeze

  # Every title the Data Box row has ever had on Rails Metrics. The patch strips them all and adds
  # the current set back, so a re-run reconciles the live board (e.g. panels that moved to the
  # Elasticsearch / Redis dashboards are removed, a fixed expression replaces the old one).
  DATA_BOX_PANEL_TITLES = [
    'Data Box', 'Data Box Memory by Service', 'MySQL Memory by Area (top 8)',
    # moved to the Elasticsearch / Redis dashboards (2026-11-09)
    'Elasticsearch Heap (used vs max)', 'Redis Memory (used vs maxmemory)', 'Elasticsearch Index Size (primary)',
  ].freeze

  # Dedicated dashboards for the data box's Elasticsearch and Redis, built from code like the
  # CapHive Overview (so they exist in a fresh Grafana too). Metrics come from
  # elasticsearch_exporter / redis_exporter (rake observability:data_box_exporters).
  SERVICE_DASHBOARDS = {
    'caphive-elasticsearch' => { title: 'Elasticsearch', file: 'elasticsearch.dashboard.json', build: :build_elasticsearch_dashboard },
    'caphive-redis' => { title: 'Redis', file: 'redis.dashboard.json', build: :build_redis_dashboard },
  }.freeze

  # Always derived from the Grafana being provisioned, never from ENV: the old YAML told
  # operators to `export GRAFANA_WEBHOOK_TOKEN`, and a token left in the shell from an IN
  # run would otherwise be pushed to the US Grafana (IN and US are independent).
  REGION_DERIVED_PLACEHOLDERS = %w[GRAFANA_WEBHOOK_URL GRAFANA_WEBHOOK_TOKEN].freeze

  def placeholder_value(name, strict:)
    derived = REGION_DERIVED_PLACEHOLDERS.include?(name)
    value = derived ? region_placeholder(name) : ENV.fetch(name, nil)
    warn "  Ignoring ENV #{name}: it is always taken from region '#{region}'" if derived && ENV[name].present? && ENV[name] != value
    raise "#{name} is not set (ENV, or derived for region '#{region}') — refusing to provision an empty value" if strict && value.blank?

    value.to_s
  end

  # Placeholders resolved from the region being provisioned.
  def region_placeholder(name)
    case name
    when 'GRAFANA_WEBHOOK_URL'   then "#{region_target.fetch(:app_url)}/grafana/alert"
    when 'GRAFANA_WEBHOOK_TOKEN' then region_credentials[:grafana_webhook_token].presence
    end
  end

  def region_target
    REGION_TARGETS.fetch(region) { raise "No region target for Grafana host '#{region}' — add it to REGION_TARGETS" }
  end

  def region_credentials
    env_name = region_target.fetch(:env_name)
    key_path = Rails.root.join('config', 'credentials', "#{env_name}.key")
    raise "Key file not found for '#{env_name}' at #{key_path}" unless File.exist?(key_path)

    Rails.application.encrypted(Rails.root.join('config', 'credentials', "#{env_name}.yml.enc"), key_path: key_path)
  end

  # ── Notification policy ─────────────────────────────────────────────────────

  def provision_notification_policy
    puts "\n=== Notification Policy ==="
    put('/api/v1/provisioning/policies', @spec[:notification_policy])
    puts "  Applied (receiver: #{@spec[:notification_policy][:receiver]})"
  end

  # ── Alert rules ─────────────────────────────────────────────────────────────

  def provision_alert_rules
    puts "\n=== Alert Rules ==="
    ds_uid     = datasource_uid
    folder_uid = ensure_folder(@spec[:alert_folder].to_s)
    puts "  Datasource UID: #{ds_uid}  |  Folder UID: #{folder_uid}"

    # GET /api/v1/provisioning/alert-rules returns 404 on this Grafana version.
    # Fetch all ruler namespaces (no folder path = no encoding issue), filter by folder name.
    folder_name  = @spec[:alert_folder].to_s
    all_ruler    = get('/api/ruler/grafana/api/v1/rules')
    folder_groups = (all_ruler.is_a?(Hash) ? (all_ruler[folder_name] || []) : [])
    existing_uids = folder_groups.flat_map do |group|
      (group['rules'] || []).filter_map { |r| r.dig('grafana_alert', 'uid') }
    end
    puts "  Found #{existing_uids.size} existing rules to delete"
    existing_uids.each do |uid|
      delete("/api/v1/provisioning/alert-rules/#{uid}")
      puts "  Deleted: #{uid}"
    end

    @spec[:alert_rules].each do |rule|
      payload = build_alert_rule(rule, folder_uid, ds_uid)
      result  = post('/api/v1/provisioning/alert-rules', payload)
      if result['uid']
        puts "  Created: #{rule[:title]}"
      else
        puts "  ERROR creating #{rule[:title]}: #{result.inspect}"
      end
    end
  end

  # ── Dashboards ──────────────────────────────────────────────────────────────

  def provision_dashboards
    puts "\n=== Dashboards ==="
    FileUtils.mkdir_p(dash_dir)

    @spec[:dashboards].each do |spec|
      uid  = spec[:uid].to_s
      data = get("/api/dashboards/uid/#{uid}")
      unless data['dashboard']
        puts "  SKIP #{uid}: not found on server"
        next
      end

      board = data['dashboard']
      puts "  Patching: #{board['title']} (#{uid})"

      (spec[:patches] || []).each do |patch|
        case patch.to_s
        when 'fix_disk_queries'        then fix_disk_queries!(board)
        when 'add_node_variable'       then add_template_variable!(board, node_variable)
        when 'add_controller_variable' then add_template_variable!(board, controller_variable)
        when 'add_roc_panels'          then add_roc_panels!(board)
        when 'add_rails_depth_panels'  then add_rails_depth_panels!(board)
        when 'add_mysql_depth_panels'  then add_mysql_depth_panels!(board)
        when 'add_yjit_panels'         then add_yjit_panels!(board)
        when 'add_data_box_panels'     then add_data_box_panels!(board)
        when 'fix_mysql_overview_replication' then fix_mysql_overview_replication!(board)
        end
      end

      # Increment version so Grafana accepts the overwrite
      board['version'] = (board['version'].to_i + 1)

      result = post('/api/dashboards/db', {
        dashboard: board,
        folderId:  data.dig('meta', 'folderId') || 0,
        overwrite: true,
        message:   'grafana:provision rake task',
      })

      if result['status'] == 'success'
        puts "    Pushed OK (version #{result['version']})"
        # Save the applied board JSON for version control
        filename = DASH_FILENAMES[uid] || "#{uid}.json"
        File.write(dash_dir.join(filename), JSON.pretty_generate(board))
        puts "    Saved: config/initializers/observability/graphana/#{region}/#{filename}"
      else
        puts "    ERROR: #{result.inspect}"
      end
    end

    # The Elasticsearch / Redis dashboards are built, not patched, but ship with the same command
    provision_service_dashboards
  end

  # Saves live dashboard JSON without modifying it — useful for initial snapshot
  def save_dashboards
    puts "\n=== Saving Dashboard Snapshots ==="
    FileUtils.mkdir_p(dash_dir)
    @spec[:dashboards].each do |spec|
      uid  = spec[:uid].to_s
      data = get("/api/dashboards/uid/#{uid}")
      next unless data['dashboard']
      filename = DASH_FILENAMES[uid] || "#{uid}.json"
      File.write(dash_dir.join(filename), JSON.pretty_generate(data['dashboard']))
      puts "  Saved: config/initializers/observability/graphana/#{region}/#{filename} (#{data['dashboard']['title']})"
    end
  end

  # ── Overview dashboard ──────────────────────────────────────────────────────

  # Creates/updates the CapHive Overview dashboard: one stat panel per key metric,
  # colour-coded green/yellow/red matching alert rule thresholds.
  # All panels use instant queries so they always show the current value, not a time series.
  def provision_overview_dashboard
    puts "\n=== Overview Dashboard ==="
    ds_uid = datasource_uid
    board  = build_overview_dashboard(ds_uid)

    result = post('/api/dashboards/db', {
      dashboard: board,
      folderId:  0,
      overwrite: true,
      message:   'grafana:provision:overview_dashboard',
    })

    if result['status'] == 'success'
      puts "  Pushed OK — CapHive Overview (version #{result['version']})"
      FileUtils.mkdir_p(dash_dir)
      File.write(dash_dir.join('overview.dashboard.json'), JSON.pretty_generate(board))
      puts "  Saved: config/initializers/observability/graphana/#{region}/overview.dashboard.json"
    else
      puts "  ERROR: #{result.inspect}"
    end
  end

  # ── Viewer users ────────────────────────────────────────────────────────────

  # Creates read-only Grafana users listed in grafana_provision.yml viewer_users.
  # Idempotent — if the user already exists their password is updated and role re-confirmed.
  # Requires GRAFANA_VIEWER_PASSWORD in ENV; skips silently if not set.
  def provision_viewer_users
    users = Array(@spec[:viewer_users])
    puts "\n=== Viewer Users ==="

    if users.empty?
      puts "  No viewer_users configured in grafana_provision.yml — skipping"
      return
    end

    users.each do |u|
      login    = u[:login].to_s
      name     = u[:name].to_s
      email    = deep_expand_env(u[:email].to_s)
      password = deep_expand_env(u[:password].to_s)

      if password.empty?
        puts "  SKIP #{login} — GRAFANA_VIEWER_PASSWORD not set"
        next
      end

      # Check if user exists by login
      existing = get("/api/users/lookup?loginOrEmail=#{URI.encode_www_form_component(login)}")
      user_id  = existing['id']

      if user_id
        puts "  #{login} exists (id=#{user_id}) — updating password"
        patch("/api/admin/users/#{user_id}/password", { password: password })
      else
        # POST /api/admin/users requires Grafana server-admin privileges
        result  = post('/api/admin/users', { login: login, name: name, email: email, password: password })
        user_id = result['id']
        if user_id
          puts "  Created: #{login} (id=#{user_id})"
        else
          warn "  ERROR creating #{login}: #{result.inspect}"
          next
        end
      end

      # Ensure Viewer role in the default org (read-only: can see dashboards, cannot edit)
      role_res = patch("/api/org/users/#{user_id}", { role: 'Viewer' })
      puts "    Role → Viewer: #{role_res['message'] || 'ok'}"
    end
  end

  private

  # ── Dashboard patch helpers ─────────────────────────────────────────────────

  # Strips mountpoint="/" from disk panel selectors.
  # Container nodes bind-mount root disk to /etc/hosts etc. so mountpoint="/" returns no data.
  # Unlike infra_report.rake (which uses max by(instance) for cross-node aggregation), here we
  # just remove the mountpoint filter so the $node variable still scopes results per node.
  def fix_disk_queries!(board)
    count = 0
    each_panel(board) do |panel|
      (panel['targets'] || []).each do |t|
        expr = t['expr'].to_s
        next unless expr.include?('node_filesystem') && expr.match?(/mountpoint=["']\/["']/)
        t['expr'] = expr
          .gsub(/,\s*mountpoint=["']\/["']/, '')   # strip ,mountpoint="/" (not first label)
          .gsub(/mountpoint=["']\/["']\s*,\s*/, '') # strip mountpoint="/"  , (first label)
          .gsub(/\{mountpoint=["']\/["']\}/, '{}')  # strip when only label
        count += 1
      end
    end
    puts "    fix_disk_queries: patched #{count} target(s)"
  end

  # $node — multi-select dropdown listing all node-exporter instances
  def node_variable
    {
      'name'        => 'node',
      'label'       => 'Node',
      'type'        => 'query',
      'datasource'  => { 'type' => 'prometheus' },
      'query'       => 'label_values(node_uname_info, instance)',
      'refresh'     => 2,   # refresh on time range change
      'includeAll'  => true,
      'allValue'    => '.+',
      'multi'       => true,
      'sort'        => 1,
      'hide'        => 0,
    }
  end

  # $controller — multi-select for Rails controller breakdown panels
  def controller_variable
    {
      'name'        => 'controller',
      'label'       => 'Controller',
      'type'        => 'query',
      'datasource'  => { 'type' => 'prometheus' },
      'query'       => 'label_values(ruby_http_requests_total, controller)',
      'refresh'     => 2,
      'includeAll'  => true,
      'allValue'    => '.+',
      'multi'       => true,
      'sort'        => 1,
      'hide'        => 0,
    }
  end

  def add_template_variable!(board, var)
    board['templating'] ||= {}
    board['templating']['list'] ||= []
    list = board['templating']['list']
    if list.any? { |v| v['name'] == var['name'] }
      # Variable already exists — leave it alone to avoid clobbering datasource uid,
      # query format, and other fields that Grafana needs in a specific structure.
      puts "    add_template_variable: $#{var['name']} already present, skipping"
    else
      list.unshift(var)
      puts "    add_template_variable: added $#{var['name']}"
    end
  end

  # Appends P95 latency, Puma thread saturation, and Sidekiq depth/latency panels.
  def add_rails_depth_panels!(board)
    panels = board['panels'] ||= []
    max_id = panels.map { |p| p['id'].to_i }.max.to_i

    # NOTE: this guard previously checked for the stale title 'P95 Latency', which was renamed
    # to 'P99 Latency' long ago — the guard never matched, so it silently skipped forever and
    # the 4 depth panels stayed on stale/wrong queries. Live dashboard was hand-patched; guard
    # fixed here so a from-scratch rebuild produces panels matching the current definitions below.
    if panels.any? { |p| p['title'].to_s.include?('P99 Latency') }
      puts "    add_rails_depth_panels: already present, skipping"
      return
    end

    new_panels = [
      # ruby_http_request_duration_seconds is a summary (not a histogram) — no _bucket metric.
      # Available pre-computed quantiles: 0.01, 0.1, 0.5, 0.9, 0.99. Use 0.99 for worst-tail view.
      # "by()" no-op grouping added throughout: the WAF in front of Grafana flags bare
      # "max(metric{...})"/"avg(metric)" as a SQLi false positive but not "max by(...)(...)".
      ts_panel(id: max_id + 200, title: 'P99 Latency (ms)', x: 0,
        desc: '99th-percentile response time. 1% of users wait at least this long — ' \
              'invisible to the average but critical for perceived app speed.',
        expr: 'max by()(ruby_http_request_duration_seconds{quantile="0.99"})*1000',
        legend: 'P99', unit: 'ms'),

      # ruby_puma_busy_threads doesn't exist in prometheus_exporter. Use running/capacity.
      ts_panel(id: max_id + 201, title: 'Puma Thread Saturation (%)', x: 12,
        desc: 'Running Puma threads / thread pool capacity. At 100% new requests queue at the OS ' \
              'level before Rails even sees them.',
        expr: 'avg by()(ruby_puma_running_threads/ruby_puma_thread_pool_capacity)*100',
        legend: 'saturation', unit: 'percent'),

      ts_panel(id: max_id + 202, title: 'Sidekiq Queue Depth (jobs)', x: 0,
        desc: 'Total jobs waiting in the Sidekiq enqueued queue. ' \
              'A growing queue means workers cannot keep pace.',
        expr: 'max by()(ruby_sidekiq_stats_enqueued)',
        legend: 'enqueued', unit: 'short'),

      # Metric name is ruby_sidekiq_queue_latency_seconds (with _seconds suffix)
      ts_panel(id: max_id + 203, title: 'Sidekiq Queue Latency (s)', x: 12,
        desc: 'Age of the oldest unprocessed job. ' \
              'Spikes here mean workers are stuck or blocked on a slow resource.',
        expr: 'max by()(ruby_sidekiq_queue_latency_seconds) or vector(0)',
        legend: 'latency', unit: 's'),
    ]

    board['panels'] += new_panels
    puts "    add_rails_depth_panels: appended #{new_panels.size} panels (P95, Puma, Sidekiq depth/latency)"
  end

  # Sets every replication panel on MySQL Overview to the query that works under both metric
  # namings (MYSQL_OVERVIEW_REPLICATION). Matched by title, so re-running only re-sets the same
  # queries; a title not found is reported, so a renamed panel is noticed rather than skipped.
  def fix_mysql_overview_replication!(board)
    panels = board['panels'] || []
    MYSQL_OVERVIEW_REPLICATION.each do |title, queries|
      panel = panels.find { |p| p['title'] == title }
      # A panel renamed or removed by hand on the live board
      next puts("    fix_mysql_overview_replication: WARNING no #{title.inspect} panel") unless panel

      queries.each do |ref_id, expr|
        target = Array(panel['targets']).find { |t| t['refId'] == ref_id }
        next puts("    fix_mysql_overview_replication: WARNING #{title.inspect} has no target #{ref_id}") unless target

        target['expr'] = expr
      end
    end
    puts "    fix_mysql_overview_replication: #{MYSQL_OVERVIEW_REPLICATION.size} replication panels set to source-or-master queries"
  end

  # Appends InnoDB buffer pool miss rate, deadlocks, and aborted connection panels.
  def add_mysql_depth_panels!(board)
    panels = board['panels'] ||= []
    max_id = panels.map { |p| p['id'].to_i }.max.to_i

    if panels.any? { |p| p['title'].to_s.include?('InnoDB') }
      puts "    add_mysql_depth_panels: already present, skipping"
      return
    end

    new_panels = [
      ts_panel(id: max_id + 210, title: 'InnoDB Buffer Pool Miss Rate (%)', x: 0,
        desc: 'Cache miss rate — % of reads served from disk rather than RAM. ' \
              '>1% means MySQL is disk-bound; increase innodb_buffer_pool_size.',
        expr: 'max by(instance)(rate(mysql_global_status_innodb_buffer_pool_reads[5m])/' \
              'rate(mysql_global_status_innodb_buffer_pool_read_requests[5m]))*100',
        legend: '{{instance}}', unit: 'percent'),

      ts_panel(id: max_id + 211, title: 'MySQL Deadlocks (/min)', x: 12,
        desc: 'InnoDB deadlocks per minute. Even 1/min causes application retries ' \
              'and degraded write throughput.',
        expr: 'max by(instance)(rate(mysql_info_schema_innodb_metrics_lock_lock_deadlocks_total[5m]))*60',
        legend: '{{instance}}', unit: 'short'),

      ts_panel(id: max_id + 212, title: 'MySQL Aborted Connections (/min)', x: 0,
        desc: 'Failed connection attempts per minute. High values indicate Rails pool ' \
              'timeout, wrong credentials, or max_connections exceeded.',
        expr: 'max by(instance)(rate(mysql_global_status_aborted_connects[5m]))*60',
        legend: '{{instance}}', unit: 'short'),
    ]

    board['panels'] += new_panels
    puts "    add_mysql_depth_panels: appended #{new_panels.size} panels (InnoDB miss, deadlocks, aborted)"
  end

  # Appends a YJIT row: is YJIT on where config.yjit asks for it, what it costs in memory, and
  # per-worker RSS to compare before/after a switch-over. The ruby_yjit_* gauges and
  # ruby_rss{type="puma_worker"} come from config/initializers/prometheus.rb (YjitMetrics and the
  # after_fork hook); the latency side of the comparison is the existing P99 Latency panel.
  def add_yjit_panels!(board)
    panels = board['panels'] ||= []
    max_id = panels.map { |p| p['id'].to_i }.max.to_i

    if panels.any? { |p| p['type'] == 'row' && p['title'] == 'YJIT' }
      puts "    add_yjit_panels: already present, skipping"
      return
    end

    new_panels = [
      row_panel(id: max_id + 220, title: 'YJIT', y: 9998),

      # expected comes from config.yjit (on in staging and production), so anything above 0 is a
      # process that should be on YJIT but is not
      ts_panel(id: max_id + 221, title: 'YJIT Expected but Off (processes)', x: 0,
        desc: 'Processes where config.yjit asks for YJIT but it is not running. 0 is healthy. ' \
              'Above 0: the process started on a Ruby built without YJIT — e.g. on staging, ' \
              'sidekiq once restarted on the plain Ruby. Check with: cap <stage> yjit:check.',
        expr: 'sum by(instance)(ruby_yjit_expected - ruby_yjit_enabled)',
        legend: '{{instance}}', unit: 'short'),

      # code + bookkeeping is what --yjit-mem-size (default 128 MiB) limits; at the limit YJIT
      # stops compiling (Ruby 4.0 has no code GC by default) and new code runs interpreted
      ts_panel(id: max_id + 222, title: 'YJIT Memory per Process (MB, limit 128)', x: 12,
        desc: 'Generated machine code + YJIT bookkeeping, per process. YJIT stops compiling at ' \
              '128 MB (Ruby default --yjit-mem-size) and new code then runs interpreted.',
        expr: 'max by(instance, type, worker)(ruby_yjit_code_region_bytes + ruby_yjit_alloc_bytes) / 1048576',
        legend: '{{instance}} {{type}} {{worker}}', unit: 'decmbytes'),

      ts_panel(id: max_id + 223, title: 'Puma Worker Memory (MB)', x: 0,
        desc: 'Resident memory of each Puma worker (not the master). YJIT typically adds 15-20%; ' \
              'compare the days before and after it is switched on.',
        expr: 'max by(instance, worker)(ruby_rss{type="puma_worker"}) / 1048576',
        legend: '{{instance}} worker {{worker}}', unit: 'decmbytes'),

      # compilation_failure is a cumulative count sent as a gauge, hence delta() not rate()
      ts_panel(id: max_id + 224, title: 'YJIT Compile Failures (per 15 min)', x: 12,
        desc: 'Compilations YJIT gave up on. Rises once a process reaches the 128 MB YJIT limit; ' \
              'sustained growth means the limit is too small for the app.',
        expr: 'max by(instance, type, worker)(delta(ruby_yjit_compilation_failure[15m]))',
        legend: '{{instance}} {{type}} {{worker}}', unit: 'short'),
    ]

    board['panels'] += new_panels
    puts "    add_yjit_panels: appended #{new_panels.size} panels (YJIT row: expected-but-off, memory, worker RSS, compile failures)"
  end

  # label_replace tags each series with a readable name so one panel can overlay several metrics
  def tag_series(expr, label, value)
    %(label_replace(#{expr}, "#{label}", "#{value}", "", ""))
  end

  # Data Box row on Rails Metrics: the cross-service view - who holds the data box's memory - plus
  # MySQL memory by area. Elasticsearch and Redis detail lives on their own dashboards
  # (provision_service_dashboards). Panels read "No data" until rake
  # observability:data_box_exporters has run in the region.
  def add_data_box_panels!(board)
    # 1. Strip any earlier version of the row, so this run's set replaces it
    board['panels'] = (board['panels'] || []).reject { |p| DATA_BOX_PANEL_TITLES.include?(p['title']) }
    panels = board['panels']
    # Stable ids: computed after the strip, so the same board gets the same ids every run
    max_id = panels.map { |p| p['id'].to_i }.max.to_i

    new_panels = [
      # Below the YJIT row (y 9998/9999) so the two rows never interleave
      row_panel(id: max_id + 230, title: 'Data Box', y: 10_000),

      # The question node_exporter cannot answer: which service holds the box's memory.
      # Elasticsearch as committed JVM memory (heap + non-heap): it reports process RSS as 0 inside
      # its container, and it pre-touches the whole heap, so committed is what it really holds.
      ts_panel(id: max_id + 231, title: 'Data Box Memory by Service', x: 0, y: 10_001,
        desc: 'Elasticsearch = committed JVM memory (heap + non-heap; the whole heap is held from start-up). ' \
              'Redis = resident memory. MySQL = memory tracked by performance_schema (a little below mysqld RSS). ' \
              'Detail: the Elasticsearch and Redis dashboards.',
        expr: [tag_series('sum by(instance)(elasticsearch_jvm_memory_committed_bytes)', 'service', 'Elasticsearch'),
               tag_series('max by(instance)(redis_memory_used_rss_bytes)', 'service', 'Redis'),
               tag_series('sum by(instance)(mysql_perf_schema_memory_events_used_bytes)', 'service', 'MySQL (tracked)')].join(' or '),
        legend: '{{service}} {{instance}}', unit: 'bytes'),

      # Where MySQL's memory goes, by performance_schema event (memory/ prefix stripped by the exporter)
      ts_panel(id: max_id + 232, title: 'MySQL Memory by Area (top 8)', x: 12, y: 10_001,
        desc: 'Current memory per MySQL area, e.g. innodb/buf_buf_pool (the buffer pool), sql/TABLE (table cache), ' \
              'performance_schema/*. Use it to size innodb_buffer_pool_size.',
        expr: 'topk(8, max by(instance, event_name)(mysql_perf_schema_memory_events_used_bytes))',
        legend: '{{instance}} {{event_name}}', unit: 'bytes'),
    ]

    board['panels'] += new_panels
    puts "    add_data_box_panels: Data Box row set to #{new_panels.size} panels (memory by service, MySQL memory by area)"
  end

  # ── Elasticsearch + Redis dashboards ────────────────────────────────────────

  def provision_service_dashboards
    puts "\n=== Elasticsearch + Redis Dashboards ==="
    ds_uid = datasource_uid
    FileUtils.mkdir_p(dash_dir)
    SERVICE_DASHBOARDS.each do |uid, spec|
      board = send(spec[:build], ds_uid)
      # overwrite: true replaces the whole board, so the code here is the single source of truth
      result = post('/api/dashboards/db', { dashboard: board, folderId: 0, overwrite: true,
                                            message: 'grafana:provision service dashboards' })
      if result['status'] == 'success'
        File.write(dash_dir.join(spec[:file]), JSON.pretty_generate(board))
        puts "  Pushed OK — #{spec[:title]} (#{uid}, version #{result['version']}); saved #{spec[:file]}"
      else
        puts "  ERROR #{spec[:title]}: #{result.inspect}"
      end
    end
  end

  # Lays panels out top to bottom: a header row, then stat rows (h 4) and chart rows (h 8).
  # Returns the panels; ids run from 1.
  def service_board_panels(ds_uid)
    ds_ref = { 'type' => 'prometheus', 'uid' => ds_uid }
    panels = []
    id = 0
    y = 0
    header = lambda do |title|
      panels << row_panel(id: id += 1, title: title, y: y)
      y += 1
    end
    stats = lambda do |list|
      w = 24 / list.size
      list.each_with_index { |s, i| panels << stat_panel(id: id += 1, ds_ref: ds_ref, x: i * w, y: y, w: w, legend: '', **s) }
      y += 4
    end
    charts = lambda do |list|
      w = 24 / list.size
      list.each_with_index { |c, i| panels << ts_panel(id: id += 1, x: i * w, y: y, w: w, ds: ds_uid, **c) }
      y += 8
    end
    yield header, stats, charts
    panels
  end

  def service_board(uid, title, panels)
    {
      'uid' => uid, 'title' => title, 'tags' => %w[caphive data-box], 'timezone' => 'browser',
      'schemaVersion' => 36, 'refresh' => '1m', 'time' => { 'from' => 'now-24h', 'to' => 'now' },
      'panels' => panels,
    }
  end

  # Elasticsearch: health, how much heap it holds vs what it needs, and what it is doing.
  # NOTE: no "})/" anywhere - the WAF in front of Grafana blocks that sequence (see overview).
  def build_elasticsearch_dashboard(ds_uid)
    heap_max = 'max(elasticsearch_jvm_memory_max_bytes{area="heap"})'
    panels = service_board_panels(ds_uid) do |header, stats, charts|
      header.call('Status')
      stats.call([
        { title: 'Health (0 green · 1 yellow · 2 red)', unit: 'short', warn: 2, crit: 2,
          expr: 'max(elasticsearch_cluster_health_status{color="red"}) * 2 + max(elasticsearch_cluster_health_status{color="yellow"})',
          desc: 'Yellow is normal on a single node (replica shards have nowhere to go). Red = a primary shard is unassigned.' },
        { title: 'Heap used %', unit: 'percent', warn: 75, crit: 90,
          expr: "100 * max(elasticsearch_jvm_memory_used_bytes{area=\"heap\"}) / #{heap_max}",
          desc: 'Includes garbage not yet collected, so it saw-tooths. Only a high level that stays is a problem.' },
        { title: 'Live data % of heap', unit: 'percent', warn: 50, crit: 75,
          expr: "100 * max(elasticsearch_jvm_memory_pool_used_bytes{pool=\"old\"}) / #{heap_max}",
          desc: 'Old generation = data that survives garbage collection. Low here means the heap is bigger than needed.' },
        { title: 'Heap size', unit: 'bytes', warn: nil, crit: nil, expr: heap_max,
          desc: 'Heap Elasticsearch reserved (ES_JAVA_OPTS -Xmx, or ~50% of RAM when unset). It holds all of it from start-up.' },
        { title: 'Index size (primary)', unit: 'bytes', warn: nil, crit: nil,
          expr: 'sum(elasticsearch_indices_store_size_bytes_primary)' },
        { title: 'Documents', unit: 'short', warn: nil, crit: nil, expr: 'sum(elasticsearch_indices_docs_primary)' },
      ])

      header.call('Memory')
      charts.call([
        { title: 'JVM Memory (used, committed, max)', unit: 'bytes', legend: '{{series}}',
          desc: 'Committed is what the JVM holds from the OS. Used below committed is free heap Elasticsearch still keeps.',
          expr: [tag_series('max(elasticsearch_jvm_memory_used_bytes{area="heap"})', 'series', 'heap used'),
                 tag_series('max(elasticsearch_jvm_memory_committed_bytes{area="heap"})', 'series', 'heap committed'),
                 tag_series(heap_max, 'series', 'heap max'),
                 tag_series('max(elasticsearch_jvm_memory_committed_bytes{area="non-heap"})', 'series', 'non-heap committed')].join(' or ') },
        { title: 'Live Data (old generation) vs Heap', unit: 'bytes', legend: '{{series}}',
          desc: 'Size the heap from the live data: about 3x the old generation leaves room for indexing and searches.',
          expr: [tag_series('max(elasticsearch_jvm_memory_pool_used_bytes{pool="old"})', 'series', 'old generation'),
                 tag_series(heap_max, 'series', 'heap max')].join(' or ') },
      ])

      header.call('Activity')
      charts.call([
        { title: 'Search Queries / s', unit: 'reqps', legend: 'queries',
          desc: 'Query rate across all indices.', expr: 'sum(rate(elasticsearch_indices_search_query_total[5m]))' },
        { title: 'Search Latency (ms per query)', unit: 'ms', legend: 'avg',
          desc: 'Average time per search query over 5 minutes.',
          expr: '1000 * sum(rate(elasticsearch_indices_search_query_time_seconds[5m])) / sum(rate(elasticsearch_indices_search_query_total[5m]))' },
        { title: 'Indexing Operations / s', unit: 'ops', legend: 'index ops',
          desc: 'Documents written per second (reindexes show as spikes).', expr: 'sum(rate(elasticsearch_indices_indexing_index_total[5m]))' },
      ])
      charts.call([
        { title: 'GC Time (s per s)', unit: 's', legend: '{{gc}}',
          desc: 'Share of time spent in garbage collection. Rising old-generation GC means the heap is too small.',
          expr: 'sum by(gc)(rate(elasticsearch_jvm_gc_collection_seconds_sum[5m]))' },
        { title: 'Circuit Breaker Trips (per hour)', unit: 'short', legend: '{{breaker}}',
          desc: 'Requests Elasticsearch refused to protect its heap. Any trip means a request failed.',
          expr: 'sum by(breaker)(increase(elasticsearch_breakers_tripped[1h]))' },
        { title: 'Index Size per Index (primary)', unit: 'bytes', legend: '{{index}}',
          desc: 'On-disk size of each index.', expr: 'max by(index)(elasticsearch_indices_store_size_bytes_primary)' },
      ])
    end
    service_board('caphive-elasticsearch', 'Elasticsearch', panels)
  end

  # Redis: it holds Sidekiq's queues, so up/down, memory against the limit and rejected work matter most.
  def build_redis_dashboard(ds_uid)
    panels = service_board_panels(ds_uid) do |header, stats, charts|
      header.call('Status')
      stats.call([
        { title: 'Redis down (0 = up)', unit: 'short', warn: 1, crit: 1, expr: 'max(1 - redis_up)',
          desc: 'Redis holds Sidekiq\'s queues: while it is down no background job is enqueued or run.' },
        { title: 'Used memory', unit: 'bytes', warn: nil, crit: nil, expr: 'max(redis_memory_used_bytes)',
          desc: 'Memory Redis uses for data.' },
        { title: 'Used % of maxmemory', unit: 'percent', warn: 70, crit: 85,
          expr: '100 * max(redis_memory_used_bytes) / max(redis_memory_max_bytes > 0)',
          desc: 'Blank while maxmemory is unlimited. With noeviction, Redis rejects writes at 100%.' },
        { title: 'Connected clients', unit: 'short', warn: nil, crit: nil, expr: 'sum(redis_connected_clients)' },
        { title: 'Keys', unit: 'short', warn: nil, crit: nil, expr: 'sum(redis_db_keys)' },
        { title: 'Commands / s', unit: 'ops', warn: nil, crit: nil, expr: 'sum(rate(redis_commands_processed_total[5m]))' },
      ])

      header.call('Memory')
      charts.call([
        { title: 'Memory (used, RSS, maxmemory)', unit: 'bytes', legend: '{{series}}',
          desc: 'maxmemory 0 = unlimited. RSS well above used means fragmentation.',
          expr: [tag_series('max(redis_memory_used_bytes)', 'series', 'used'),
                 tag_series('max(redis_memory_used_rss_bytes)', 'series', 'RSS'),
                 tag_series('max(redis_memory_max_bytes)', 'series', 'maxmemory')].join(' or ') },
        { title: 'Fragmentation Ratio', unit: 'short', legend: 'RSS / used',
          desc: 'Above ~1.5 on a busy instance, Redis holds noticeably more than its data. On a near-empty one it is naturally high.',
          expr: 'max(redis_mem_fragmentation_ratio)' },
      ])

      header.call('Activity')
      charts.call([
        { title: 'Commands / s', unit: 'ops', legend: 'commands', expr: 'sum(rate(redis_commands_processed_total[5m]))',
          desc: 'All commands, including Sidekiq polling.' },
        { title: 'Clients (connected, blocked)', unit: 'short', legend: '{{series}}',
          desc: 'Blocked clients are Sidekiq workers waiting on a queue (BRPOP) - normal.',
          expr: [tag_series('sum(redis_connected_clients)', 'series', 'connected'),
                 tag_series('sum(redis_blocked_clients)', 'series', 'blocked')].join(' or ') },
        { title: 'Keys per Database', unit: 'short', legend: 'db {{db}}', expr: 'sum by(db)(redis_db_keys) > 0',
          desc: 'Key count per Redis database (empty databases hidden).' },
      ])
      charts.call([
        { title: 'Rejected Work (per s)', unit: 'short', legend: '{{series}}',
          desc: 'Rejected connections (maxclients reached) and evicted keys. Both should stay at 0 - with noeviction, ' \
                'a full Redis rejects writes instead of evicting.',
          expr: [tag_series('sum(rate(redis_rejected_connections_total[5m]))', 'series', 'rejected connections'),
                 tag_series('sum(rate(redis_evicted_keys_total[5m]))', 'series', 'evicted keys')].join(' or ') },
        { title: 'Error Replies (per s)', unit: 'short', legend: 'errors',
          desc: 'Commands Redis answered with an error (OOM at maxmemory shows here).',
          expr: 'sum(rate(redis_total_error_replies[5m]))' },
      ])
    end
    service_board('caphive-redis', 'Redis', panels)
  end

  # Builds a Grafana timeseries panel hash. unit is a Grafana unit string (ms, percent, s, short).
  # ds: the datasource uid; '${datasource}' on boards that have that template variable.
  def ts_panel(id:, title:, desc:, expr:, legend:, x:, unit: nil, w: 12, y: 9999, ds: '${datasource}')
    ds_ref = { 'type' => 'prometheus', 'uid' => ds }
    panel  = {
      'type'        => 'timeseries',
      'title'       => title,
      'description' => desc,
      'gridPos'     => { 'h' => 8, 'w' => w, 'x' => x, 'y' => y },
      'id'          => id,
      'datasource'  => ds_ref,
      'targets'     => [
        { 'datasource' => ds_ref, 'expr' => expr,
          'legendFormat' => legend, 'refId' => 'A' },
      ],
    }
    panel['fieldConfig'] = { 'defaults' => { 'unit' => unit }, 'overrides' => [] } if unit
    panel
  end

  # ── Overview dashboard ──────────────────────────────────────────────────────

  def build_overview_dashboard(ds_uid)
    ds_ref = { 'type' => 'prometheus', 'uid' => ds_uid }
    panels = []
    id     = 1
    y      = 0

    # Adds a collapsible row header spanning the full width
    add_header = lambda do |title|
      panels << row_panel(id: id, title: title, y: y)
      id += 1; y += 1
    end

    # Adds a row of stat panels, auto-sizing width to fill 24 columns evenly
    add_row = lambda do |stats|
      col_w = 24 / stats.size
      stats.each_with_index do |s, i|
        panels << stat_panel(id: id, ds_ref: ds_ref, x: i * col_w, y: y, w: col_w, **s)
        id += 1
      end
      y += 4
    end

    # ── App Servers ────────────────────────────────────────────────────────────
    # Disk/Inodes: use exact matchers (fstype!="tmpfs",fstype!="overlay") instead of
    # regex pipe (fstype!~"tmpfs|overlay") to avoid WAF blocking the | character.
    add_header.call('App Servers')
    add_row.call([
      { title: 'CPU %',
        expr:   '100-(avg by(instance)(rate(node_cpu_seconds_total{mode="idle",instance!~"10.0.[34].*"}[5m]))*100)',
        legend: '{{instance}}', unit: 'percent', warn: 70, crit: 90 },
      { title: 'Memory %',
        # Rewritten as 100-100*avail/total (not (total-avail)/total*100): the WAF in front of
        # Grafana blocks any query containing the literal sequence "})/" — a filtered term whose
        # closing brace+paren is immediately followed by a division — as a false-positive SQLi match.
        expr:   '100-100*node_memory_MemAvailable_bytes{instance!~"10.0.[34].*"}/node_memory_MemTotal_bytes{instance!~"10.0.[34].*"}',
        legend: '{{instance}}', unit: 'percent', warn: 70, crit: 90 },
      { title: 'Disk %',
        # Scoped to app-server instances only (matches CPU %/Memory % above). Note: 10.0.2.137's
        # node_exporter runs inside Docker with only /etc/* bind-mounts (no host filesystem mount),
        # so it will show no data here until that container is given a proper host mount — that's
        # a real gap on that specific box, not a query bug. Previously this panel had NO instance
        # filter at all, so it silently substituted DB servers' disk data in an "App Servers" panel.
        expr:   'max by(instance)((node_filesystem_size_bytes{fstype!="tmpfs",fstype!="vfat",fstype!="overlay",mountpoint!~"/etc/.*|/boot/.*",instance!~"10.0.[34].*"}-node_filesystem_free_bytes{fstype!="tmpfs",fstype!="vfat",fstype!="overlay",mountpoint!~"/etc/.*|/boot/.*",instance!~"10.0.[34].*"})/node_filesystem_size_bytes{fstype!="tmpfs",fstype!="vfat",fstype!="overlay",mountpoint!~"/etc/.*|/boot/.*",instance!~"10.0.[34].*"}*100)',
        legend: '{{instance}}', unit: 'percent', warn: 70, crit: 90 },
      { title: 'Inodes %',
        expr:   'max by(instance)((1-node_filesystem_files_free{fstype!="tmpfs",fstype!="vfat",fstype!="overlay",mountpoint!~"/etc/.*|/boot/.*",instance!~"10.0.[34].*"}/node_filesystem_files{fstype!="tmpfs",fstype!="vfat",fstype!="overlay",mountpoint!~"/etc/.*|/boot/.*",instance!~"10.0.[34].*"})*100)',
        legend: '{{instance}}', unit: 'percent', warn: 70, crit: 90 },
    ])
    # Second app-server row: I/O pressure + network throughput
    add_row.call([
      { title: 'Disk I/O Wait %',
        expr:   'avg by(instance)(rate(node_cpu_seconds_total{mode="iowait",instance!~"10.0.[34].*"}[5m]))*100',
        legend: '{{instance}}', unit: 'percent', warn: 20, crit: 40,
        desc:   'CPU time spent waiting for disk I/O. High iowait = disk bottleneck even when CPU % looks low.' },
      { title: 'Net In (MB/s)',
        expr:   'sum by(instance)(rate(node_network_receive_bytes_total{instance!~"10.0.[34].*",device!~"lo|veth.*"}[5m]))/1048576',
        legend: '{{instance}}', unit: 'short', warn: 50, crit: 200,
        desc:   'Inbound network throughput in MB/s (excludes loopback and Docker veth interfaces).' },
      { title: 'Net Out (MB/s)',
        expr:   'sum by(instance)(rate(node_network_transmit_bytes_total{instance!~"10.0.[34].*",device!~"lo|veth.*"}[5m]))/1048576',
        legend: '{{instance}}', unit: 'short', warn: 50, crit: 200,
        desc:   'Outbound network throughput in MB/s (excludes loopback and Docker veth interfaces).' },
    ])

    # ── DB Servers ─────────────────────────────────────────────────────────────
    # Host-level row mirrors the "App Servers" CPU/Memory/Disk/Inodes row exactly, scoped to
    # instance=~"10.0.[34].*" instead of !~. DB servers run node_exporter directly on the host
    # (unlike the app servers, which run it inside Docker with no host filesystem mount), so
    # real CPU/disk/inode data is available here — there was previously no DB CPU panel at all.
    add_header.call('DB Servers')
    add_row.call([
      { title: 'DB CPU %',
        expr:   '100-(avg by(instance)(rate(node_cpu_seconds_total{mode="idle",instance=~"10.0.[34].*"}[5m]))*100)',
        legend: '{{instance}}', unit: 'percent', warn: 70, crit: 90 },
      { title: 'DB Memory %',
        # See Memory % above re: WAF "})/" false-positive rewrite.
        expr:   '100-100*node_memory_MemAvailable_bytes{instance=~"10.0.[34].*"}/node_memory_MemTotal_bytes{instance=~"10.0.[34].*"}',
        legend: '{{instance}}', unit: 'percent', warn: 85, crit: 95 },
      { title: 'DB Disk %',
        expr:   'max by(instance)((node_filesystem_size_bytes{fstype!="tmpfs",fstype!="vfat",fstype!="overlay",mountpoint!~"/etc/.*|/boot/.*",instance=~"10.0.[34].*"}-node_filesystem_free_bytes{fstype!="tmpfs",fstype!="vfat",fstype!="overlay",mountpoint!~"/etc/.*|/boot/.*",instance=~"10.0.[34].*"})/node_filesystem_size_bytes{fstype!="tmpfs",fstype!="vfat",fstype!="overlay",mountpoint!~"/etc/.*|/boot/.*",instance=~"10.0.[34].*"}*100)',
        legend: '{{instance}}', unit: 'percent', warn: 70, crit: 90 },
      { title: 'DB Inodes %',
        expr:   'max by(instance)((1-node_filesystem_files_free{fstype!="tmpfs",fstype!="vfat",fstype!="overlay",mountpoint!~"/etc/.*|/boot/.*",instance=~"10.0.[34].*"}/node_filesystem_files{fstype!="tmpfs",fstype!="vfat",fstype!="overlay",mountpoint!~"/etc/.*|/boot/.*",instance=~"10.0.[34].*"})*100)',
        legend: '{{instance}}', unit: 'percent', warn: 70, crit: 90 },
    ])
    # Second DB row: I/O pressure + network throughput (mirrors App Servers' second row)
    add_row.call([
      { title: 'DB Disk I/O Wait %',
        expr:   'avg by(instance)(rate(node_cpu_seconds_total{mode="iowait",instance=~"10.0.[34].*"}[5m]))*100',
        legend: '{{instance}}', unit: 'percent', warn: 20, crit: 40,
        desc:   'CPU time spent waiting for disk I/O on the DB host. High iowait = disk bottleneck even when CPU % looks low.' },
      { title: 'DB Net In (MB/s)',
        expr:   'sum by(instance)(rate(node_network_receive_bytes_total{instance=~"10.0.[34].*",device!~"lo|veth.*"}[5m]))/1048576',
        legend: '{{instance}}', unit: 'short', warn: 50, crit: 200 },
      { title: 'DB Net Out (MB/s)',
        expr:   'sum by(instance)(rate(node_network_transmit_bytes_total{instance=~"10.0.[34].*",device!~"lo|veth.*"}[5m]))/1048576',
        legend: '{{instance}}', unit: 'short', warn: 50, crit: 200 },
    ])
    # Third DB row: MySQL-specific metrics
    add_row.call([
      { title: 'Connections %',
        expr:   'max by(instance)(mysql_global_status_threads_connected/mysql_global_variables_max_connections*100)',
        legend: '{{instance}}', unit: 'percent', warn: 60, crit: 80 },
      { title: 'Replication Lag',
        # IN's mysqld_exporter reports "_behind_master" (older MySQL terminology); US reports
        # "_behind_source" (MySQL 8.0.23+ renamed it) — `or` covers both regions with one query.
        expr:   'max by(instance)(mysql_slave_status_seconds_behind_source or mysql_slave_status_seconds_behind_master)',
        legend: '{{instance}}', unit: 's',       warn: 10, crit: 30 },
      { title: 'Slow Queries/min',
        expr:   'sum by(instance)(rate(mysql_global_status_slow_queries[5m]))*60',
        legend: '{{instance}}', unit: 'short',   warn: 0.5, crit: 2 },
    ])

    # ── MySQL Depth ────────────────────────────────────────────────────────────
    # Deadlocks metric: mysql_global_status_innodb_deadlocks does not exist on this
    # mysqld_exporter; use mysql_info_schema_innodb_metrics_lock_lock_deadlocks_total.
    # Zombie Sleep / Deadlocks: or vector(0) so panel shows 0 rather than No data
    # when there are no sleeping connections / no deadlocks.
    add_header.call('MySQL Depth')
    add_row.call([
      { title: 'InnoDB Miss %',
        expr:   'max by(instance)(rate(mysql_global_status_innodb_buffer_pool_reads[5m])/rate(mysql_global_status_innodb_buffer_pool_read_requests[5m]))*100',
        legend: '{{instance}}', unit: 'percent', warn: 0.5, crit: 1 },
      { title: 'Deadlocks/min',
        expr:   'max by(instance)(rate(mysql_info_schema_innodb_metrics_lock_lock_deadlocks_total[5m]))*60 or vector(0)',
        legend: '{{instance}}', unit: 'short',   warn: 0.1, crit: 1 },
      { title: 'Aborted/min',
        expr:   'max by(instance)(rate(mysql_global_status_aborted_connects[5m]))*60',
        legend: '{{instance}}', unit: 'short',   warn: 2,   crit: 5 },
      { title: 'Zombie Sleep',
        expr:   'max by(instance)(mysql_info_schema_processlist_seconds{command="Sleep"}) or vector(0)',
        legend: '{{instance}}', unit: 's',       warn: 300, crit: 1800 },
    ])

    # ── Rails App ──────────────────────────────────────────────────────────────
    # 5xx Rate: or vector(0) because an empty 5xx series (zero errors) produces
    # no-data rather than 0 in PromQL division.
    # P95 Latency: ruby_http_request_duration_seconds is a summary (not a histogram),
    # so use the pre-computed quantile label rather than histogram_quantile().
    # Puma Threads: ruby_puma_busy_threads doesn't exist; use running/capacity.
    add_header.call('Rails App')
    add_row.call([
      { title: '5xx Rate %',
        expr:   'sum(rate(ruby_http_requests_total{status=~"5.."}[5m]))/sum(rate(ruby_http_requests_total[5m]))*100 or vector(0)',
        legend: '5xx',     unit: 'percent', warn: 1,    crit: 5    },
      { title: 'P99 Latency',
        # Summary quantile: available values are 0.01, 0.1, 0.5, 0.9, 0.99 — 0.95 does not exist.
        # "by()" is a no-op grouping (single series either way) added only because the WAF flags
        # bare "max(metric{...})" as a SQLi false positive; "max by(...)(...)" is not flagged.
        expr:   'max by()(ruby_http_request_duration_seconds{quantile="0.99"})*1000',
        legend: 'P99',     unit: 'ms',      warn: 1000, crit: 3000 },
      { title: 'Req/s',
        expr:   'sum(rate(ruby_http_requests_total[5m]))',
        legend: 'req/s',   unit: 'short',   warn: 500,  crit: 1000,
        desc:   'Total HTTP request rate across all app servers. Drop to near-zero = app down or traffic lost.' },
      { title: 'Web Memory (MB)',
        expr:   'avg by()(ruby_rss{type=~"web|puma_worker"})/1024/1024',
        legend: 'avg RSS', unit: 'short',   warn: 400,  crit: 700  },
    ])
    # Second Rails row: Puma thread pool health
    add_row.call([
      { title: 'Puma Thread Util %',
        expr:   'avg by()(ruby_puma_running_threads/ruby_puma_thread_pool_capacity)*100',
        legend: 'utilisation', unit: 'percent', warn: 70, crit: 90,
        desc:   'Running Puma threads / thread pool capacity. Near 100% means new requests are queuing.' },
      { title: 'Puma Request Backlog',
        expr:   'max by()(ruby_puma_request_backlog) or vector(0)',
        legend: 'backlog', unit: 'short', warn: 1, crit: 5,
        desc:   'Requests waiting in the OS accept queue because all Puma threads are busy. Any value >0 = fully saturated.' },
    ])

    # ── Sidekiq ────────────────────────────────────────────────────────────────
    # Queue Latency: metric is ruby_sidekiq_queue_latency_seconds (not _latency).
    # or vector(0) because an empty queue emits no latency metric.
    # "by()" no-op grouping added to dodge the WAF's bare "max(metric)" SQLi false positive.
    add_header.call('Sidekiq')
    add_row.call([
      { title: 'Queue Depth',
        expr:   'max by()(ruby_sidekiq_stats_enqueued)',
        legend: 'jobs',    unit: 'short', warn: 50,  crit: 200 },
      { title: 'Queue Latency',
        expr:   'max by()(ruby_sidekiq_queue_latency_seconds) or vector(0)',
        legend: 'latency', unit: 's',     warn: 60,  crit: 300 },
      { title: 'Retry Queue',
        expr:   'max by()(ruby_sidekiq_stats_retry_size)',
        legend: 'jobs',    unit: 'short', warn: 5,   crit: 20  },
      { title: 'Dead Queue',
        expr:   'max by()(ruby_sidekiq_stats_dead_size)',
        legend: 'jobs',    unit: 'short', warn: 1,   crit: 5   },
    ])

    {
      'uid'           => 'caphive-overview',
      'title'         => 'CapHive Overview',
      'tags'          => ['caphive', 'overview'],
      'timezone'      => 'browser',
      'schemaVersion' => 36,
      'version'       => 1,
      'refresh'       => '30s',  # auto-refresh every 30s — this is a live status board
      'panels'        => panels,
      'time'          => { 'from' => 'now-5m', 'to' => 'now' },
      'timepicker'    => {},
      'templating'    => { 'list' => [] },
      'annotations'   => {
        'list' => [
          # Built-in Grafana alerts annotation (hidden by default)
          {
            'builtIn'    => 1,
            'datasource' => { 'type' => 'grafana', 'uid' => '-- Grafana --' },
            'enable'     => true,
            'hide'       => true,
            'iconColor'  => 'rgba(0, 211, 255, 1)',
            'name'       => 'Annotations & Alerts',
            'type'       => 'dashboard',
          },
          # Deploy markers from Capistrano — shows vertical lines when deploys happened
          {
            'datasource' => { 'type' => 'grafana', 'uid' => '-- Grafana --' },
            'enable'     => true,
            'hide'       => false,
            'iconColor'  => '#5794F2',
            'name'       => 'Deploys',
            'type'       => 'tags',
            'tags'       => ['deploy'],
          },
        ],
      },
    }
  end

  # Builds a Grafana stat panel (single large number, background colour from thresholds).
  # unit is a Grafana unit string: percent, ms, s, short, bytes, etc.
  # desc is an optional hover tooltip shown in the panel header.
  # warn / crit nil: no yellow / red band (a plain number, always green).
  def stat_panel(id:, title:, expr:, legend:, unit:, warn:, crit:, x:, y:, ds_ref:, w: 6, h: 4, desc: nil)
    {
      'type'        => 'stat',
      'title'       => title,
      'description' => desc.to_s,
      'gridPos'     => { 'h' => h, 'w' => w, 'x' => x, 'y' => y },
      'id'          => id,
      'datasource'  => ds_ref,
      'options'     => {
        'reduceOptions' => { 'calcs' => ['lastNotNull'], 'fields' => '', 'values' => false },
        'orientation'   => 'auto',
        'colorMode'     => 'background',
        'graphMode'     => 'none',
        'justifyMode'   => 'auto',
        'textMode'      => 'auto',
      },
      'fieldConfig' => {
        'defaults' => {
          'unit'       => unit,
          'color'      => { 'mode' => 'thresholds' },
          'thresholds' => {
            'mode'  => 'absolute',
            'steps' => [
              { 'color' => 'green',  'value' => nil  },
              ({ 'color' => 'yellow', 'value' => warn } if warn),
              ({ 'color' => 'red',    'value' => crit } if crit),
            ].compact,
          },
          'mappings' => [],
        },
        'overrides' => [],
      },
      'targets' => [
        { 'datasource' => ds_ref, 'expr' => expr,
          'instant' => true, 'legendFormat' => legend, 'refId' => 'A' },
      ],
    }
  end

  # Grafana row panel — collapsible section header spanning the full 24-column width.
  def row_panel(id:, title:, y:)
    {
      'type'      => 'row',
      'title'     => title,
      'gridPos'   => { 'h' => 1, 'w' => 24, 'x' => 0, 'y' => y },
      'id'        => id,
      'collapsed' => false,
      'panels'    => [],
    }
  end

  # Appends two rate-of-change panels at the bottom of the dashboard.
  # Uses subquery syntax: deriv(expr[1h:5m]) * 3600 to get %/hr.
  def add_roc_panels!(board)
    panels  = board['panels'] ||= []
    max_id  = panels.map { |p| p['id'].to_i }.max.to_i
    if panels.any? { |p| p['title'].to_s.include?('Growth Rate') }
      puts "    add_roc_panels: already present, skipping"
      return
    end

    # Reference the dashboard's own $datasource variable so panels use the right datasource.
    # Include instance=~"$node" so panels respect the node filter variable.
    ds_ref = { 'type' => 'prometheus', 'uid' => '${datasource}' }

    disk_panel = {
      'type'        => 'timeseries',
      'title'       => 'Disk Growth Rate (Δ%/hr)',
      'description' => 'Rate of change of disk usage per hour via deriv() subquery. ' \
                       'Values >2%/hr indicate rapid disk consumption.',
      'gridPos'     => { 'h' => 8, 'w' => 12, 'x' => 0, 'y' => 9999 },
      'id'          => max_id + 100,
      'datasource'  => ds_ref,
      'targets'     => [
        {
          'datasource'   => ds_ref,
          'expr'         => 'deriv((max by(instance)(' \
                            '(node_filesystem_size_bytes{fstype!~"tmpfs|overlay",mountpoint!~"/etc/.*",instance=~"$node"}' \
                            '-node_filesystem_free_bytes{fstype!~"tmpfs|overlay",mountpoint!~"/etc/.*",instance=~"$node"})' \
                            '/node_filesystem_size_bytes{fstype!~"tmpfs|overlay",mountpoint!~"/etc/.*",instance=~"$node"}' \
                            '*100))[1h:5m])*3600',
          'legendFormat' => '{{instance}}',
          'refId'        => 'A',
        }
      ],
    }

    mem_panel = disk_panel.merge(
      'title'       => 'Memory Growth Rate (Δ%/hr)',
      'description' => 'Rate of change of memory usage per hour. ' \
                       'Persistent positive trend may indicate a memory leak.',
      'gridPos'     => { 'h' => 8, 'w' => 12, 'x' => 12, 'y' => 9999 },
      'id'          => max_id + 101,
      'targets'     => [
        {
          'datasource'   => ds_ref,
          'expr'         => 'deriv(((node_memory_MemTotal_bytes{instance=~"$node"}' \
                            '-node_memory_MemAvailable_bytes{instance=~"$node"})' \
                            '/node_memory_MemTotal_bytes{instance=~"$node"}' \
                            '*100)[1h:5m])*3600',
          'legendFormat' => '{{instance}}',
          'refId'        => 'A',
        }
      ],
    )

    board['panels'] += [disk_panel, mem_panel]
    puts "    add_roc_panels: appended Disk Growth Rate + Memory Growth Rate panels"
  end

  def each_panel(board, &block)
    (board['panels'] || []).each do |panel|
      # Row panels contain nested panels
      if panel['type'] == 'row'
        (panel['panels'] || []).each(&block)
      else
        block.call(panel)
      end
    end
  end

  # ── Alert rule builder ──────────────────────────────────────────────────────

  def build_alert_rule(rule, folder_uid, ds_uid)
    {
      orgID:      1,
      folderUID:  folder_uid,
      ruleGroup:  (rule[:group] || 'general').to_s,
      title:      rule[:title].to_s,
      condition:  'THRESHOLD',
      data: [
        # Query: evaluate the PromQL expression
        {
          refId:             'A',
          queryType:         '',
          relativeTimeRange: { from: 600, to: 0 },
          datasourceUid:     ds_uid,
          model: {
            datasource:   { type: 'prometheus', uid: ds_uid },
            expr:         rule[:expr].to_s,
            instant:      true,
            legendFormat: '__auto',
            refId:        'A',
          },
        },
        # Threshold expression: last(A) > threshold_gt
        {
          refId:             'THRESHOLD',
          queryType:         '__expr__',
          relativeTimeRange: { from: 0, to: 0 },
          datasourceUid:     '__expr__',
          model: {
            conditions: [
              {
                evaluator: { params: [rule[:threshold_gt]], type: 'gt' },
                operator:  { type: 'and' },
                query:     { params: ['A'] },
                reducer:   { params: [], type: 'last' },
                type:      'query',
              }
            ],
            datasource:  { type: '__expr__', uid: '__expr__' },
            expression:  'A',
            refId:       'THRESHOLD',
            type:        'classic_conditions',
          },
        },
      ],
      # Default to OK so a Prometheus scrape gap doesn't fire the alert with a
      # misleading summary (e.g. "5xx > 5%") when the real problem is no data.
      # Set no_data_state: alerting in grafana_provision.yml only for "exporter down"
      # rules where no data genuinely means the target is unreachable.
      noDataState:  (rule[:no_data_state] || 'OK').to_s.camelize,
      execErrState: 'Error',
      for:          (rule[:for] || '5m').to_s,
      # Region tag: grafana_provision.yml is shared by BOTH Grafana instances (IN + US),
      # so region can't be hardcoded in the YAML — inject it here from the target host.
      # The summary prefix makes email/WhatsApp notification text say which region fired;
      # the region label lets GrafanaAlertsController pick the right Grafana link and
      # shows up in the label table of Grafana's default email template.
      annotations:  { summary: "[#{region.upcase}] #{rule[:summary]}" },
      # region merged LAST so a stray region: key in the shared YAML can never override
      # the per-instance value — that would mislabel alerts on both instances at once.
      labels:       (rule[:labels] || {}).transform_keys(&:to_s).merge('region' => region),
      isPaused:     false,
    }
  end

  # ── Grafana API helpers ─────────────────────────────────────────────────────

  def datasource_uid
    @datasource_uid ||= begin
      sources = get('/api/datasources')
      id      = ENV.fetch('GRAFANA_DS_ID', '1')
      ds      = sources.find { |s| s['id'].to_s == id }
      raise "Datasource id=#{id} not found. Available: #{sources.map { |s| "#{s['id']}:#{s['name']}" }.join(', ')}" unless ds
      ds['uid']
    end
  end

  def ensure_folder(name)
    folders = get('/api/folders')
    if (found = folders.find { |f| f['title'] == name })
      return found['uid']
    end
    result = post('/api/folders', { title: name })
    raise "Failed to create folder '#{name}': #{result.inspect}" unless result['uid']
    puts "  Created folder: #{name} (#{result['uid']})"
    result['uid']
  end

  def get(path)
    req = Net::HTTP::Get.new(uri(path))
    auth!(req)
    res = http.request(req)
    JSON.parse(res.body)
  rescue => e
    warn "  GET #{path} failed: #{e.message}"
    {}
  end

  def post(path, body)
    req = Net::HTTP::Post.new(uri(path))
    auth!(req)
    req['Content-Type'] = 'application/json'
    req.body = body.to_json
    JSON.parse(http.request(req).body)
  rescue => e
    warn "  POST #{path} failed: #{e.message}"
    {}
  end

  def put(path, body)
    req = Net::HTTP::Put.new(uri(path))
    auth!(req)
    req['Content-Type'] = 'application/json'
    req.body = body.to_json
    JSON.parse(http.request(req).body)
  rescue => e
    warn "  PUT #{path} failed: #{e.message}"
    {}
  end

  def patch(path, body)
    req = Net::HTTP::Patch.new(uri(path))
    auth!(req)
    req['Content-Type'] = 'application/json'
    req.body = body.to_json
    JSON.parse(http.request(req).body)
  rescue => e
    warn "  PATCH #{path} failed: #{e.message}"
    {}
  end

  def delete(path)
    req = Net::HTTP::Delete.new(uri(path))
    auth!(req)
    http.request(req)
  rescue => e
    warn "  DELETE #{path} failed: #{e.message}"
  end

  def uri(path)
    URI("#{@cfg[:url]}#{path}")
  end

  def auth!(req)
    req['Authorization'] = "Basic #{Base64.strict_encode64("#{@cfg[:user]}:#{grafana_pass}")}"
  end

  # GRAFANA_PASS from ENV, else the target region's own credentials — so provisioning the
  # US Grafana can never be attempted with the IN password, or vice versa.
  def grafana_pass
    @grafana_pass ||= @cfg[:pass].presence ||
                      (REGION_TARGETS.key?(region) ? region_credentials[:GRAFANA_PASS].to_s : '')
  end

  def http
    @http ||= begin
      u = URI(@cfg[:url])
      h = Net::HTTP.new(u.host, u.port)
      h.use_ssl     = (u.scheme == 'https')
      h.read_timeout = 30
      h
    end
  end
end
