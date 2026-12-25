# The irm-rs router (../irm-rs, docs/ROUTER.md) as an OPTIONAL replacement for nginx. Staging only.
#
#   bundle exec cap staging_in deploy                                  # as always: Rails only
#   DEPLOY_RUST=true bundle exec cap staging_in deploy                 # Rails, then Rust takes port 80 and nginx stops
#   DEPLOY_RUST=true RUST_LISTS=on bundle exec cap staging_in deploy   # the same, with Rust drawing the list pages
#
#   bundle exec cap staging_in rust:nginx_back                         # stop Rust, start nginx again
#
# No infrastructure changes: the ALB keeps sending to port 80. While Rust has it, a file (NGINX_OFF) keeps
# nginx from starting, so `service nginx restart` at the end of every deploy does nothing instead of failing.
# The nginx: tasks look for that file and act on whichever is serving: nginx:switch_maintenance and switch_app
# turn Rust's maintenance page on and off, nginx:update also reinstalls Rust's service.
#
# Needs on the deploying machine: Docker and the irm-rs checkout (RUST_DIR, default ../irm-rs; RUST_REF,
# default HEAD: only committed code is built).
require "shellwords"
require "tmpdir"

module RustRouter
  SERVICE = "irm-rs".freeze
  HOME = "/home/ubuntu/irm-rs".freeze
  PUMA_BIND = "tcp://127.0.0.1:3000".freeze
  # While this file exists nginx does not start (a systemd condition), not at boot and not on `restart`
  NGINX_OFF = "#{HOME}/nginx_off".freeze
  NGINX_DROP_IN = "/etc/systemd/system/nginx.service.d".freeze
  # While this file exists Rust answers every request with the maintenance page
  MAINTENANCE = "#{HOME}/maintenance".freeze
  # Debian bookworm's C library is older than Ubuntu 24.04's, so what it builds runs on the server
  BUILD_IMAGE = "rust:1-bookworm".freeze

  def self.requested? = ENV["DEPLOY_RUST"] == "true"

  class << self
    # [commit, tarball], filled by rust:build
    attr_accessor :built
  end

  # Builds the committed code and returns [commit, tarball of the binary and the templates it reads at start]
  def self.build
    repo = ENV.fetch("RUST_DIR", File.expand_path("../irm-rs", Dir.pwd))
    ref = ENV.fetch("RUST_REF", "HEAD")
    sha = IO.popen(["git", "-C", repo, "rev-parse", "--short", ref], &:read).strip
    raise "#{repo}: no commit '#{ref}'" if sha.empty?

    tarball = File.join(Dir.tmpdir, "irm-rs-#{sha}.tar.gz")
    Dir.mktmpdir("irm-rs-build") do |dir|
      # 1. A clean copy of the commit: uncommitted work in the checkout is never shipped
      system("git -C #{repo.shellescape} archive #{sha} | tar -x -C #{dir.shellescape}", exception: true)
      # 2. Release build in the container; the two volumes keep downloads and compiled libraries between runs
      system("docker", "run", "--rm", "-v", "#{dir}:/src", "-v", "irm-rs-registry:/usr/local/cargo/registry",
             "-v", "irm-rs-target:/target", "-e", "CARGO_TARGET_DIR=/target", "-w", "/src", BUILD_IMAGE,
             "sh", "-c",
             # git archive dates files by their commit, so cargo would keep a newer build of another commit
             "find /src -type f -exec touch {} + && cargo build --release --locked && cp /target/release/irm-rs /src/irm-rs.bin", exception: true)
      # 3. Only what runs
      system("tar", "-czf", tarball, "-C", dir, "app", "Rocket.toml", "irm-rs.bin", exception: true)
    end
    [sha, tarball]
  end
end

