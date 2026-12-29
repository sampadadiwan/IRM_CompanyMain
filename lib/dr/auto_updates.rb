# frozen_string_literal: true

module Dr
  # Pauses Ubuntu's automatic updates on newly built servers while a recovery or drill runs.
  #
  # Why: a server built from a days-old image has missed its daily update, so it catches up at a
  # random moment in its first hour. On 2026-12-24 that updated libc6 mid-deploy, restarted SSH and
  # failed the drill (dr_drill_in_2026_12_24_0906). On a database server it could restart MySQL
  # during the restore.
  #
  # The timers are STOPPED, never disabled: a reboot brings them back even if resume never runs.
  module AutoUpdates
    TIMERS = "apt-daily.timer apt-daily-upgrade.timer"
    SERVICES = "apt-daily.service apt-daily-upgrade.service"
    # In /run, so a reboot clears it together with the pause it describes
    MARKER = "/run/irm_auto_updates_paused"
    # A recovery takes well under this; an older marker means resume never happened
    MAX_PAUSE_MINUTES = 180

    # Stops the timers, then lets an update that is already running finish (killing one could leave
    # packages half installed). A running one-shot service is "activating", not "active".
    PAUSE = <<~BASH.freeze
      sudo systemctl stop #{TIMERS} && sudo touch #{MARKER} || exit 1
      for _ in $(seq 60); do
        systemctl show -p ActiveState --value #{SERVICES} | grep -qE '^(active|activating|deactivating)$' || { echo PAUSED; exit 0; }
        sleep 5
      done
      echo STILL_UPDATING
    BASH

    RESUME = "sudo rm -f #{MARKER}; sudo systemctl start #{TIMERS} && systemctl is-active --quiet #{TIMERS} && echo RESUMED".freeze

    # Prints "on", or "paused <minutes since the pause>", or "off"
    STATE = <<~BASH.freeze
      if systemctl is-active --quiet apt-daily-upgrade.timer; then echo on
      elif [ -f #{MARKER} ]; then echo "paused $(( ($(date +%s) - $(stat -c %Y #{MARKER})) / 60 ))"
      else echo off; fi
    BASH

    Grade = Data.define(:status, :detail)

    module_function

    # The dr:verify verdict for one server, from what STATE printed there
    def grade(state)
      word, minutes = state.to_s.split
      return Grade.new(status: :ok, detail: "on") if word == "on"
      return Grade.new(status: :ok, detail: "paused for this recovery; turned back on when it ends") if word == "paused" && minutes.to_i <= MAX_PAUSE_MINUTES

      Grade.new(status: :warn, detail: "OFF - this server gets no security updates. Run: sudo systemctl start #{TIMERS}")
    end
  end
end
