# Run from the repo root: ruby openspec/changes/distribution-payout-files/scripts/coverage.rb
# distribution-payout-files 5.1 — every H/E/X row has exactly one "# ID —" scenario comment, and vice versa
rules = File.read("openspec/changes/distribution-payout-files/business-rules.md")
            .scan(/^\| ([HEX]\d+) \|/).flatten
files = Dir["features/funds/payout_files/*.feature"] + ["features/security/payout_files_access.feature"]
comments = files.flat_map do |f|
  File.readlines(f).filter_map { |l| (m = l.match(/^\s*# ([HEX]\d+) —/)) && [m[1], f] }
end
counts = comments.group_by(&:first).transform_values(&:size)
dupe_rules = rules.tally.select { |_, n| n > 1 }.keys
missing = rules.uniq.reject { |id| counts[id] }
multiple = counts.select { |_, n| n > 1 }.keys
orphans = counts.keys - rules
puts "rules: #{rules.uniq.size} (H #{rules.uniq.count { _1.start_with?('H') }}, E #{rules.uniq.count { _1.start_with?('E') }}, X #{rules.uniq.count { _1.start_with?('X') }})"
puts "scenario comments: #{comments.size} in #{files.size} files"
puts "rule IDs listed twice: #{dupe_rules.inspect}"
puts "rules with no scenario: #{missing.inspect}"
puts "IDs with more than one scenario: #{multiple.inspect}"
puts "comments with no rule row: #{orphans.inspect}"
