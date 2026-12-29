# frozen_string_literal: true

require "json"

module Dr
  # How old was the data a restore brought back, measured from the start of the recovery?
  #
  # Two times, both carried inside the backup itself:
  # - the backup's own finish time (xtrabackup_info);
  # - the heartbeat: ReplicationHealthJob saves the time into the live database every 5 minutes, in
  #   production only. It proves the DATA is recent, where a file name only proves the file is.
  # They are read right after the restore and saved on the primary: once the site is back, new rows
  # would hide an old backup (2026-12-24: "9.8h old" on one server, "0.0h" on the next).
  module RestoredData
    PATH = "/var/lib/xtrabackup/restored_data.json"
    INFO_PATH = "/var/lib/mysql/xtrabackup_info"
    WARN_MINUTES = 60
    # Not 60: backups pause for an hour every night around the 23:00 UTC full, so with the upload a
    # healthy backup can be about 70 minutes old just after midnight UTC.
    FAIL_MINUTES = 90

    Grade = Data.define(:status, :detail)

    module_function

    # "end_time = 2026-12-24 04:00:21" from xtrabackup_info (DB server clocks are UTC), or nil
    def backup_time(info)
      parts = info.to_s.match(/^end_time = (\d+)-(\d+)-(\d+) (\d+):(\d+):(\d+)/)&.captures
      parts && Time.utc(*parts.map(&:to_i)).to_i
    end

    # record: the saved JSON, times in epoch seconds. Only production can fail: staging has no
    # heartbeat and may be backed up rarely.
    def grade(json, production:)
      started, backup, heartbeat = JSON.parse(json).values_at("started", "backup", "heartbeat")
      bad = production ? :fail : :warn
      return Grade.new(status: :fail, detail: "no heartbeat in the restored data, so its age cannot be proven") if production && heartbeat.nil?
      return Grade.new(status: bad, detail: "the backup's own time could not be read") if backup.nil?

      # The older of the two decides. Never negative: in a drill the live site keeps making backups
      times = production ? [backup, heartbeat] : [backup]
      minutes = [(started - times.min) / 60, 0].max
      status = if minutes > FAIL_MINUTES then bad
               elsif minutes > WARN_MINUTES then :warn
               else :ok
               end
      seen = "backup finished #{clock(backup)}#{", newest heartbeat #{clock(heartbeat)}" if production}"
      Grade.new(status: status, detail: "data was #{minutes} min old when the recovery started (#{seen}; limit #{FAIL_MINUTES} min)")
    end

    def clock(epoch) = Time.at(epoch).utc.strftime("%-d %b %H:%M UTC")
  end
end
