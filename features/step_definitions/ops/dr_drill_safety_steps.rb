# frozen_string_literal: true

# Steps for features/ops/dr_drill_safety.feature. Nothing here reaches AWS or a server: the backup
# script runs in a temporary folder with every system path moved there and system commands stubbed.
require "open3"

Given("ALLOW_LIVE_STACK is {string}") do |stack|
  @dr_override = stack
end

When("a {string} of {string} is checked with home region {string}, DNS {string} and load balancer {string}") do |kind, stack, home, dns, alb|
  # "none" = looked and there is none; "unknown" = the lookup failed
  read = ->(value) { { "none" => nil, "unknown" => :unknown }.fetch(value, value) }
  @dr_live = Dr::LiveStack.check(stack_name: stack, region: stack.split("-", 2).last, home_region: home, dns_target: read.call(dns),
                                 stack_alb: read.call(alb), drill: kind == "drill", override: @dr_override)
end

Then("the live stack check allows it") do
  expect(@dr_live.allowed).to be(true), @dr_live.message
end

Then("the live stack check refuses it mentioning {string}") do |text|
  expect(@dr_live.allowed).to be(false)
  expect(@dr_live.message).to include(text)
end

Given("a DB host with another run's staging files") do
  @db_host = Pathname(Dir.mktmpdir("dr_db_host"))
  %w[bin tmp/xb_999 mysql].each { |dir| @db_host.join(dir).mkpath }
  @db_host.join("tmp/xb_999/ibdata1").write("restoring")
  @db_host.join("mysql/ibdata1").write("live")

  # Stubs: sudo just runs the command; mysqld reports the fake data directory; aws always fails
  stubs = { "sudo" => 'exec "$@"', "mysqld" => "echo \"datadir #{@db_host}/mysql\"", "systemctl" => "exit 0", "aws" => "exit 1" }
  stubs.each { |name, body| @db_host.join("bin", name).tap { |f| f.write("#!/bin/bash\n#{body}\n") }.chmod(0o755) }

  # The real script with its placeholders filled and every system path moved into the folder
  script = Rails.root.join("lib/tasks/db_backup_xtra.sh").read
  script = script.gsub(/='__AWS_(ACCESS|SECRET)\w+__'/, "=''").gsub(/='__[A-Z_]+__'/, "='test'")
  { "/tmp/xb_" => "tmp/xb_", "/etc/db_backup" => "etc_db_backup", "/var/lock/" => "", "/var/lib/xtrabackup" => "lsn" }
    .each { |from, to| script = script.gsub(from, "#{@db_host}/#{to}") }
  @db_host.join("run.sh").write(script.gsub("flock -w 300", "flock -w 1"))
end

Given("the DB host is armed") do
  @db_host.join("etc_db_backup_enabled").write("")
end

Given("another run holds the backup lock") do
  @db_lock = File.open(@db_host.join("db_backup_xtra_writer.lock"), File::RDWR | File::CREAT)
  @db_lock.flock(File::LOCK_EX)
end

When("the backup script runs {string}") do |command|
  env = { "PATH" => "#{@db_host}/bin:#{ENV.fetch('PATH')}", "MYSQL_TMPDIR" => "#{@db_host}/tmp" }
  @db_out, @db_status = Open3.capture2e(env, "bash", @db_host.join("run.sh").to_s, command)
end

Then("the backup script exits {int} saying {string}") do |code, text|
  expect(@db_status.exitstatus).to eq(code), @db_out
  expect(@db_out).to include(text)
end

Then("the other run's staging files are still there") do
  expect(@db_host.join("tmp/xb_999/ibdata1")).to exist
end

Then("the other run's staging files are gone") do
  expect(@db_host.join("tmp/xb_999")).not_to exist
end

Then("the DB host's database files are still there") do
  expect(@db_host.join("mysql/ibdata1")).to exist
end

When("a restore runs with DR_DRILL {string} and DR_DRILL_STACK {string}") do |flag, mark|
  @dr_never_arm = Dr::BackupSchedule.never_arm?({ "DR_DRILL" => flag, "DR_DRILL_STACK" => mark })
end

Then("the restore leaves backups off: {string}") do |off|
  expect(@dr_never_arm).to be(off == "yes")
end

Given("a drill log:") do |text|
  @dr_safety_log = text
end

Then("the last passed {string} {string} drill was {string}") do |stack, variant, time|
  expect(Dr::DrillLog.last_passed(@dr_safety_log, stack: stack, variant: variant)).to eq(Time.zone.parse(time))
end

Then("there is no passed {string} {string} drill") do |stack, variant|
  expect(Dr::DrillLog.last_passed(@dr_safety_log, stack: stack, variant: variant)).to be_nil
end

After do
  @db_lock&.close
  @db_host&.rmtree
end
