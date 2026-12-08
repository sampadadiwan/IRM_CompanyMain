# lib/tasks/aws_finops_dump.rake
#
# Read-only RAW data dump of an env's AWS account, for FinOps analysis over time.
# Complements aws:cost_audit (which produces a finished report): this task keeps
# the raw JSON — Cost Explorer breakdowns, commitments, recommendations and a
# per-region resource inventory with 14d CPU — so runs can be diffed month to month.
#
#   bundle exec rake "aws:finops_dump[production.in]"     # quote for zsh brackets
#   bundle exec rake "aws:finops_dump[production.us]"
#   MONTHS=6 REGIONS=ap-south-1 bundle exec rake "aws:finops_dump[production.in]"   # default regions: ap-south-1, ap-south-2, us-east-1
#   OUTPUT_DIR=/data/finops bundle exec rake "aws:finops_dump[production.in]"
#
# Output: tmp/finops_dumps/<env_name>/<account>/<UTC timestamp>/ (+ a `latest` symlink),
# with errors.log listing any call the env's keys were not allowed to make.
#
# Cron (1st of each month, 06:00):
#   0 6 1 * * cd /path/to/IRM && bundle exec rake "aws:finops_dump[production.in]" >> log/finops_dump.log 2>&1
#
# SAFETY: strictly read-only — the script only issues describe/list/get calls.
# Cost Explorer calls cost $0.01 each (~30 per run).
#
# Credentials: aws:environment (aws.rake) loads .env.<env_name> + that env's
# encrypted credentials and exports them into ENV, which the script's `aws` CLI
# subprocess inherits. Secrets are never printed or written to disk.

require "English"

DEFAULT_FINOPS_REGIONS = %w[ap-south-1 ap-south-2 us-east-1].freeze

namespace :aws do
  desc "Read-only raw FinOps data dump of an env's AWS account (ENV: MONTHS, REGIONS, OUTPUT_DIR)"
  # rubocop:disable Rails/RakeEnvironment -- same as aws:cost_audit: `: :environment` inside
  # `namespace :aws` resolves to aws:environment, which we invoke explicitly with the env_name.
  # No full Rails boot is needed — the work happens in the shell script.
  task :finops_dump, [:env_name] do |_t, args|
    env_name = args[:env_name].presence or abort 'Usage: bundle exec rake "aws:finops_dump[production.in]"'

    Rake::Task["aws:environment"].reenable
    Rake::Task["aws:environment"].invoke(env_name)

    script  = Rails.root.join("lib/tasks/aws_finops_dump.sh").to_s
    out_dir = ENV.fetch("OUTPUT_DIR", Rails.root.join("tmp/finops_dumps", env_name).to_s)

    cmd = [script, "-o", out_dir]
    cmd += ["-m", Integer(ENV["MONTHS"]).to_s] if ENV["MONTHS"].present?
    # Same comma-separated REGIONS convention as aws:cost_audit; the script wants spaces.
    # Default = the regions we deploy to (Pulumi stacks): India primary + DR, and US.
    # Scanning every enabled region (e.g. eu-north-1) only adds noise and time.
    regions = ENV.fetch("REGIONS", DEFAULT_FINOPS_REGIONS.join(",")).split(",").map(&:strip)
    cmd += ["-r", regions.join(" ")]

    # Array form: no shell, so nothing in ENV/args is interpolated into a command line.
    ok = system({ "FINOPS_ENV_NAME" => env_name }, *cmd)
    abort "aws:finops_dump failed (exit #{$CHILD_STATUS.exitstatus})" unless ok
  end
  # rubocop:enable Rails/RakeEnvironment
end
