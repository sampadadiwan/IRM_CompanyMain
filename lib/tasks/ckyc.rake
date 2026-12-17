# CKYC 2.0 reference data (openspec/changes/ckyc-2-0-digio, tasks 5.1).
#
#   bin/rails ckyc:import_districts            # dry run: counts what would be loaded
#   EXECUTE=1 bin/rails ckyc:import_districts  # replaces ckyc_districts from db/data/ckyc
#   bin/rails ckyc:link_identities             # dry run: counts KYCs saved before CKYC 2.0
#   EXECUTE=1 bin/rails ckyc:link_identities   # gives each of them its CKYC identity
#   bin/rails ckyc:proxy:check                 # CKYC 1.0: does this server reach CERSAI through tinyproxy?
#   … | bin/rails ckyc:keys:backup ENV_NAME=staging.in FUND=acme     # fund's private keys → encrypted file
#   bin/rails ckyc:keys:restore ENV_NAME=staging.in FUND=acme | …    # and back (lib/tasks/support/ckyc_key_vault.rb)
#   bin/rails ckyc:keys:show ENV_NAME=staging.in FUND=acme           # what a backup holds (names, sizes, hashes)
#
# A fund's own CKYC host (lib/tasks/support/ckyc_host.rb); dry run unless EXECUTE=1:
#   bin/rails ckyc:host:create CLIENT=acme ENV_NAME=staging.in        # t3.small + tinyproxy, security group, Elastic IP (INSTANCE_TYPE to change)
#                                                                     # a new Elastic IP also needs NEW_IP=1
#   bin/rails ckyc:host:admin_open CLIENT=acme ENV_NAME=staging.in PORT=1432   # Digio's UI from your IP only
#   bin/rails ckyc:host:admin_close CLIENT=acme ENV_NAME=staging.in   # back to the Rails servers only
#   bin/rails ckyc:host:show CLIENT=acme ENV_NAME=staging.in
require_relative "support/ckyc_key_vault"
require_relative "support/ckyc_host"

