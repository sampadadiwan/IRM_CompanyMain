# US SPV filings — openspec/changes/us-spv-filings/design.md#-state-rules
namespace :spv_filings do
  desc "Load CapHive's default state filing rules. Dry run unless EXECUTE=1. Never changes a rule that is already there"
  task seed_rules: :environment do
    result = UsStateRuleSeed.call(execute: ENV["EXECUTE"] == "1")
    puts "#{result[:added].size} to add: #{result[:added].join(', ').presence || 'none'}"
    puts "#{result[:kept].size} already there, not changed"
    puts(ENV["EXECUTE"] == "1" ? "Done." : "Dry run: nothing was saved. Run again with EXECUTE=1.")
  end
end
