require Rails.root.join("lib/tasks/support/ckyc_host").to_s
require "open3"

module CkycHostLaunchWorld
  WEB_SG = "sg-web".freeze

  def stub_ckyc_ec2(existing:)
    @ec2 = Aws::EC2::Client.new(region: "ap-south-1", stub_responses: true)
    app = { instance_id: "i-app", vpc_id: "vpc-1", subnet_id: "subnet-1", key_name: "key",
            security_groups: [{ group_id: WEB_SG, group_name: "web-sg-test" }] }
    shared = { instance_id: "i-shared", iam_instance_profile: { arn: "arn:aws:iam::1:instance-profile/ckyc" } }
    host = { instance_id: "i-fund", private_ip_address: "10.0.1.9", instance_type: "t3.medium", image_id: "ami-1" }
    @ec2.stub_responses(:describe_instances, lambda { |context|
      named = context.params[:filters].find { |f| f[:name] == "tag:Name" }&.dig(:values)&.first
      found = case named
              when "AppServer" then [app]
              when "CkycHost" then [shared]
              else existing ? [host] : []
              end
      { reservations: [{ instances: found }] }
    })
    address = { public_ip: "203.0.113.7", allocation_id: "eipalloc-1", instance_id: "i-fund" }
    @ec2.stub_responses(:describe_addresses, addresses: existing ? [address] : [])
    groups = existing ? [{ group_id: "sg-fund", ip_permissions: [] }] : []
    @ec2.stub_responses(:describe_security_groups, security_groups: groups)
  end

  def create_ckyc_host(execute:, new_ip: false)
    @output = StringIO.new
    host = CkycHost.new(client: "acme", stack: "staging", region: "ap-south-1", execute:, new_ip:, out: @output, ec2: @ec2)
    host.define_singleton_method(:record) { |*| nil }
    host.create
  rescue CkycHost::Error => e
    @error = e
  end

  def aws_calls = @ec2.api_requests.pluck(:operation_name)
end
World(CkycHostLaunchWorld)

Before do
  @error = nil
end

Given("a fund's CKYC host already exists with a whitelisted Elastic IP") do
  stub_ckyc_ec2(existing: true)
end

Given("a fund has a whitelisted Elastic IP but no CKYC host") do
  stub_ckyc_ec2(existing: true)
  launched = false
  app = { instance_id: "i-app", vpc_id: "vpc-1", subnet_id: "subnet-1", key_name: "key",
          security_groups: [{ group_id: CkycHostLaunchWorld::WEB_SG, group_name: "web-sg-test" }] }
  shared = { instance_id: "i-shared", iam_instance_profile: { arn: "arn:aws:iam::1:instance-profile/ckyc" } }
  host = { instance_id: "i-new", private_ip_address: "10.0.1.9", instance_type: "t3.small", image_id: "ami-ubuntu",
           state: { name: "running" } }
  @ec2.stub_responses(:run_instances, lambda { |_context|
    launched = true
    { instances: [{ instance_id: "i-new" }] }
  })
  @ec2.stub_responses(:describe_instances, lambda { |context|
    named = context.params[:filters]&.find { |f| f[:name] == "tag:Name" }&.dig(:values)&.first
    found = case named
            when "AppServer" then [app]
            when "CkycHost" then [shared]
            else launched ? [host] : []
            end
    { reservations: [{ instances: found }] }
  })
end

Given("no Elastic IP is tagged for the fund") do
  stub_ckyc_ec2(existing: false)
end

When("I create the fund's CKYC host") do
  ssm_config = Aws.config[:ssm]
  Aws.config[:ssm] = { stub_responses: { get_parameter: { parameter: { value: "ami-ubuntu" } } } }
  create_ckyc_host(execute: true)
ensure
  Aws.config[:ssm] = ssm_config
end

Then("a t3.small is launched with a single 10 GB encrypted disk") do
  expect(@error).to be_nil
  launch = @ec2.api_requests.find { |r| r[:operation_name] == :run_instances }[:params]
  expect(launch[:instance_type]).to eq("t3.small")
  expect(launch[:block_device_mappings]).to eq(
    [{ device_name: "/dev/sda1", ebs: { volume_size: 10, volume_type: "gp3", encrypted: true } }]
  )
end

When("I dry run creating the fund's CKYC host") do
  create_ckyc_host(execute: false)
end

When("I dry run creating the fund's CKYC host with a new IP allowed") do
  allow_ssm = Aws.config[:ssm]
  Aws.config[:ssm] = { stub_responses: { get_parameter: { parameter: { value: "ami-ubuntu" } } } }
  create_ckyc_host(execute: false, new_ip: true)
ensure
  Aws.config[:ssm] = allow_ssm
end

Then("the existing Elastic IP is reused") do
  expect(@error).to be_nil
  expect(@output.string).to include("elastic ip 203.0.113.7 exists and is reused")
end

Then("no Elastic IP is allocated and no instance is launched") do
  expect(aws_calls).not_to include(:allocate_address, :run_instances)
end

Then("port 8888 is opened on its security group to the app servers only") do
  rules = @ec2.api_requests.select { |r| r[:operation_name] == :authorize_security_group_ingress }.pluck(:params)
  expect(rules.size).to eq(1)
  permission = rules.first[:ip_permissions].first
  expect(rules.first[:group_id]).to eq("sg-fund")
  expect([permission[:from_port], permission[:to_port]]).to eq([8888, 8888])
  expect(permission[:user_id_group_pairs].pluck(:group_id)).to eq(["sg-web"])
  expect(permission[:ip_ranges]).to be_blank
end

Then("nothing is changed in AWS") do
  expect(aws_calls.reject { |operation| operation.to_s.start_with?("describe_") }).to be_empty
end

Then("the run stops because the IP would need whitelisting") do
  expect(@error&.message).to include("would allocate a new one that CERSAI has not whitelisted", "NEW_IP=1")
end

Then("the run would allocate a new Elastic IP") do
  expect(@error).to be_nil
  expect(@output.string).to include("elastic ip ckyc-acme-staging-eip")
  expect(aws_calls).not_to include(:allocate_address)
end

When("I read the first-boot script for a new CKYC host") do
  @user_data = CkycHost.user_data
end

Then("it installs tinyproxy and nothing for Digio") do
  expect(@user_data).to include("bash /usr/local/sbin/ckyc-tinyproxy-setup ||", "FilterDefaultDeny Yes", "ConnectPort 443")
  expect(@user_data).not_to match(/docker|digiotech|mkfs/)
end

Then("it adds a 1 GB swap file before installing tinyproxy") do
  swap = @user_data.index("bash /usr/local/sbin/ckyc-swap-setup ||")
  expect(swap).to be < @user_data.index("bash /usr/local/sbin/ckyc-tinyproxy-setup ||")
  expect(@user_data).to include("fallocate -l 1G", "/swapfile none swap sw 0 0")
end

Then("it is a valid shell script") do
  _out, err, status = Open3.capture3("bash", "-n", stdin_data: @user_data)
  expect(status.success?).to be(true), err
  expect(@user_data.bytesize).to be < 16_384
end