namespace :ckyc do
  desc "Load CERSAI's district + pincode master into ckyc_districts (dry run unless EXECUTE=1)"
  task import_districts: :environment do
    rows = CkycDistrict.rows_from_files
    districts = rows.map { |r| [r[:state_code], r[:district_code]] }.uniq.size
    puts "ckyc_districts: #{rows.size} rows, #{districts} districts, #{rows.count { |r| r[:pincode] }} pincode links " \
         "(currently #{CkycDistrict.count} rows)"
    if ENV["EXECUTE"] == "1"
      puts "Imported #{CkycDistrict.import!} rows"
    else
      puts "Dry run - set EXECUTE=1 to import"
    end
  end

  # KYCs saved before this release have no identity, so the list's CKYC column and filter can't see
  # them (Register links one on demand). Only Indian-shaped PANs; India region only.
  desc "Link KYCs saved before CKYC 2.0 to their CKYC identity (dry run unless EXECUTE=1)"
  task link_identities: :environment do
    abort "CKYC is India only: AWS_REGION must start with ap-south" unless CkycConnection.india_region?

    scope = InvestorKyc.where(ckyc_identity_id: nil).where.not(PAN: [nil, ""])
    linked = skipped = 0
    scope.select(:id, :entity_id, :PAN, :kyc_type).find_each do |kyc|
      next skipped += 1 unless kyc.ckyc_pan?
      next linked += 1 unless ENV["EXECUTE"] == "1"

      identity = CkycIdentity.for(kyc)
      next skipped += 1 if identity.nil?

      InvestorKyc.where(id: kyc.id).update_all(ckyc_identity_id: identity.id)
      linked += 1
    end
    puts "#{ENV['EXECUTE'] == '1' ? 'Linked' : 'Would link'} #{linked} KYCs; #{skipped} skipped (PAN not an Indian PAN, or no fund)"
    puts "Dry run - set EXECUTE=1 to link" unless ENV["EXECUTE"] == "1"
  end

  namespace :proxy do
    desc "Check that CERSAI is reachable through each client's CKYC/KRA server (sends no CKYC request)"
    task check: :environment do
      servers = WithServerIp.clients_by_server
      puts "No CKYC or KRA connection has a server IP" if servers.empty?
      problems = servers.count do |server_ip, clients|
        failure = Ckyc::Cersai::ProxyCheck.failure(server_ip)
        puts "#{clients.sort.join(', ')}  #{server_ip}  #{failure ? "FAILED: #{failure}" : 'OK'}"
        failure
      end

      # CKYC 2.0 connections go to a service URL and need no server
      without = (Ckyc.v2? ? [KraConnection] : [CkycConnection, KraConnection]).flat_map do |model|
        model.where(server_ip: [nil, ""]).includes(:entity).map { |c| "#{c.entity.name} (#{WithServerIp::LABELS.fetch(model.name)})" }
      end
      without.each { |name| puts "#{name}  no server IP: enter it on the connection in Admin, then Test connection" }

      abort if problems.positive? || without.any?
    end
  end

  # Each fund's private keys live only on the CKYC host's data disk; this keeps an encrypted copy in the repo
  # (config/ckyc_keys/<env>/<fund>.yml.enc, the <env> credentials key). No :environment: runs on a laptop.
  namespace :keys do
    vault = -> { CkycKeyVault.new(env_name: ENV.fetch("ENV_NAME", nil), fund: ENV.fetch("FUND", nil)) }

    desc "Save a fund's CKYC private keys (tar on stdin) to config/ckyc_keys/ENV_NAME/FUND.yml.enc"
    task :backup do # rubocop:disable Rails/RakeEnvironment -- laptop-only, no app or database needed
      v = vault.call
      $stdin.binmode
      summary = v.backup($stdin, source: ENV.fetch("SOURCE", nil))
      warn "Saved #{v.path}:"
      summary.each { |line| warn "  #{line}" }
    rescue CkycKeyVault::Error => e
      abort e.message
    end

    desc "Write a fund's saved CKYC private keys as a tar stream to stdout"
    task :restore do # rubocop:disable Rails/RakeEnvironment -- laptop-only, no app or database needed
      abort "stdout is a terminal: pipe it into ssh … 'tar -C /opt/ckyc/<fund>/api-server -xpf -'" if $stdout.tty?
      v = vault.call
      $stdout.binmode
      summary = v.restore($stdout)
      warn "Restored from #{v.path}:"
      summary.each { |line| warn "  #{line}" }
    rescue CkycKeyVault::Error => e
      abort e.message
    end

    desc "List what a fund's CKYC key backup holds (names, sizes, short SHA-256; no contents)"
    task :show do # rubocop:disable Rails/RakeEnvironment -- laptop-only, no app or database needed
      v = vault.call
      puts v.show
    rescue CkycKeyVault::Error => e
      abort e.message
    end
  end

  # AWS access comes from ENV_NAME's Rails credentials (aws:environment), never from the shell
  namespace :host do
    host = lambda do
      env_name = ENV.fetch("ENV_NAME") { abort "ENV_NAME=staging.in (or production.in) is required" }
      stack = env_name.split(".").first
      abort "Production: only someone with production access runs this, with CONFIRM_PRODUCTION=true" if stack == "production" && ENV["CONFIRM_PRODUCTION"] != "true"
      Rake::Task["aws:environment"].reenable
      Rake::Task["aws:environment"].invoke(env_name)
      CkycHost.new(client: ENV.fetch("CLIENT", nil), stack:, region: ENV.fetch("AWS_REGION", nil),
                   execute: ENV["EXECUTE"] == "1", new_ip: ENV["NEW_IP"] == "1", app_server: ENV.fetch("APP_SERVER", "AppServer"))
    end

    desc "Create a fund's own CKYC host: instance with tinyproxy, security group, Elastic IP (dry run unless EXECUTE=1)"
    task :create do # rubocop:disable Rails/RakeEnvironment -- laptop-only, AWS calls only
      host.call.create(instance_type: ENV.fetch("INSTANCE_TYPE", CkycHost::INSTANCE_TYPE))
    rescue CkycHost::Error => e
      abort e.message
    end

    desc "Open Digio's UI (PORT+2800) and API (PORT) on a fund's CKYC host to one IP (default: yours)"
    task :admin_open do # rubocop:disable Rails/RakeEnvironment -- laptop-only, AWS calls only
      ip = ENV.fetch("IP") { Net::HTTP.get(URI("https://checkip.amazonaws.com")).strip }
      host.call.admin_open(port: ENV.fetch("PORT") { abort "PORT=<the round's service port> is required" }, ip:)
    rescue CkycHost::Error => e
      abort e.message
    end

    desc "Close every internet rule on a fund's CKYC host, leaving only the Rails servers (dry run unless EXECUTE=1)"
    task :admin_close do # rubocop:disable Rails/RakeEnvironment -- laptop-only, AWS calls only
      host.call.admin_close
    rescue CkycHost::Error => e
      abort e.message
    end

    desc "Show a fund's CKYC host: instance, Elastic IP, security group rules"
    task :show do # rubocop:disable Rails/RakeEnvironment -- laptop-only, AWS calls only
      host.call.show
    rescue CkycHost::Error => e
      abort e.message
    end
  end
end