namespace :rust do
  task :staging_only do
    raise "irm-rs is for staging only: see irm-rs/docs/ROUTER.md for what production still lacks" unless fetch(:stage).to_s == "staging"
  end

  # Before anything is deployed: a wrong stage, no Docker or a failed build stops here, with nothing changed
  task :build do
    next unless RustRouter.requested?

    invoke "rust:staging_only"
    RustRouter.built = RustRouter.build
  end

  # Gives Puma a local port beside its socket file. shared/puma.rb is rewritten by IRM:setup, so checked every time
  task puma_port: :staging_only do
    on roles(:app) do
      conf = "#{shared_path}/puma.rb"
      line = "bind '#{RustRouter::PUMA_BIND}'"
      next if test("grep -qxF \"#{line}\" #{conf}")

      execute :cp, conf, "#{conf}.before-rust"
      # The newline first: the file ends without one, and `endbind ...` would stop Puma from starting
      execute "printf '\\n%s\\n' \"#{line}\" >> #{conf}"
      execute :sudo, "systemctl restart puma_IRM_#{fetch(:stage)}"
      # systemd reports success even if Puma then dies, so ask it
      unless test(:curl, "-fsS -o /dev/null --retry 45 --retry-delay 2 --retry-all-errors -H 'X-Forwarded-Proto: https' #{RustRouter::PUMA_BIND.sub('tcp', 'http')}/users/sign_in")
        execute :cp, "#{conf}.before-rust", conf
        execute :sudo, "systemctl restart puma_IRM_#{fetch(:stage)}"
        raise "Puma did not answer on #{RustRouter::PUMA_BIND}: puma.rb is restored"
      end
    end
  end

  desc "Build irm-rs, install it and let it take port 80 from nginx (needs DEPLOY_RUST=true)"
  task deploy: :build do
    raise "set DEPLOY_RUST=true" unless RustRouter.requested?

    invoke "rust:puma_port"
    sha, tarball = RustRouter.built
    on roles(:app) do
      release = "#{RustRouter::HOME}/releases/#{Time.now.utc.strftime('%Y%m%d%H%M%S')}-#{sha}"
      app = current_path.to_s
      # 1. The new release
      execute :mkdir, "-p", "#{release}/config"
      upload! tarball, "/tmp/irm-rs.tar.gz"
      execute :tar, "-xzf", "/tmp/irm-rs.tar.gz", "-C", release
      execute :rm, "-f", "/tmp/irm-rs.tar.gz"
      # 2. Settings, keys, translations and files are Rails' own, through `current`
      ["config/database.yml", "config/credentials", "config/locales", ".env", ".env.#{fetch(:stage)}", "public"].each do |path|
        execute :ln, "-sfn", "#{app}/#{path}", "#{release}/#{path}"
      end
      execute :ln, "-sfn", release, "#{RustRouter::HOME}/current"
      execute "ls -1dt #{RustRouter::HOME}/releases/* | tail -n +4 | xargs -r rm -rf"
    end
    # 3. The service
    invoke "rust:install_unit"
    invoke "rust:restart"
  end

  task install_unit: :staging_only do
    on roles(:app) do
      unit = ERB.new(File.read("config/deploy/services/irm_rs.service.erb")).result(binding)
      upload! StringIO.new(unit), "/tmp/irm-rs.service"
      execute :sudo, "mv /tmp/irm-rs.service /etc/systemd/system/#{RustRouter::SERVICE}.service"
      # Created here as ubuntu: systemd would create it as root, which the log rotation (run by ubuntu) cannot empty
      execute :touch, "#{shared_path}/log/#{RustRouter::SERVICE}.log"
      execute :sudo, "systemctl daemon-reload"
    end
  end

  # nginx:update's half for Rust: reinstall the service and restart, keeping the lists setting the server has
  task :update do
    serving = false
    on(roles(:app)) { serving = test("[ -f #{RustRouter::NGINX_OFF} ]") }
    next unless serving

    on(roles(:primary)) { ENV["RUST_LISTS"] = capture("sed -n 's/^Environment=RUST_LISTS=//p' /etc/systemd/system/#{RustRouter::SERVICE}.service").strip } unless ENV["RUST_LISTS"]
    invoke "rust:install_unit"
    invoke "rust:restart"
  end

  desc "Stop nginx, (re)start irm-rs on port 80 and check it; nginx comes back if the check fails"
  task restart: :staging_only do
    on roles(:app), in: :sequence do
      # nginx is showing its maintenance site: taking port 80 now would put the app back in front of users
      raise "the site is in maintenance: run nginx:switch_app first" if test("[ -L /etc/nginx/sites-enabled/maintenance ]")

      # Nothing is stopped unless there is a service to take over with
      raise "irm-rs is not installed: run a DEPLOY_RUST=true deploy" unless test("[ -f /etc/systemd/system/#{RustRouter::SERVICE}.service -a -x #{RustRouter::HOME}/current/irm-rs.bin ]")

      # 1. Tell systemd not to start nginx while the marker is there
      upload! StringIO.new("[Unit]\nConditionPathExists=!#{RustRouter::NGINX_OFF}\n"), "/tmp/irm-rs-nginx.conf"
      execute :sudo, "mkdir -p #{RustRouter::NGINX_DROP_IN}"
      execute :sudo, "mv /tmp/irm-rs-nginx.conf #{RustRouter::NGINX_DROP_IN}/irm-rs.conf"
      execute :sudo, "systemctl daemon-reload"
      begin
        # 2. Free port 80, then start Rust on it
        execute :touch, RustRouter::NGINX_OFF
        execute :sudo, "systemctl stop nginx"
        execute :sudo, "systemctl enable #{RustRouter::SERVICE}"
        execute :sudo, "systemctl restart #{RustRouter::SERVICE}"
        # 3. Through Rust to Rails' sign-in page, as the ALB's health check does
        execute :curl, "-fsS -o /dev/null --retry 15 --retry-delay 2 --retry-all-errors http://127.0.0.1:80/users/sign_in"
      rescue StandardError
        execute :sudo, "systemctl disable --now #{RustRouter::SERVICE}"
        execute :rm, "-f", RustRouter::NGINX_OFF
        execute :sudo, "systemctl start nginx"
        raise "irm-rs did not take port 80: nginx is serving again, see #{shared_path}/log/irm-rs.log"
      end
    end
  end

  desc "Stop irm-rs and give port 80 back to nginx"
  task nginx_back: :staging_only do
    on roles(:app), in: :sequence do
      # nginx would come back serving the app, ending a maintenance that Rust is showing
      raise "the site is in maintenance: run nginx:switch_app first" if test("[ -f #{RustRouter::MAINTENANCE} ]")

      execute :sudo, "systemctl disable --now #{RustRouter::SERVICE}"
      execute :rm, "-f", RustRouter::NGINX_OFF
      execute :sudo, "systemctl start nginx"
      execute :curl, "-fsS -o /dev/null --retry 15 --retry-delay 2 --retry-all-errors http://127.0.0.1:80/users/sign_in"
    end
  end

  # Runs at the end of every deploy
  task :after_deploy do
    next unless fetch(:stage).to_s == "staging"

    begin
      if RustRouter.requested?
        invoke "rust:deploy"
      else
        # An installed Rust must restart after every Rails deploy: it reads the list of javascript files once, at start
        installed = false
        on(roles(:app)) { installed = test("systemctl is-enabled --quiet #{RustRouter::SERVICE}") }
        next unless installed

        invoke "rust:puma_port"
        invoke "rust:restart"
      end
    rescue StandardError => e
      # Not raised: Rails is live by now, and this hook runs before the deploy's permissions, notice and checklist
      warn "\n❌ RAILS IS DEPLOYED, BUT RUST FAILED: #{e.message}\n"
    end
  end
end

before "deploy:starting", "rust:build"
after "deploy:finished", "rust:after_deploy"
