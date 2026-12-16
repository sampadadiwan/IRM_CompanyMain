# One fund's own CKYC host on a stack: an EC2 instance with Docker and tinyproxy, a security group and an Elastic IP
# that CERSAI whitelists (docs/operations/ckyc_1_3_setup.md, "The fund's own host"). Made here, not in Pulumi: every
# piece is tagged Client=<client>, Stack=<stack>, Role=ckyc-host, and that is how later runs find it again. Running
# create twice reuses what exists, and a new Elastic IP is allocated only with new_ip: true.
#
# The network, SSH key pair and web-sg come from the stack's app server; the instance role (SSM under
# /ckyc/<stack>/, backups, metrics) is the one Pulumi made for the stack's shared CKYC host. What was made is
# written to config/ckyc/<client>/hosts.yml.
#
# Nothing changes unless execute: true.
require "aws-sdk-ec2"
require "aws-sdk-ssm"
require "base64"
require "fileutils"
require "yaml"

class CkycHost
  ROLE = "ckyc-host".freeze
  SERVICE_PORTS = (1431..1499)
  PROXY_PORT = 8888
  UI_PORT_OFFSET = 2800
  ROOT_VOLUME_GB = 30
  # One fund: its Postgres, keystore and logs (documents go to S3). Grows online; never shrinks
  DATA_VOLUME_GB = 20
  UBUNTU_AMI = "/aws/service/canonical/ubuntu/server/24.04/stable/current/amd64/hvm/ebs-gp3/ami-id".freeze
  USER_DATA = File.expand_path("../../../config/ckyc/host_setup.sh", __dir__)
  TINYPROXY_SETUP = File.expand_path("../../../config/ckyc/tinyproxy_setup.sh", __dir__)
  TEMP_RULE = "TEMP admin access".freeze

  class Error < StandardError; end

  attr_reader :client, :stack, :region

  # tinyproxy goes first, so a failed Docker pull can't leave the host without it
  def self.user_data
    <<~SH + File.read(USER_DATA)
      #!/bin/bash
      cat > /usr/local/sbin/ckyc-tinyproxy-setup <<'CKYC_TINYPROXY_SETUP'
      #{File.read(TINYPROXY_SETUP)}CKYC_TINYPROXY_SETUP
      bash /usr/local/sbin/ckyc-tinyproxy-setup || echo 'tinyproxy setup failed: run config/ckyc/tinyproxy_setup.sh on this host'
    SH
  end

  def initialize(client:, stack:, region:, execute: false, new_ip: false, app_server: "AppServer", out: $stdout,
                 ec2: nil)
    raise Error, "CLIENT must be the fund's code: lowercase letters, digits and _" unless client.to_s.match?(/\A[a-z][a-z0-9_]*\z/)
    raise Error, "CKYC is India only: AWS_REGION must start with ap-south" unless region.to_s.start_with?("ap-south")

    @client = client
    @stack = stack
    @region = region
    @execute = execute
    @new_ip = new_ip
    @app_server = app_server
    @out = out
    @ec2 = ec2 || Aws::EC2::Client.new(region:)
  end

  def name = "ckyc-#{client.tr('_', '-')}-#{stack}"

  def hosts_file = File.expand_path("../../../config/ckyc/#{client}/hosts.yml", __dir__)

  # The instance, its security group and Elastic IP; each made only if missing
  def create(instance_type: "t3.medium", data_gb: DATA_VOLUME_GB)
    say "#{@execute ? 'Creating' : 'Dry run for'} #{name} in #{region}"
    check_whitelisted_ip
    net = network
    say "  network from #{@app_server} #{net[:app_id]}: vpc #{net[:vpc]}, subnet #{net[:subnet]}, key #{net[:key]}, web-sg #{net[:web_sg]}"
    say "  instance role #{net[:profile]} (from the stack's CkycHost)"

    sg = security_group
    sg ? allow_proxy(sg, net) : sg = create_security_group(net)
    instance = instance_record || launch(net, sg, instance_type, Integer(data_gb))
    eip = elastic_ip || allocate_eip
    associate(eip, instance)
    return say("Dry run: nothing created. Run again with EXECUTE=1.") unless @execute

    instance = instance_record
    eip = elastic_ip
    record(instance, eip, sg)
    say ""
    say "#{name} is up: #{instance.instance_id}, private #{instance.private_ip_address}, public (Elastic IP) #{eip.public_ip}"
    say "Written to #{hosts_file.delete_prefix("#{Dir.pwd}/")}"
    say "For the app servers: CKYC_EGRESS_PROXY=http://#{instance.private_ip_address}:#{PROXY_PORT}"
  end

  # The admin UI (PORT+2800) and the API it calls from the browser (PORT), from one IP, until admin_close
  def admin_open(port:, ip:)
    port = Integer(port)
    raise Error, "PORT must be a service port, #{SERVICE_PORTS.first}-#{SERVICE_PORTS.last}" unless SERVICE_PORTS.cover?(port)
    raise Error, "IP must be one IPv4 address" unless ip.to_s.match?(/\A\d{1,3}(\.\d{1,3}){3}\z/)

    sg = security_group or raise Error, "No security group for #{name}: run ckyc:host:create first"
    note = "#{TEMP_RULE} #{Time.now.utc.strftime('%F %H:%M')}Z - close with ckyc:host:admin_close"
    [port, port + UI_PORT_OFFSET].each do |p|
      say "#{@execute ? 'Opening' : 'Would open'} #{p}/tcp on #{sg.group_id} to #{ip}/32"
      next unless @execute

      @ec2.authorize_security_group_ingress(group_id: sg.group_id, ip_permissions: [
                                              { ip_protocol: "tcp", from_port: p, to_port: p, ip_ranges: [{ cidr_ip: "#{ip}/32", description: note }] }
                                            ])
    rescue Aws::EC2::Errors::InvalidPermissionDuplicate
      say "  already open"
    end
    eip = elastic_ip
    say "Admin UI: http://#{eip&.public_ip || '<elastic ip>'}:#{port + UI_PORT_OFFSET}/digi-ckyc/" if @execute
  end

  # Every rule open to an address range goes; the rules from web-sg (the Rails servers) stay
  def admin_close
    sg = security_group or raise Error, "No security group for #{name}"
    open = sg.ip_permissions.select { |perm| perm.ip_ranges.any? }
    return say("#{sg.group_id}: nothing open to the internet") if open.empty?

    open.each do |perm|
      say "#{@execute ? 'Closing' : 'Would close'} #{perm.from_port}/tcp from #{perm.ip_ranges.map(&:cidr_ip).join(', ')}"
    end
    return say("Dry run: nothing closed. Run again with EXECUTE=1.") unless @execute

    @ec2.revoke_security_group_ingress(group_id: sg.group_id, ip_permissions: open.map do |perm|
      { ip_protocol: perm.ip_protocol, from_port: perm.from_port, to_port: perm.to_port,
        ip_ranges: perm.ip_ranges.map { |r| { cidr_ip: r.cidr_ip } } }
    end)
    say "Closed. #{sg.group_id} now allows only web-sg."
  end

  def show
    instance = instance_record
    eip = elastic_ip
    sg = security_group
    say "#{name} (#{region})"
    say "  instance: #{instance ? "#{instance.instance_id} #{instance.state.name} #{instance.instance_type}, private #{instance.private_ip_address}" : 'none'}"
    attached = eip&.instance_id ? "" : ", NOT attached"
    say "  elastic ip: #{eip ? "#{eip.public_ip} (#{eip.allocation_id})#{attached}" : 'none'}"
    return say("  security group: none") unless sg

    say "  security group: #{sg.group_id}"
    sg.ip_permissions.each do |perm|
      sources = perm.user_id_group_pairs.map(&:group_id) + perm.ip_ranges.map { |r| "#{r.cidr_ip} (#{r.description})" }
      say "    #{perm.from_port}-#{perm.to_port}/tcp from #{sources.join(', ')}"
    end
  end

  private

  def say(line) = @out.puts(line)

  # CERSAI whitelists the address, so a mistyped CLIENT or a lost tag must stop here, before anything is made
  def check_whitelisted_ip
    eip = elastic_ip
    return say("  elastic ip #{eip.public_ip} exists and is reused: nothing to re-whitelist") if eip
    return if @new_ip

    others = @ec2.describe_addresses(filters: [{ name: "tag:Role", values: [ROLE] }]).addresses.map do |address|
      tag = address.tags.to_h { |t| [t.key, t.value] }
      "  #{address.public_ip}  CLIENT=#{tag['Client']}  stack #{tag['Stack']}"
    end
    raise Error, [
      "No Elastic IP is tagged for CLIENT=#{client} on #{stack}, so this would allocate a new one that CERSAI has not whitelisted.",
      (others.any? ? "CKYC Elastic IPs that already exist in #{region}:" : "There are no CKYC Elastic IPs in #{region}."),
      *others,
      "If the fund already has one, check CLIENT (or the address's Client, Stack and Role tags). If it really needs a new IP, run again with NEW_IP=1."
    ].join("\n")
  end

  def proxy_rule(net)
    { ip_protocol: "tcp", from_port: PROXY_PORT, to_port: PROXY_PORT,
      user_id_group_pairs: [{ group_id: net[:web_sg], description: "tinyproxy to CERSAI from the Rails servers (web-sg)" }] }
  end

  def allow_proxy(sg, net)
    open = sg.ip_permissions.any? do |perm|
      perm.from_port == PROXY_PORT && perm.to_port == PROXY_PORT && perm.user_id_group_pairs.any? { |p| p.group_id == net[:web_sg] }
    end
    return if open

    say "  open #{PROXY_PORT}/tcp (tinyproxy) on #{sg.group_id} to web-sg #{net[:web_sg]}"
    @ec2.authorize_security_group_ingress(group_id: sg.group_id, ip_permissions: [proxy_rule(net)]) if @execute
  end

  def tags(extra = {})
    { "Name" => name, "Client" => client, "Stack" => stack, "Role" => ROLE }.merge(extra).map { |k, v| { key: k, value: v } }
  end

  def tag_filters
    [{ name: "tag:Client", values: [client] }, { name: "tag:Stack", values: [stack] }, { name: "tag:Role", values: [ROLE] }]
  end

  def network
    app = instances_named(@app_server).first or raise Error, "No running or stopped instance tagged Name=#{@app_server}"
    web_sg = app.security_groups.find { |g| g.group_name.start_with?("web-sg-") } or raise Error, "#{@app_server} has no web-sg"
    shared = instances_named("CkycHost").first or raise Error, "No CkycHost on this stack to take the instance role from"
    profile = shared.iam_instance_profile&.arn.to_s.split("/").last or raise Error, "CkycHost #{shared.instance_id} has no instance role"
    { app_id: app.instance_id, vpc: app.vpc_id, subnet: app.subnet_id, key: app.key_name, web_sg: web_sg.group_id, profile: }
  end

  def instances_named(tag_name)
    @ec2.describe_instances(filters: [{ name: "tag:Name", values: [tag_name] },
                                      { name: "instance-state-name", values: %w[pending running stopping stopped] }])
        .reservations.flat_map(&:instances)
  end

  def security_group = @ec2.describe_security_groups(filters: tag_filters).security_groups.first

  def instance_record
    @ec2.describe_instances(filters: tag_filters + [{ name: "instance-state-name", values: %w[pending running stopping stopped] }])
        .reservations.flat_map(&:instances).first
  end

  def elastic_ip = @ec2.describe_addresses(filters: tag_filters).addresses.first

  def create_security_group(net)
    say "  security group #{name}-sg: #{SERVICE_PORTS.first}-#{SERVICE_PORTS.last}, #{PROXY_PORT} and 22 from web-sg #{net[:web_sg]} only"
    return Struct.new(:group_id).new("<new security group>") unless @execute

    id = @ec2.create_security_group(group_name: "#{name}-sg", vpc_id: net[:vpc],
                                    description: "CKYC for #{client}: service APIs and SSH from the Rails servers (web-sg) only",
                                    tag_specifications: [{ resource_type: "security-group", tags: tags("Name" => "#{name}-sg") }]).group_id
    @ec2.authorize_security_group_ingress(group_id: id, ip_permissions: [
                                            { ip_protocol: "tcp", from_port: SERVICE_PORTS.first, to_port: SERVICE_PORTS.last,
                                              user_id_group_pairs: [{ group_id: net[:web_sg], description: "CKYC service APIs from the Rails servers (web-sg)" }] },
                                            { ip_protocol: "tcp", from_port: 22, to_port: 22,
                                              user_id_group_pairs: [{ group_id: net[:web_sg], description: "SSH from the app servers (web-sg)" }] },
                                            proxy_rule(net)
                                          ])
    security_group
  end

  def launch(net, sg, instance_type, data_gb)
    ami = Aws::SSM::Client.new(region:).get_parameter(name: UBUNTU_AMI).parameter.value
    say "  instance #{name}: #{instance_type}, Ubuntu 24.04 #{ami}, #{ROOT_VOLUME_GB} GB root + #{data_gb} GB data " \
        "(encrypted, data kept if the instance is terminated), tinyproxy, Docker and Digio's images on first boot"
    return Struct.new(:instance_id).new("<new instance>") unless @execute

    id = @ec2.run_instances(
      image_id: ami, instance_type:, min_count: 1, max_count: 1, key_name: net[:key],
      subnet_id: net[:subnet], security_group_ids: [sg.group_id], iam_instance_profile: { name: net[:profile] },
      user_data: Base64.strict_encode64(self.class.user_data),
      metadata_options: { http_tokens: "required" },
      block_device_mappings: [
        { device_name: "/dev/sda1", ebs: { volume_size: ROOT_VOLUME_GB, volume_type: "gp3", encrypted: true } },
        { device_name: "/dev/sdf", ebs: { volume_size: data_gb, volume_type: "gp3", encrypted: true, delete_on_termination: false } }
      ],
      tag_specifications: [{ resource_type: "instance", tags: tags }, { resource_type: "volume", tags: tags }]
    ).instances.first.instance_id
    say "  launched #{id}; waiting for it to run"
    @ec2.wait_until(:instance_running, instance_ids: [id])
    instance_record
  end

  def allocate_eip
    say "  elastic ip #{name}-eip, tagged Client=#{client} and DoNotRelease"
    return nil unless @execute

    @ec2.allocate_address(domain: "vpc", tag_specifications: [{
                            resource_type: "elastic-ip",
                            tags: tags("Name" => "#{name}-eip",
                                       "DoNotRelease" => "CERSAI whitelists this IP for #{client}: releasing it means the fund re-whitelists a new one")
                          }])
    elastic_ip
  end

  def associate(eip, instance)
    return if eip&.instance_id && eip.instance_id == instance.instance_id

    say "  attach the elastic ip to the instance"
    @ec2.associate_address(allocation_id: eip.allocation_id, instance_id: instance.instance_id) if @execute
  end

  def record(instance, eip, sg)
    hosts = File.exist?(hosts_file) ? YAML.safe_load_file(hosts_file) || {} : {}
    hosts[stack] = {
      "region" => region, "instance_id" => instance.instance_id, "instance_type" => instance.instance_type,
      "ami" => instance.image_id, "private_ip" => instance.private_ip_address, "public_ip" => eip.public_ip,
      "eip_allocation_id" => eip.allocation_id, "security_group_id" => sg.group_id,
      "created_on" => hosts.dig(stack, "created_on") || Time.now.utc.strftime("%F")
    }
    FileUtils.mkdir_p(File.dirname(hosts_file))
    File.write(hosts_file, "# Written by bin/rails ckyc:host:create; see README.md\n#{hosts.to_yaml.delete_prefix("---\n")}")
  end
end
