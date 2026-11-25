# Simulated integration connections for demos and testing, in any environment, for one entity
# (openspec/changes/integration-connections, design D16). Dry run unless EXECUTE=1.
#
#   bin/rails "integrations:simulate:connect[slack,123]"        EXECUTE=1 to create
#   bin/rails "integrations:simulate:fail[456,refused]"         or transient
#   bin/rails "integrations:simulate:recover[456]"
#   bin/rails "integrations:simulate:remove[456]"
namespace :integrations do
  namespace :simulate do
    run = lambda do |&blk|
      blk.call(IntegrationSimulation.new(execute: ENV["EXECUTE"] == "1"))
    rescue IntegrationSimulation::Error => e
      abort("integrations:simulate — #{e.message}")
    end

    desc "Create a simulated connection (provider, entity_id). Dry run unless EXECUTE=1"
    task :connect, %i[provider entity_id] => :environment do |_t, args|
      run.call { |sim| sim.connect(args[:provider], args[:entity_id]) }
    end

    desc "Make a simulated connection fail (connection_id, refused|transient). Dry run unless EXECUTE=1"
    task :fail, %i[connection_id mode] => :environment do |_t, args|
      run.call { |sim| sim.fail(args[:connection_id], args[:mode]) }
    end

    desc "Return a simulated connection to Connected (connection_id). Dry run unless EXECUTE=1"
    task :recover, %i[connection_id] => :environment do |_t, args|
      run.call { |sim| sim.recover(args[:connection_id]) }
    end

    desc "Disconnect a simulated connection (connection_id). Dry run unless EXECUTE=1"
    task :remove, %i[connection_id] => :environment do |_t, args|
      run.call { |sim| sim.remove(args[:connection_id]) }
    end
  end
end
