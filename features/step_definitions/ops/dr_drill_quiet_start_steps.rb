# frozen_string_literal: true

# Steps for features/ops/dr_drill_quiet_start.feature. The real server scripts run in bash, with
# their system paths pointed at a temporary folder and the system commands replaced.

Given("a new drill server where the hold is {string} and {string} had already started") do |hold, started|
  @quiet_box = Pathname(Dir.mktmpdir("drill_quiet"))
  %w[cron puma_IRM_production sidekiq_IRM_production].each do |unit|
    dir = @quiet_box.join("run/systemd/system/#{unit}.service.d").tap(&:mkpath)
    dir.join("50-irm-drill.conf").write("[Unit]\n")
  end
  @quiet_box.join("run/irm_drill").mkpath
  @quiet_box.join("run/irm_drill/hold").write("1") if hold == "present"
  @quiet_box.join("etc").mkpath
  @quiet_box.join("etc/db_backup_enabled").write("")
  bin = @quiet_box.join("bin").tap(&:mkpath)
  {
    "sudo" => 'exec "$@"',
    "crontab" => "cat #{@quiet_box}/crontab 2>/dev/null",
    # `show` answers with a start time only for the service that had started
    "systemctl" => %(if [ "$1" = show ]; then [ "${@: -1}" = "#{started}.service" ] && echo 81234 || echo 0; else echo "$@" >> #{@quiet_box}/systemctl.log; fi)
  }.each { |name, body| bin.join(name).tap { |file| file.write("#!/bin/bash\n#{body}\n") }.chmod(0o755) }
  @quiet_run = lambda do |script|
    local = script.gsub("/run/", "#{@quiet_box}/run/").gsub("/etc/", "#{@quiet_box}/etc/")
    Open3.capture2e({ "PATH" => "#{bin}:#{ENV.fetch('PATH')}" }, "bash", "-c", local).first
  end
end

Then("the quiet check says {string}") do |text|
  expect(@quiet_run.call(Dr::QuietStart::CHECK).gsub(".service", "").strip).to eq(text)
end

Given("its scheduled jobs are {string}") { |line| @quiet_box.join("crontab").write("#{line}\n") }

When("the database server is released") { @quiet_out = @quiet_run.call(Dr::QuietStart::RELEASE_DB) }

Then("the release says {string}") { |text| expect(@quiet_out.strip).to eq(text) }

Then("its scheduler was started, with backups disarmed") do
  expect(@quiet_box.join("systemctl.log").read).to include("start cron")
  expect(@quiet_box.join("run/irm_drill/hold")).not_to exist
  expect(@quiet_box.join("etc/db_backup_enabled")).not_to exist
end

Then("its scheduler was not started") do
  expect(@quiet_box.join("systemctl.log")).not_to exist
  expect(@quiet_box.join("run/irm_drill/hold")).to exist
end

Given("the newest documents in the restored database are {string}") do |kinds|
  @quiet_docs = kinds.split(", ").without("none").each_with_index.map do |kind, i|
    [9 - i, { id: kind, storage: "store", metadata: { size: 40, filename: "secret.pdf" } }.to_json]
  end
end

Then("the document check is {string} mentioning {string}") do |status, text|
  grade = Dr::DocumentDownload.grade(@quiet_docs) do |data|
    raise IOError, "gone" if %w[missing denied].include?(data["id"])

    "x" * (data["id"] == "short" ? 10 : 40)
  end
  expect([grade.status.to_s, grade.detail]).to match([status, a_string_including(text)])
  expect(grade.detail).not_to include("secret.pdf")
end

After { @quiet_box&.rmtree }
