# frozen_string_literal: true

require "json"
require "net/http"
require "yaml"

# Which AWS region this server runs in, and what config/regions.yml lists for it. DocumentStore and
# EmailService use it, so a server rebuilt in the recovery region uses that region's services with no
# setting changed. Loaded by config/application.rb, before the rest of the app.
module AppRegion
  # home: the live region. regions: { region => its entry }. server: where this server runs
  Site = Data.define(:home, :regions, :server) do
    # The region whose entry to use: this server's own once `ready`, until then the live one
    def pick(ready) = ready ? server : home
    def entry = regions.fetch(server)
  end

  class Unknown < StandardError; end

  CONFIG = File.expand_path("../config/regions.yml", __dir__)
  # The machine's maker, as Linux reports it: "Amazon EC2" on an AWS server
  VENDOR_FILE = "/sys/class/dmi/id/sys_vendor"
  # Written by cloud-init at every boot. /run is in memory, so a server built from another region's
  # image can never carry that region's answer
  REGION_FILE = "/run/cloud-init/instance-data.json"
  METADATA_HOST = "169.254.169.254"

  module_function

  # nil for anything that is not a staging or production server on AWS (a laptop, tests, CI): those
  # use .env. Raises when a server's region is unknown or not listed: the app must not start and
  # quietly use the wrong region's services.
  # Rails.env, never ENV["RAILS_ENV"]: Puma's service does not set that one, only Sidekiq's does.
  def site(env: ENV, rails_env: Rails.env.to_s, region: nil, config: YAML.safe_load_file(CONFIG))
    return unless %w[production staging].include?(rails_env)

    region ||= server_region or return
    name = "#{rails_env}.#{env['CURRENT_SITE'].to_s.downcase}"
    listed = config[name] or raise Unknown, "config/regions.yml has no entry for #{name}"
    raise Unknown, "This server is in #{region}, which config/regions.yml does not list for #{name}" unless listed["regions"].key?(region)

    Site.new(home: listed["home"], regions: listed["regions"], server: region)
  end

  # This server's AWS region; nil when it is not an AWS server
  def server_region(vendor_file: VENDOR_FILE, region_file: REGION_FILE)
    return unless File.exist?(vendor_file) && File.read(vendor_file).include?("Amazon EC2")

    region_from_file(region_file) || region_from_metadata ||
      raise(Unknown, "This AWS server's region could not be read from #{region_file} or from AWS, so the app " \
                     "cannot tell which region's services to use")
  end

  def region_from_file(path)
    region = JSON.parse(File.read(path)).dig("v1", "region").to_s
    region unless region.empty?
  rescue SystemCallError, JSON::ParserError
    nil
  end

  # AWS's own service on the server itself, asked only when the file cannot be read
  def region_from_metadata
    Net::HTTP.start(METADATA_HOST, 80, nil, open_timeout: 2, read_timeout: 2) do |http|
      token = http.send_request("PUT", "/latest/api/token", nil, "X-aws-ec2-metadata-token-ttl-seconds" => "60").body
      answer = http.get("/latest/meta-data/placement/region", "X-aws-ec2-metadata-token" => token)
      answer.body if answer.is_a?(Net::HTTPOK)
    end
  rescue SystemCallError, Timeout::Error, SocketError
    nil
  end
end
