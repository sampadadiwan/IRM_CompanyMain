Given('the CKYC proxy check is set up') do
  @proxy_env_before = [ENV.fetch("CKYC_EGRESS_PROXY", nil)]
  ENV["CKYC_EGRESS_PROXY"] = "http://10.9.9.9:8888"
  allow(Rails).to receive(:cache).and_return(ActiveSupport::Cache::MemoryStore.new)
  @cersai_probe = instance_double(Net::HTTP)
  allow(@cersai_probe).to receive(:start)
  allow(Ckyc::Cersai::Transport).to receive(:http_for).and_return(@cersai_probe)
  ActionMailer::Base.deliveries.clear
end

After do
  ENV["CKYC_EGRESS_PROXY"] = @proxy_env_before.first if @proxy_env_before
end

Given('no CKYC proxy is configured') do
  ENV.delete("CKYC_EGRESS_PROXY")
end

Given("CERSAI can't be reached through the CKYC proxy") do
  allow(@cersai_probe).to receive(:start).and_raise(Errno::ECONNREFUSED)
end

When('CERSAI can be reached through the CKYC proxy') do
  allow(@cersai_probe).to receive(:start).and_return(nil)
end

When('the CKYC proxy check runs {int} times') do |times|
  times.times { CkycProxyCheckJob.perform_now }
end

Then('no connection to CERSAI was tried') do
  expect(Ckyc::Cersai::Transport).not_to have_received(:http_for)
end
