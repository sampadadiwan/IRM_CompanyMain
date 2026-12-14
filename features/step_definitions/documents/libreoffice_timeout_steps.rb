# Steps for features/documents/doc_gen_libreoffice_timeout.feature: a LibreOffice conversion that
# never finishes is stopped after DocumentGeneratorBase.libreoffice_timeout_seconds (LOT-E1..E3).
#
# The hang is simulated by putting test/fixtures/hanging_soffice first on PATH: its `soffice` starts
# a long-running child (`sleep 86399`, standing in for soffice.bin) and waits on it forever. Jobs run
# in this process, so the PATH and limit changes reach the conversion; the After hook below always
# puts them back, so no later scenario in this worker sees the fake.

HANGING_SOFFICE_DIR = Rails.root.join("test/fixtures/hanging_soffice").to_s
# The fake's child, matched exactly so the check never picks up an unrelated process
HANGING_SOFFICE_CHILD = "sleep 86399".freeze

Given('LibreOffice hangs on every conversion, with a {int} second limit') do |seconds|
  # Remember the real values once, so "works again" and the After hook can restore them
  @libreoffice_saved_env ||= { "PATH" => ENV.fetch("PATH", nil), "LIBREOFFICE_TIMEOUT_SECONDS" => ENV.fetch("LIBREOFFICE_TIMEOUT_SECONDS", nil) }
  ENV["PATH"] = "#{HANGING_SOFFICE_DIR}:#{@libreoffice_saved_env['PATH']}"
  ENV["LIBREOFFICE_TIMEOUT_SECONDS"] = seconds.to_s
end

Given('LibreOffice works again') do
  restore_libreoffice_env
end

# LOT-E3 — the whole process group was stopped: the fake's child is not left running
Then('no stopped LibreOffice process is left running') do
  # ps lists command lines; compared exactly, so this shell's own command line never matches
  eventually(timeout: 10) do
    leftover = `ps -eo cmd`.lines.map(&:strip).count(HANGING_SOFFICE_CHILD)
    expect(leftover).to eq(0), "#{leftover} hung LibreOffice child process(es) still running"
  end
end

def restore_libreoffice_env
  return unless @libreoffice_saved_env

  # ENV[]= with nil deletes the key, which is what an originally unset value needs
  @libreoffice_saved_env.each { |key, value| ENV[key] = value }
  @libreoffice_saved_env = nil
end

After do
  restore_libreoffice_env
end
