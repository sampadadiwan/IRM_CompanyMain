# RUST=true runs the features against the Rust app: the browser opens irm-rs (../irm-rs), which draws the list pages and passes everything else -
# sign-in, saving, pages it does not have - to the Rails inside this process. Without RUST=true this file does nothing.
#
#   RUST=true bundle exec cucumber features/rust_lists/funds.feature                 # add BROWSER=true to watch it
#
# irm-rs reads this worker's own SQLite test file, read-only, with a build made for that (its normal build speaks MySQL only).
# Ports: Rails 3100 + TEST_ENV_NUMBER as always, irm-rs 100 above it. IRM_RS_PATH: where irm-rs is, when not beside this app.
module RustBackend
  ROOT = File.expand_path(ENV.fetch("IRM_RS_PATH", "../irm-rs"), Rails.root)
  BUILD_DIR = File.join(ROOT, "target/sqlite")
  # What config/database.yml gives a test process
  TEST_FILE = %r{\A/dev/shm/test_\d*\.sqlite3\z}
  # irm-rs' log: "12:31:35.238 #4977 < 200 rust 12ms GET /funds | ..."
  ANSWER = /#\h+ < \d{3} (?<app>rust|rails) .*? (?<verb>GET|POST|PATCH|PUT|DELETE) (?<path>[^?\s]+)/

  module_function

  def enabled? = ENV["RUST"].present?

  def start!
    file = database_file
    build!
    # Rails first (Capybara starts it with the first session): irm-rs reads the page's list of scripts from it once, when it starts
    Capybara.current_session
    # Its first page takes long. Wait for it here: irm-rs would ask again later, and that request could take the login a scenario has queued
    # for "the next request" (Warden's login_as)
    Net::HTTP.start("localhost", Capybara.server_port, read_timeout: 120) { |http| http.get("/users/sign_in") }
    port = Capybara.server_port + 100
    raise "Port #{port} is taken: another run may be using it" if answers?(port)

    @log = File.join(ROOT, "tmp/cucumber-rust-#{ENV['TEST_ENV_NUMBER'].presence || 0}.log")
    env = {
      "RAILS_ENV" => "test", "DATABASE_URL" => "sqlite://#{file}", "UPLOAD_SERVER" => "app",
      "ROCKET_PORT" => port.to_s, "RAILS_UPSTREAM" => "http://localhost:#{Capybara.server_port}",
      "IRM_LOG" => "debug", "NO_COLOR" => "1"
    }
    @pid = Process.spawn(env, File.join(BUILD_DIR, "debug/irm-rs"), chdir: ROOT, out: @log, err: @log)
    at_exit { finish! }
    # Which bytes of the log belong to which scenario (read after a full run, to name the scenario behind each hand-over)
    @marks = @log.sub(/\.log\z/, ".scenarios.tsv")
    File.write(@marks, "")
    wait_until_up(port)
    use_address!(port)
  end

  # One line per scenario: location, status, first and last byte of its part of the log
  def mark(scenario, from)
    File.write(@marks, "#{scenario.location}\t#{scenario.status}\t#{from}\t#{log_size}\n", mode: "a")
  end

  def log_size = File.size(@log)

  # The file Rails itself is connected to, so both apps always share one. Anything but a test file: refuse
  def database_file
    config = ActiveRecord::Base.connection_db_config
    file = config.database.to_s
    raise "Refusing to start: #{file} is not a test file of the suite" unless Rails.env.test? && config.adapter == "sqlite3" && file.match?(TEST_FILE)

    file
  end

  # Quick when nothing changed; parallel workers wait for each other's build
  def build!
    raise "irm-rs is not at #{ROOT}: set IRM_RS_PATH" unless File.exist?(File.join(ROOT, "Cargo.toml"))

    puts "Building irm-rs (a few minutes the first time)..."
    path = [ENV.fetch("PATH"), File.expand_path("~/.cargo/bin")].join(":")
    output, status = Open3.capture2e({ "CARGO_TARGET_DIR" => BUILD_DIR, "PATH" => path }, "cargo", "build", "--features", "sqlite_tests", chdir: ROOT)
    raise "irm-rs did not build:\n#{output.last(3000)}" unless status.success?
  end

  # The browser's address, and the one in links and emails (env.rb set them to the Rails port)
  def use_address!(port)
    Capybara.app_host = "http://localhost:#{port}"
    %w[HOST DOMAIN BASE_DOMAIN].each { |name| ENV[name] = "localhost:#{port}" }
    ENV["BASE_URL"] = Capybara.app_host
    ENV["SITES"] = { IN: Capybara.app_host, US: Capybara.app_host }.to_json
    SiteRegistry.reset!
    Rails.application.routes.default_url_options[:host] = ENV.fetch("HOST")
  end

  def wait_until_up(port)
    100.times do
      return if answers?(port)
      raise "irm-rs stopped at start:\n#{File.read(@log).last(2000)}" if Process.waitpid(@pid, Process::WNOHANG)

      # Kept: the poll interval of this wait loop, not a fixed wait
      sleep 0.1
    end
    raise "irm-rs did not answer on #{port} within 10 seconds: see #{@log}"
  end

  def answers?(port)
    TCPSocket.new("127.0.0.1", port).close
    true
  rescue Errno::ECONNREFUSED
    false
  end

  # Stops the process started here, and only that one; then says which app answered each page: a green run proves nothing about Rust if
  # Rails drew them all
  def finish!
    begin
      Process.kill("TERM", @pid)
      Process.wait(@pid)
    rescue Errno::ESRCH, Errno::ECHILD
      nil
    end
    puts "\nAnswered by (why Rails answered: 'why:' in #{@log}):"
    served_by.sort.each { |page, apps| puts "  #{page.ljust(45)} #{apps.sort.map { |app, n| "#{app} #{n}" }.join(', ')}" }
  end

  # { "GET /funds" => { "rust" => 12, "rails" => 1 } }, files left out
  def served_by
    File.foreach(@log).with_object(Hash.new { |h, k| h[k] = Hash.new(0) }) do |line, pages|
      answer = line.scrub.match(ANSWER)
      next if answer.nil? || answer[:path].match?(%r{\.\w{2,5}\z|\A/(?:assets|modernize|cable)\b})

      pages["#{answer[:verb]} #{answer[:path].gsub(%r{/\d+}, '/:id')}"][answer[:app]] += 1
    end
  end
end

# In BeforeAll, not while loading: by then every support file has run, and none can put its own address back
if RustBackend.enabled?
  BeforeAll { RustBackend.start! }
  Before { @rust_log_from = RustBackend.log_size }
  After { |scenario| RustBackend.mark(scenario, @rust_log_from) }
end
