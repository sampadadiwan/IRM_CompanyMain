# frozen_string_literal: true

# features/ai/support_console/provisioning.feature — the provisioning tasks' pure decisions, with no AWS call.

def load_support_console_tasks
  return if defined?(SupportConsoleDbAccess)

  require "rake"
  load Rails.root.join("lib/tasks/support_console/db_access.rake").to_s
end

When('the provisioning region is worked out for {string} with REGION {string}') do |env_name, region|
  load_support_console_tasks
  previous = ENV.fetch("REGION", nil)
  ENV["REGION"] = region.presence
  @region_error = nil
  @region = SupportConsoleDbAccess.region(SupportConsoleDbAccess::ENVIRONMENTS.fetch(env_name))
rescue SystemExit => e
  # abort raises SystemExit carrying the message.
  @region_error = e.message
ensure
  ENV["REGION"] = previous
end

Then('it is refused with {string}') do |text|
  expect(@region_error).to include(text)
end

Then('the region is {string}') do |region|
  expect(@region_error).to be_nil
  expect(@region).to eq(region)
end

# AWS answers from stubs; the requests the task makes are what is checked.
def stub_replica_groups(replica_groups)
  load_support_console_tasks
  load Rails.root.join("lib/tasks/support_console/machine.rake").to_s unless defined?(SupportConsoleMachine)
  interface = lambda do |context|
    replica = context.params[:filters].first[:values] == ["10.0.4.78"]
    { network_interfaces: [{ network_interface_id: replica ? "eni-replica" : "eni-primary", vpc_id: "vpc-1",
                             groups: (replica ? replica_groups : ["sg-app"]).map { |id| { group_id: id } } }] }
  end
  @ec2 = Aws::EC2::Client.new(region: "ap-south-1", credentials: Aws::Credentials.new("test", "test"), stub_responses: {
                                describe_network_interfaces: interface, describe_security_groups: { security_groups: [] },
                                create_security_group: { group_id: "sg-new" }
                              })
end

Given('the primary and the replica share the security group {string}') do |group|
  stub_replica_groups([group])
end

Given('the replica also has the security group {string}') do |group|
  stub_replica_groups(["sg-app", group])
end

When("the replica's own security group is set up") do
  allow(SupportConsoleDbAccess).to receive_messages(ec2: @ec2, execute?: true)
  config = SupportConsoleDbAccess::ENVIRONMENTS.fetch("production.in")
  SupportConsoleDbAccess.ensure_replica_group!("production.in", config, "10.0.3.182", "10.0.4.78")
end

# @return [Array<Hash>] the changes made to network interfaces
def interface_changes
  @ec2.api_requests.select { |request| request[:operation_name] == :modify_network_interface_attribute }.pluck(:params)
end

Then("the replica's security groups become {string}") do |groups|
  expect(interface_changes).to eq([{ network_interface_id: "eni-replica", groups: groups.split(", ") }])
end

Then("the replica's security groups are not changed") do
  expect(interface_changes).to be_empty
end
