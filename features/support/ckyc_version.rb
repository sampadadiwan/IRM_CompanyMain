Around("@ckyc-v2") do |_scenario, block|
  previous = ENV.fetch("CKYC_VERSION", nil)
  ENV["CKYC_VERSION"] = "2"
  block.call
ensure
  ENV["CKYC_VERSION"] = previous
end

Before do
  @ckyc_version_before = ENV.fetch("CKYC_VERSION", nil)
  @aws_region_before = ENV.fetch("AWS_REGION", nil)
  @digio_live_url_before = ENV.fetch("DIGIO_BASE_URL_PROD", nil)
end

After do
  ENV["CKYC_VERSION"] = @ckyc_version_before
  ENV["AWS_REGION"] = @aws_region_before
  ENV["DIGIO_BASE_URL_PROD"] = @digio_live_url_before
end
