#!/usr/bin/env ruby
# frozen_string_literal: true

# Turns a DR drill's raw output (about 2 MB) into one short line per event worth telling the user.
# Plain Ruby, reads only. Run it under Claude's Monitor tool: each line it prints is one update.
#
#   ruby .claude/skills/dr-drill/tools/watch.rb <drill output file>            follow until the drill ends
#   ruby .claude/skills/dr-drill/tools/watch.rb <drill output file> --replay   print what a finished one gave

file, mode = ARGV
abort "usage: watch.rb <drill output file> [--replay]" unless file
$stdout.sync = true

# Phase number => icon, plain name, usual minutes on staging (24 Dec 2026)
PHASES = {
  1 => ["⚙️", "Preparing settings", "seconds"], 2 => ["🏗️", "Building servers and network", "~3 min"],
  3 => ["🔌", "Connecting to the new servers", "seconds"], 4 => ["🌿", "Saving the drill branch", "seconds"],
  5 => ["📦", "Installing the app", "~4 min"], 6 => ["🚧", "Taking the site offline", "seconds"],
  7 => ["💾", "Restoring the database", "~2 min"], 8 => ["🔎", "Starting the search rebuild", "seconds"],
  9 => ["🩺", "Bringing the site back and checking it", "~2 min"]
}.freeze

@started = nil
@paused = 0
@seen = {}

# Repeats (one per server) are said once
def say(text)
  puts text unless @seen[text]
  @seen[text] = true
end

# Returns true when the drill's last word has been said
def handle(line)
  case line
  when /🚨 DR DRILL: rebuilding (\S+) \((\w+)\) in (\S+) on branch (\S+)/
    say "🚀 Drill started · #{Regexp.last_match(1)} (#{Regexp.last_match(2)}) → #{Regexp.last_match(3)} · #{Regexp.last_match(4)}"
  when %r{▶ Phase (\d)/9}
    icon, name, usual = PHASES.fetch(Regexp.last_match(1).to_i)
    @phase = "#{icon} #{'▰' * Regexp.last_match(1).to_i}#{'▱' * (9 - Regexp.last_match(1).to_i)} #{Regexp.last_match(1)}/9 · #{name} · usually #{usual}"
  when /▶ After the recovery/
    @phase = "🧪 ▰▰▰▰▰▰▰▰▰ Recovery verified · smoke test as a signed-in user · usually 1–2 min"
  when /T\+([\d:]+) elapsed/
    # The elapsed time is printed on the line after the phase title
    say "#{@phase} · ⏱️ #{Regexp.last_match(1)}" if @phase
    @phase = nil
  when /🗄️ Backup chosen \((\w+)\): (.+)/ then say "🗄️ Restoring #{Regexp.last_match(2)}"
  when /✓ monitoring can only reach its own network/ then say "🤫 Nothing from live has run on the new servers, and monitoring is cut off"
  when /✓ \S+: automatic updates paused/
    @paused += 1
    say "⏸️ Automatic updates paused on all #{@paused} servers" if @paused == 4
  when /✅ Restored data freshness — (.+)/ then say "🕒 ✅ #{Regexp.last_match(1)}"
  when /⚠️\s+Restored data freshness — (.+)/ then say "🕒 ⚠️ #{Regexp.last_match(1)}"
  when /dr:verify — (\d+) checks: (\d+) ok, (\d+) warnings, (\d+) failures/
    puts "#{Regexp.last_match(4) == '0' ? '✅' : '❌'} Server checks: #{Regexp.last_match(2)} of #{Regexp.last_match(1)} passed · #{Regexp.last_match(3)} warning#{'s' unless Regexp.last_match(3) == '1'} · #{Regexp.last_match(4)} failed"
  when /^(\d+) passed, (\d+) failed, (\d+) skipped/
    say "#{Regexp.last_match(2) == '0' ? '🧪 ✅' : '🧪 ❌'} Smoke test: #{Regexp.last_match(1)} passed · #{Regexp.last_match(2)} failed · #{Regexp.last_match(3)} skipped"
  when /^\s+FAIL\s+(.+)/ then say "🧪 ❌ #{Regexp.last_match(1).squeeze(' ')}"
  when /💥 Drill stopped by: (.+)/ then say "💥 Stopped: #{Regexp.last_match(1)[0, 220]}"
  when /^(❌ .+)/ then say Regexp.last_match(1)[0, 260]
  when /could not confirm the pause|may still be OFF/ then say "⚠️ #{line.strip[0, 200]}"
  when /✅ DR DRILL PASSED — measured rebuild time: ([\d.]+)/ then say "🟢 DRILL PASSED · rebuilt in #{Regexp.last_match(1)} min"
  when /TEARDOWN=true — destroying/ then say "🧹 Destroying the drill servers · usually ~3 min"
  when /AWS confirms nothing is left in (\S+)/ then say "✨ Clean: AWS confirms nothing is left in #{Regexp.last_match(1)}"
  when /Still in \S+ after the teardown/ then say "⚠️ Leftovers after teardown: read the end of the output"
  when /Teardown recorded in dr_drills.md: (.+)/
    say "🧾 Logged: #{Regexp.last_match(1)}"
  when /(✅|⚠️)\s+EMAIL: (.+)/ then say "**#{Regexp.last_match(1)} EMAIL: #{Regexp.last_match(2)}**"
  when /📄 Full transcript saved/
    # The drill's own last line
    return true
  when /^rake aborted!/
    say "🛑 The drill command stopped"
    return true
  end
  false
end

# UTF-8 whatever the shell's locale; colour codes removed
read = ->(text) { text.dup.force_encoding("UTF-8").scrub("").gsub(/\e\[[0-9;]*m/, "").sub(/\A\s*\d\d (?=\S)/, "") }

if mode == "--replay"
  File.foreach(file) { |line| handle(read.call(line)) }
else
  sleep 1 until File.exist?(file)
  File.open(file) do |io|
    buffer = +""
    loop do
      chunk = io.gets
      next sleep(1) unless chunk

      # A line still being written arrives in pieces
      buffer << chunk
      next unless buffer.end_with?("\n")

      done = handle(read.call(buffer))
      buffer = +""
      break if done
    end
  end
end
