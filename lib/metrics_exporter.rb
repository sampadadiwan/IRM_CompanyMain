# frozen_string_literal: true

# Starts prometheus_exporter on an app server. The app's Rails processes send their metrics to it on
# port 9394; while it is down every Rails command prints "Connection refused" twice a second.
#
# Plain Ruby, no Rails: Capistrano (config/deploy.rb) loads it.
module MetricsExporter
  PORT = 9394
  LOG = "/home/ubuntu/IRM/shared/log/prometheus_exporter.log"

  module_function

  # The shell command, safe to run at any time: it does nothing when the exporter is already up.
  # - Up means the port is listening. Searching process names finds this very command, whose text
  #   contains the name, so the exporter was never started (drill of 2026-12-24 10:53).
  # - Through RVM: `bundle` is not on the PATH of a deploy's SSH session.
  # - setsid and </dev/null: it must outlive that session.
  # Prints one word, and never fails the deploy: missing metrics are no reason to stop one.
  def start_command(dir:, rails_env:)
    listening = "ss -Hltn 'sport = :#{PORT}' | grep -q ."
    "if #{listening}; then echo ALREADY_UP; else " \
      "(cd #{dir} && RAILS_ENV=#{rails_env} setsid nohup ~/.rvm/bin/rvm default do " \
      "bundle exec prometheus_exporter -b 0.0.0.0 >> #{LOG} 2>&1 < /dev/null &) ; " \
      "for _ in $(seq 20); do #{listening} && break; sleep 0.5; done; " \
      "if #{listening}; then echo STARTED; else echo NOT_STARTED; fi; fi"
  end
end
