# Load test with k6, against this machine or staging. Design: docs/engineering/load_test_design.md
#
#   rake load_test:prepare                  # copy IRM_development into IRM_loadtest, then seed
#   rake load_test:seed                     # demo firm, search index and test users, in the existing copy
#   rake "load_test:run[smoke]"             # local: start the server, run, report, stop
#   rake "load_test:run[baseline]"
#   TARGET=staging rake "load_test:run[smoke]"
#   rake load_test:monitoring:up            # Prometheus and Grafana (run does this itself)
#   rake load_test:clean                    # drop IRM_loadtest
require "net/http"
require "open3"
require_relative "../../load_test/sampler"
require "sidekiq/api"

module LoadTestRunner
  COPY_DB = "IRM_loadtest".freeze
  SOURCE_DB = "IRM_development".freeze
  # The local MySQL container's credentials, as in config/database.yml
  MYSQL_ENV = { "MYSQL_PWD" => "root" }.freeze
  MYSQL_ARGS = %w[-h127.0.0.1 -uroot].freeze
  TARGETS = { "local" => "http://127.0.0.1:3002", "rust" => "http://127.0.0.1:8002", "staging" => "https://dev.altconnects.com" }.freeze
  # Runs that start their own server here
  LOCAL = %w[local rust].freeze
  RUST_PORT = 8002
  PORT = 3002
  EXPORTER_PORT = 9395
  BUFFER_POOL = 2 * (1024**3)
  # Built by irm:seed_demo_entity so that every screen has figures that tie
  DEMO_FIRM = "Load Test Capital".freeze
  GRAFANA = "http://127.0.0.1:3030".freeze
  REDIS_URL = "redis://localhost:6379/5".freeze

  class << self
    def mysql(sql)
      out = IO.popen(MYSQL_ENV, ["mysql", *MYSQL_ARGS, "-N", "-e", sql], &:read)
      raise "mysql failed: #{sql}" unless Process.last_status.success?

      out.strip
    end

    def compose(*args)
      file = Rails.root.join("load_test/monitoring/docker-compose.yml").to_s
      system("docker", "compose", "-f", file, *args) || abort("docker compose #{args.first} failed")
    end

    def up?(url)
      Net::HTTP.get_response(URI(url)).is_a?(Net::HTTPSuccess)
    rescue SystemCallError, IOError, Net::ReadTimeout
      false
    end

    def wait_for(url, what, seconds: 180)
      deadline = Process.clock_gettime(Process::CLOCK_MONOTONIC) + seconds
      until up?(url)
        abort "#{what} did not come up at #{url}" if Process.clock_gettime(Process::CLOCK_MONOTONIC) > deadline

        sleep 2
      end
    end

    def monitoring_up
      compose("up", "-d")
      wait_for("http://127.0.0.1:9090/-/ready", "Prometheus")
      wait_for("#{GRAFANA}/api/health", "Grafana")
    end

    # Waits for the queued jobs to finish, then writes what the worker did to jobs.md
    def report_jobs(out, since:, seconds: 900)
      Sidekiq.configure_client { |c| c.redis = { url: REDIS_URL } }
      deadline = Process.clock_gettime(Process::CLOCK_MONOTONIC) + seconds
      waiting = -> { Sidekiq::Queue.all.sum(&:size) + Sidekiq::Workers.new.size }
      sleep 2 while waiting.call.positive? && Process.clock_gettime(Process::CLOCK_MONOTONIC) < deadline
      stats = Sidekiq::Stats.new
      lines = ["# Background jobs", "", "- Processed: #{stats.processed}", "- Failed: #{stats.failed}", "- Still waiting or running: #{waiting.call}"]
      lines += ["", "| Job | Runs | Mean s | Slowest s |", "|---|---|---|---|"] + job_timings(out.join("sidekiq.log"))
      made = mysql("SELECT CONCAT(COALESCE(owner_type, 'Folder download or other'), ': ', COUNT(*)) FROM #{COPY_DB}.documents WHERE id > #{since} AND owner_tag = 'Generated' GROUP BY owner_type")
      lines += ["", "## Documents created", ""] + (made.empty? ? ["None"] : made.split("\n").map { |l| "- #{l}" })
      out.join("jobs.md").write("#{lines.join("\n")}\n")
      puts lines
    end

    # Table rows of run counts and times per job class, from the worker's "class=X ... elapsed=1.2: done" lines
    def job_timings(log)
      times = Hash.new { |h, k| h[k] = [] }
      log.each_line do |line|
        match = line.scrub.match(/class=([\w:]+).*elapsed(?:=|.*?=)([\d.]+).*done/)
        times[match[1]] << match[2].to_f if match
      end
      times.sort_by { |_, t| -t.sum }.map { |job, t| "| #{job} | #{t.size} | #{(t.sum / t.size).round(2)} | #{t.max.round(2)} |" }
    end

    # Starts the exporter, the server under test and a job worker, yields, then stops what it started
    def with_local_server(out, rust: false)
      abort "IRM_loadtest is missing: run rake load_test:prepare" if mysql("SHOW DATABASES LIKE '#{COPY_DB}'").empty?
      abort "Port #{PORT} is already in use" if up?("#{TARGETS['local']}/users/sign_in")

      env = {
        "LOAD_TEST" => "1", "RAILS_ENV" => "development", "WEB_CONCURRENCY" => "4", "RAILS_MAX_THREADS" => "16",
        "REDIS_URL" => REDIS_URL, "PIDFILE" => "tmp/pids/load_test.pid",
        "PROMETHEUS_EXPORTER_PORT" => EXPORTER_PORT.to_s, "LOAD_TEST_SLOW_LOG" => out.join("slow_queries.log").to_s
      }
      # 8 cores for the app, so k6 does not compete with it
      cores = Etc.nprocessors >= 12 ? %w[taskset -c 0-7] : []
      pids = []
      pool = mysql("SELECT @@innodb_buffer_pool_size")
      begin
        pids << spawn("bundle", "exec", "prometheus_exporter", "-b", "127.0.0.1", "-p", EXPORTER_PORT.to_s,
                      %i[out err] => out.join("exporter.log").to_s)
        mysql("SET GLOBAL innodb_buffer_pool_size = #{BUFFER_POOL}")
        pids << spawn(env, *cores, "bundle", "exec", "puma", "-C", "config/puma.rb", "-b", "tcp://127.0.0.1:#{PORT}",
                      %i[out err] => out.join("puma.log").to_s)
        wait_for("#{TARGETS['local']}/users/sign_in", "The load test server (see #{out}/puma.log)", seconds: 300)
        # An empty queue at the start, so only this run's jobs are counted. db 5 belongs to the load test.
        Redis.new(url: REDIS_URL).flushdb
        pids << spawn(env, "bundle", "exec", "sidekiq", %i[out err] => out.join("sidekiq.log").to_s)
        parts = { "puma" => pids[-2], "sidekiq" => pids[-1], "mysqld" => `pgrep -x mysqld`.to_i }
        if rust
          pids << start_rust(out)
          parts["irm-rs"] = pids.last
        end
        # Documents created from here on are this run's
        # (by id: the database stores local times)
        since = mysql("SELECT COALESCE(MAX(id), 0) FROM #{COPY_DB}.documents").to_i
        sampler = LoadTestSampler.new(parts, out.join("server.csv")).start
        begin
          yield
        ensure
          sampler.stop
        end
        report_jobs(out, since:)
      ensure
        pids.reverse_each do |pid|
          Process.kill("TERM", pid)
          Process.wait(pid)
        rescue Errno::ESRCH, Errno::ECHILD
          # already gone
        end
        mysql("SET GLOBAL innodb_buffer_pool_size = #{pool.to_i}")
      end
    end

    # irm-rs in front of the server under test: it draws the list pages and passes the rest on
    def start_rust(out)
      dir = Pathname.new(ENV.fetch("RUST_DIR", Rails.root.join("../irm-rs").to_s))
      binary = dir.join("target/release/irm-rs")
      abort "Build irm-rs first: cargo build --release in #{dir}" unless binary.exist?

      env = {
        "RAILS_ENV" => "development", "RAILS_UPSTREAM" => TARGETS["local"], "ROCKET_PORT" => RUST_PORT.to_s,
        "ROCKET_ADDRESS" => "127.0.0.1", "REDIS_URL" => REDIS_URL,
        "DATABASE_URL" => "mysql://root:root@127.0.0.1:3306/#{COPY_DB}"
      }
      cores = Etc.nprocessors >= 12 ? %w[taskset -c 0-7] : []
      pid = spawn(env, *cores, binary.to_s, chdir: dir.to_s, %i[out err] => out.join("irm-rs.log").to_s)
      wait_for("#{TARGETS['rust']}/users/sign_in", "irm-rs (see #{out}/irm-rs.log)", seconds: 60)
      pid
    end

    # p95 and request count per screen, from the figures k6 sent to Prometheus for this run
    def screen_timings(run)
      query = lambda do |expr|
        uri = URI("http://127.0.0.1:9090/api/v1/query")
        uri.query = URI.encode_www_form(query: expr)
        JSON.parse(Net::HTTP.get(uri)).dig("data", "result").to_h { |r| [r.dig("metric", "name"), r.dig("value", 1).to_f] }
      end
      p95 = query.call(%(max by (name) (last_over_time(k6_http_req_duration_p95{testid="#{run}"}[2h]))))
      count = query.call(%(sum by (name) (last_over_time(k6_http_reqs_total{testid="#{run}"}[2h]))))
      rust = query.call(%(sum by (name) (last_over_time(k6_answered_by_total{testid="#{run}",by="rust"}[2h]))))
      p95.keys.sort.map { |name| [name, (p95[name] * 1000).round, count[name].to_i, rust[name].to_i] }
    end

    # part => [mean cpu cores, peak MB] from a run's server.csv
    def usage(dir)
      file = dir.join("server.csv")
      return {} unless file.exist?

      rows = file.readlines(chomp: true).drop(1).map { |line| line.split(",") }
      rows.group_by { |r| r[1] }.transform_values do |part|
        [(part.sum { |r| r[2].to_f } / part.size).round(2), part.map { |r| r[3].to_i }.max]
      end
    end

    def compare(first, second)
      names = [first, second].map { |d| d.basename.to_s }
      lines = ["# #{names[0]} (A) against #{names[1]} (B)", "", "| Part | A CPU cores (mean) | B CPU cores | A peak MB | B peak MB |", "|---|---|---|---|---|"]
      a = usage(first)
      b = usage(second)
      (a.keys | b.keys).each { |part| lines << "| #{part} | #{a.dig(part, 0)} | #{b.dig(part, 0)} | #{a.dig(part, 1)} | #{b.dig(part, 1)} |" }
      lines += ["", "| Screen | A p95 ms | B p95 ms | B answered by Rust | Requests A / B |", "|---|---|---|---|---|"]
      left, right = [first, second].map { |d| d.join("screens.csv").readlines(chomp: true).drop(1).to_h { |l| [l.split(",").first, l.split(",").drop(1).map(&:to_i)] } }
      (left.keys & right.keys).sort_by { |n| -left[n][0] }.each do |n|
        lines << "| #{n} | #{left[n][0]} | #{right[n][0]} | #{'yes' if right[n][2].positive?} | #{left[n][1]} / #{right[n][1]} |"
      end
      "#{lines.join("\n")}\n"
    end

    # One line per screen from k6's summary, slowest first. Names and timings only, no user data.
    def report(out, target:, profile:)
      metrics = JSON.parse(out.join("summary.json").read).fetch("metrics")
      reqs = metrics.fetch("http_reqs").fetch("values")
      total = metrics.fetch("http_req_duration").fetch("values")
      lines = [
        "# Load test: #{profile} against #{target}",
        "",
        "- Commit: #{`git rev-parse --short HEAD`.strip}",
        "- Requests: #{reqs['count']} (#{reqs['rate'].round(1)}/s)",
        "- Failed: #{(metrics.dig('http_req_failed', 'values', 'rate') * 100).round(2)}%",
        "- Checks passed: #{(metrics.dig('checks', 'values', 'rate').to_f * 100).round(2)}%",
        "- All requests: p50 #{total['p(50)'].round} ms, p95 #{total['p(95)'].round} ms",
        "",
        "Per-screen timings are in Grafana, dashboard Load test: #{GRAFANA}/d/load-test"
      ]
      out.join("summary.md").write("#{lines.join("\n")}\n")
      puts lines
    end
  end
