# Live (real, not simulated) integration setup and testing, for developers tasked with a connector.
# Step-by-step guides: docs/modules/integrations/live_testing/README.md and one <key>.md per connector.
#
#   bin/rails "integrations:live:readiness[xero]"              app credentials, redirect URI, sandbox — per connector
#   bin/rails integrations:live:readiness                       every connector
#   bin/rails "integrations:live:contracts[salesforce]"        contracts against the vendor sandbox (integrations.<key>.sandbox)
#   bin/rails "integrations:live:connections[hubspot]"         real connections (all connectors when no key)
#   bin/rails "integrations:live:probe[123]"                    read-only: renew the sign-in, run the GET contracts
#   bin/rails "integrations:live:exercise[123]"                 dry run; EXECUTE=1 runs every step that applies
#   bin/rails "integrations:live:exercise[123,sync]"            one step: test_message | sync | send_all | reconcile
#   bin/rails "integrations:live:report[123]"                   markdown report to tmp/integration_live/ (SINCE=hours, default 24)
#
# USER_ID=<id> runs exercise steps as that user (default: whoever connected it).
namespace :integrations do
  namespace :live do
    guard = lambda do |&blk|
      blk.call
    rescue IntegrationLiveCheck::Error => e
      abort("integrations:live — #{e.message}")
    end
    print_lines = ->(lines) { lines.each { |line| puts line } }

    desc "Is this region ready for a real connection? (key, or every connector)"
    task :readiness, %i[key] => :environment do |_t, args|
      guard.call do
        keys = args[:key].present? ? [args[:key]] : IntegrationLiveCheck::CREDENTIALS.keys
        missing = false
        keys.each do |key|
          lines = IntegrationLiveCheck.readiness(key)
          missing ||= lines.any? { |l| l.level == :missing }
          print_lines.call(lines)
          puts
        end
        abort("integrations:live — something is missing (see [MISSING] above)") if missing
      end
    end

    desc "Run a connector's contracts against the vendor sandbox (credentials integrations.<key>.sandbox)"
    task :contracts, %i[key] => :environment do |_t, args|
      guard.call do
        results = IntegrationLiveCheck.contracts(args.fetch(:key))
        next puts("No integrations.#{args[:key]}.sandbox credentials: skipped. See #{IntegrationLiveCheck.guide_path(args[:key])}") if results.nil?

        results.each { |r| puts "#{r.ok ? '[ok]  ' : '[FAIL]'} #{r.name}#{" — #{r.problems.join('; ')}" unless r.ok}" }
        failed = results.count { |r| !r.ok }
        puts "#{results.size - failed}/#{results.size} contracts match"
        abort("integrations:live — #{failed} contract(s) no longer match the vendor") if failed.positive?
      end
    end

    desc "List real (not simulated) connections (key optional)"
    task :connections, %i[key] => :environment do |_t, args|
      guard.call do
        list = IntegrationLiveCheck.connections(args[:key])
        next puts("No real connections#{" for #{args[:key]}" if args[:key].present?}.") if list.empty?

        list.each do |c|
          puts format("%-6d %-13s %-16s %-45s %s (%d)", c.id, c.provider, c.status, c.name.first(45), c.entity.name, c.entity_id)
        end
      end
    end

    desc "Read-only check of a real connection: sign-in renewal and the GET contracts (connection_id)"
    task :probe, %i[connection_id] => :environment do |_t, args|
      guard.call do
        lines = IntegrationLiveCheck.new(IntegrationLiveCheck.real_connection(args.fetch(:connection_id))).probe
        print_lines.call(lines)
        abort("integrations:live — probe found a problem") if lines.any? { |l| l.level == :missing }
      end
    end

    desc "Run a real connection's actions now (connection_id, step optional). Dry run unless EXECUTE=1"
    task :exercise, %i[connection_id step] => :environment do |_t, args|
      guard.call do
        connection = IntegrationLiveCheck.real_connection(args.fetch(:connection_id))
        user = ENV["USER_ID"].present? ? User.find(ENV["USER_ID"]) : nil
        check = IntegrationLiveCheck.new(connection, user:, execute: ENV["EXECUTE"] == "1")
        print_lines.call(check.exercise(args[:step].present? ? [args[:step]] : nil))
      end
    end

    desc "Write a markdown report of a real connection's Activity for review (connection_id). SINCE=hours (24)"
    task :report, %i[connection_id] => :environment do |_t, args|
      guard.call do
        connection = IntegrationLiveCheck.real_connection(args.fetch(:connection_id))
        hours = ENV.fetch("SINCE", "24").to_f
        puts "Report written: #{IntegrationLiveCheck.new(connection).report(since: hours.hours.ago)}"
      end
    end
  end
end
