# Fund ledger (openspec/changes/fund-ledger-derived) — demo data for development and demos.
#
#   bin/rails fund_ledger:seed_demo FUND_ID=319            # dry run: prints what would be added
#   bin/rails fund_ledger:seed_demo FUND_ID=319 EXECUTE=1  # adds it
#
# Fills one fund with realistic ledger data (chart, system accounts, rules, go-live, opening balance, a quarter of calls /
# collections / a distribution / entries, journals in every state) so every accounting screen has something to show.
# Never runs in production. See FundLedgerDemoSeeder for exactly what is added.
namespace :fund_ledger do
  desc "Fill a fund with demo fund-ledger data (FUND_ID=…; dry run unless EXECUTE=1; never in production)"
  task seed_demo: :environment do
    abort "fund_ledger:seed_demo never runs in production." if Rails.env.production?

    fund_id = ENV.fetch("FUND_ID") { abort "Give the fund: FUND_ID=<id>" }
    fund = Fund.find_by(id: fund_id) || abort("No fund #{fund_id}")
    seeder = FundLedgerDemoSeeder.new(fund)

    unless ENV["EXECUTE"] == "1"
      puts "DRY RUN — nothing written. Would:"
      seeder.plan.each { |line| puts "  · #{line}" }
      puts "Run again with EXECUTE=1 to add it."
      next
    end

    seeder.run
  end
end
