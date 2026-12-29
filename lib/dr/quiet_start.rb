# frozen_string_literal: true

module Dr
  # A drill's servers are copies of live ones. IRM-Infra's drill_quiet.py holds back their app,
  # background jobs and scheduler from the first second of boot; this proves it worked and lets each
  # server go once it is safe. Drills only: a real recovery has no hold and runs none of this.
  module QuietStart
    HOLD = "/run/irm_drill/hold"
    CONDITIONS = "/run/systemd/system/*.service.d/50-irm-drill.conf"

    # Prints QUIET only when the hold is in place and none of the held services has started since
    # boot (systemd's own record: a start time of 0), else what is wrong.
    CHECK = <<~BASH.freeze
      [ -f #{HOLD} ] || { echo "no hold on this server"; exit 0; }
      held=$(ls #{CONDITIONS} 2>/dev/null) || { echo "no service is held"; exit 0; }
      ran=""
      for file in $held; do
        unit=$(basename "$(dirname "$file")" .d)
        [ "$(systemctl show -p ActiveEnterTimestampMonotonic --value "$unit")" = "0" ] || ran="$ran $unit"
      done
      if [ -n "$ran" ]; then echo "already started:$ran"; else echo "QUIET $(echo $held | wc -w)"; fi
    BASH

    # App servers: nothing starts yet. The deploy that follows starts the app with the drill's own
    # settings. Their scheduler stays off for the whole drill.
    RELEASE_APP = "sudo rm -f #{HOLD} && echo RELEASED".freeze

    # Database servers need their scheduler: its boot entries start Redis and search. Never with an
    # old backup job still present, or armed: both would write into the live backup bucket.
    RELEASE_DB = <<~BASH.freeze
      sudo rm -f #{BackupSchedule::ARMED_MARKER}
      if { crontab -l; sudo crontab -l -u root; } 2>/dev/null | grep -v '^ *#' | grep -qE 'backup_db|db_backup'; then
        echo "an old backup job is still there"
      else
        sudo rm -f #{HOLD} && sudo systemctl start cron && echo RELEASED
      fi
    BASH
  end
end
