# frozen_string_literal: true

# Steps for features/ops/metrics_exporter.feature

Given("an app server where the exporter is {string} and {string} when launched") do |before, launch|
  @exporter_box = Pathname(Dir.mktmpdir("metrics_exporter"))
  up = @exporter_box.join("up")
  up.write("") if before == "up"
  rvm = @exporter_box.join(".rvm/bin/rvm").tap { |file| file.dirname.mkpath }
  bin = @exporter_box.join("bin").tap(&:mkpath)
  {
    rvm => "echo \"$@\" >> #{@exporter_box}/launches\n#{"touch #{up}" if launch == 'comes up'}",
    bin.join("ss") => "[ -f #{up} ] && echo LISTEN; true",
    bin.join("sleep") => "/bin/sleep 0.02" # the wait for the port, shortened
  }.each { |file, body| file.tap { |f| f.write("#!/bin/bash\n#{body}\n") }.chmod(0o755) }
end

When("the exporter start command runs") do
  command = MetricsExporter.start_command(dir: @exporter_box, rails_env: "staging").gsub(MetricsExporter::LOG, "#{@exporter_box}/log")
  env = { "PATH" => "#{@exporter_box}/bin:#{ENV.fetch('PATH')}", "HOME" => @exporter_box.to_s }
  # In a shell whose own command line holds the whole text, as over SSH: what fooled the old check
  @exporter_out = Open3.capture2e(env, "bash", "-c", command).first
end

Then("it reports {string} and has launched the exporter {int} times") do |result, times|
  launches = @exporter_box.join("launches")
  expect(@exporter_out.strip).to eq(result)
  expect(launches.exist? ? launches.readlines.grep(/bundle exec prometheus_exporter -b/).size : 0).to eq(times)
end

After { @exporter_box&.rmtree }