end

namespace :load_test do
  namespace :monitoring do
    desc "Start local Prometheus and Grafana"
    task up: :environment do
      LoadTestRunner.monitoring_up
      puts "Grafana: #{LoadTestRunner::GRAFANA}"
    end

    desc "Stop local Prometheus and Grafana"
    task down: :environment do
      LoadTestRunner.compose("down")
    end
  end

  desc "Copy IRM_development into IRM_loadtest and create the load test users"
  task prepare: :environment do
    copy = LoadTestRunner::COPY_DB
    LoadTestRunner.mysql("DROP DATABASE IF EXISTS #{copy}")
    LoadTestRunner.mysql("CREATE DATABASE #{copy}")
    args = LoadTestRunner::MYSQL_ARGS
    dump = ["mysqldump", *args, "--single-transaction", "--quick", "--routines", "--triggers", LoadTestRunner::SOURCE_DB]
    statuses = Open3.pipeline([LoadTestRunner::MYSQL_ENV, *dump], [LoadTestRunner::MYSQL_ENV, "mysql", *args, copy])
    abort "Database copy failed" unless statuses.all?(&:success?)

    Rake::Task["load_test:seed"].invoke
  end

  desc "Add a fully populated demo firm to IRM_loadtest, index search, and create the load test users"
  task seed: :environment do
    env = { "LOAD_TEST" => "1", "REDIS_URL" => LoadTestRunner::REDIS_URL }
    firm = LoadTestRunner::DEMO_FIRM
    if LoadTestRunner.mysql("SELECT 1 FROM #{LoadTestRunner::COPY_DB}.entities WHERE name = '#{firm}' LIMIT 1").empty?
      # A dummy key: the seeder asks for one, and no AI call should be made or a real key stored
      system(env, "bin/rails", "irm:seed_demo_entity", "ENTITY_NAME=#{firm}", "GEMINI_API_KEY=load-test-no-ai", "EXECUTE=1") ||
        abort("Seeding the demo firm failed")
    end
    system(env, "bin/rails", "chewy:reset") || abort("Search indexing failed")
    system(env, "bin/rails", "runner", "load_test/seed_users.rb") || abort("Creating users failed")
  end

  desc "Run a profile (smoke, baseline, load). TARGET=local (default), rust or staging"
  task :run, [:profile] => :environment do |_task, args|
    profile = args[:profile] || "smoke"
    abort "Unknown profile #{profile}" unless %w[smoke baseline load].include?(profile)

    target = ENV.fetch("TARGET", "local")
    url = LoadTestRunner::TARGETS[target] || abort("TARGET must be one of #{LoadTestRunner::TARGETS.keys.join(', ')}")
    local = LoadTestRunner::LOCAL.include?(target)
    users = Rails.root.join("tmp/load_test/users.#{local ? 'local' : target}.json")
    abort "Missing #{users} (local: rake load_test:prepare; staging: see the design doc)" unless users.exist?

    out = Rails.root.join("tmp/load_test/#{Time.zone.now.strftime('%Y%m%d-%H%M%S')}-#{target}-#{profile}")
    FileUtils.mkdir_p(out)
    LoadTestRunner.monitoring_up

    k6 = lambda do
      env = {
        "K6_PROMETHEUS_RW_SERVER_URL" => "http://127.0.0.1:9090/api/v1/write",
        "K6_PROMETHEUS_RW_TREND_STATS" => "p(50),p(95),p(99)"
      }
      cores = local && Etc.nprocessors >= 12 ? %w[taskset -c 8,9] : []
      system(env, *cores, "k6", "run", "-o", "experimental-prometheus-rw", "--tag", "target=#{target}",
             "--tag", "testid=#{out.basename}",
             "-e", "BASE_URL=#{url}", "-e", "PROFILE=#{profile}", "-e", "USERS_FILE=#{users}", "-e", "OUT=#{out}",
             "load_test/main.js")
    end

    passed = false
    if local
      LoadTestRunner.with_local_server(out, rust: target == "rust") { passed = k6.call }
    else
      passed = k6.call
    end

    if out.join("summary.json").exist?
      LoadTestRunner.report(out, target:, profile:)
      rows = LoadTestRunner.screen_timings(out.basename.to_s).map { |row| row.join(",") }
      out.join("screens.csv").write("#{['screen,p95_ms,requests,rust', *rows].join("\n")}\n")
    end
    puts "Results: #{out}"
    abort "Run failed or broke a limit" unless passed
  end

  desc "Compare two runs' CPU, memory and per-screen timings (folders under tmp/load_test)"
  task :compare, %i[first second] => :environment do |_task, args|
    dirs = [args[:first], args[:second]].map { |name| Rails.root.join("tmp/load_test", File.basename(name.to_s)) }
    text = LoadTestRunner.compare(*dirs)
    dirs.last.join("compare.md").write(text)
    puts text
  end

  desc "Drop the load test database"
  task clean: :environment do
    LoadTestRunner.mysql("DROP DATABASE IF EXISTS #{LoadTestRunner::COPY_DB}")
    FileUtils.rm_f(Rails.root.join("tmp/load_test/users.local.json"))
  end
end
