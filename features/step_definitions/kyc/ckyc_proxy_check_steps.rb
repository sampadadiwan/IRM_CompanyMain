Given('the CKYC server check is set up') do
  allow(Rails).to receive(:cache).and_return(ActiveSupport::Cache::MemoryStore.new)
  @servers_down = []
  @servers_checked = Hash.new(0)
  down = @servers_down
  checked = @servers_checked
  allow(Ckyc::Cersai::Transport).to receive(:http_for) do |_url, server_ip|
    checked[server_ip] += 1
    probe = instance_double(Net::HTTP)
    if down.include?(server_ip)
      allow(probe).to receive(:start).and_raise(Errno::ECONNREFUSED)
    else
      allow(probe).to receive(:start)
    end
    probe
  end
  ActionMailer::Base.deliveries.clear
end

Given("CERSAI can't be reached through server {string}") do |ip|
  @servers_down.push(ip)
end

When('CERSAI can be reached through server {string}') do |ip|
  @servers_down.delete(ip)
end

When('the CKYC server check runs {int} times') do |times|
  times.times { CkycProxyCheckJob.perform_now }
end

Then('server {string} was checked {int} time(s)') do |ip, times|
  expect(@servers_checked[ip]).to eq(times)
end

Then('the {string} email says {string}') do |subject, text|
  expect(ops_emails(subject).sole.body.encoded).to include(text)
end
