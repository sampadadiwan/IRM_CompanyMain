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

  # A brand-new fund, built from scratch, with the ledger on and generated statements — the demo fund for the fund
  # ledger and financial statements. Logic and what it builds: lib/tasks/support/fund_ledger_demo_fund.rb
  #
  #   bin/rails fund_ledger:demo_fund ENTITY_ID=12                       # dry run: prints the plan
  #   bin/rails fund_ledger:demo_fund ENTITY_ID=12 EXECUTE=1             # clean INR fund, every check ✓
  #   bin/rails fund_ledger:demo_fund ENTITY_ID=12 CURR=USD EXECUTE=1    # USD fund, January year, VC/PE chart
  #   bin/rails fund_ledger:demo_fund ENTITY_ID=12 WITH_ISSUES=1 EXECUTE=1  # + issues on the last quarter
  # Optional: USER_ID (the maker; default the entity's first active user), APPROVER_ID (default the next one),
  # FUND_NAME (default "Ledger Demo Fund <date time>").
  desc "Create a new demo fund with the fund ledger on and generated statements (ENTITY_ID=…, CURR=INR|USD, WITH_ISSUES=1; dry run unless EXECUTE=1; never in production)"
  task demo_fund: :environment do
    abort "fund_ledger:demo_fund never runs in production." if Rails.env.production?

    require Rails.root.join("lib/tasks/support/fund_ledger_demo_fund")
    entity = Entity.find_by(id: ENV.fetch("ENTITY_ID") { abort "Give the entity: ENTITY_ID=<id>" }) || abort("No entity #{ENV.fetch('ENTITY_ID', nil)}")
    # Maker and approver: two different users of the entity when it has them (maker–checker on the journals)
    users = User.where(entity_id: entity.id, active: true).order(:id)
    maker = ENV["USER_ID"].present? ? users.find(ENV["USER_ID"]) : users.first
    abort "No active user in entity #{entity.id}: pass USER_ID" unless maker
    approver = ENV["APPROVER_ID"].present? ? users.find(ENV["APPROVER_ID"]) : users.where.not(id: maker.id).first || maker

    builder = FundLedgerDemoFund.new(entity:, maker:, approver:, currency: ENV.fetch("CURR", "INR").upcase, fund_name: ENV.fetch("FUND_NAME", nil),
                                     with_issues: ENV["WITH_ISSUES"] == "1")
    unless ENV["EXECUTE"] == "1"
      puts "DRY RUN — nothing written. Would:"
      builder.plan.each { |line| puts "  · #{line}" }
      puts "Run again with EXECUTE=1 to build it."
      next
    end

    builder.run
  end

  # A small fund whose records walk every path of the fund ledger and of statements with the ledger on — the setup
  # wizard (with its refused Switch-on attempts), every posting rule, the four kinds of split, journals in every state,
  # the Excel import, a reversal, two locked quarters (one with a reason), an open month, the Day book downloads,
  # switch off / on, and every refusal recorded. What it builds and why: lib/tasks/support/fund_ledger_showcase_fund.rb;
  # the business / ops explainer: docs/operations/fund_ledger_showcase_fund.md
  #
  #   bin/rails fund_ledger:showcase_fund ENTITY_ID=1972 USER_ID=413 APPROVER_ID=414             # dry run: prints the plan
  #   bin/rails fund_ledger:showcase_fund ENTITY_ID=1972 USER_ID=413 APPROVER_ID=414 EXECUTE=1   # builds it
  # Optional: FUND_NAME (default "Ledger Showcase Fund <date time>"); WITH_CONVERSION=1 adds Aurora's stock conversion in
  # Q2 (off by default: a conversion today corrupts the holding's as-of cost before its date and breaks Q2's continuity
  # check — see the builder). The maker and approver must be different users.
  desc "Create a small fund that walks every fund-ledger path (ENTITY_ID, USER_ID, APPROVER_ID; dry run unless EXECUTE=1; never in production)"
  task showcase_fund: :environment do
    abort "fund_ledger:showcase_fund never runs in production." if Rails.env.production?

    require Rails.root.join("lib/tasks/support/fund_ledger_showcase_fund")
    entity = Entity.find_by(id: ENV.fetch("ENTITY_ID") { abort "Give the entity: ENTITY_ID=<id>" }) || abort("No entity #{ENV.fetch('ENTITY_ID', nil)}")
    # Maker and approver: two different users of the entity (journals are maker–checker)
    users = User.where(entity_id: entity.id, active: true).order(:id)
    maker = ENV["USER_ID"].present? ? users.find(ENV["USER_ID"]) : users.first
    abort "No active user in entity #{entity.id}: pass USER_ID" unless maker
    approver = ENV["APPROVER_ID"].present? ? users.find(ENV["APPROVER_ID"]) : users.where.not(id: maker.id).first
    abort "Journals need a second person: pass APPROVER_ID (a different user with the Approver role)" if approver.nil? || approver == maker

    builder = FundLedgerShowcaseFund.new(entity:, maker:, approver:, fund_name: ENV.fetch("FUND_NAME", nil), with_conversion: ENV["WITH_CONVERSION"] == "1")
    unless ENV["EXECUTE"] == "1"
      puts "DRY RUN — nothing written. Would:"
      builder.plan.each { |line| puts "  · #{line}" }
      puts "Run again with EXECUTE=1 to build it."
      next
    end

    builder.run
  end

  # Tick and tie: every ledger transaction of a fund against the figures its source screens display (the call, the
  # remittances, the distribution payments, the portfolio investments, the account entries + Mapping rules, the
  # journals). Read only — GET requests as USER_ID, nothing written. Exits 1 when any line doesn't tie.
  # What it found on the showcase fund and why: docs/operations/fund_ledger_showcase_tieout.md
  #
  #   bin/rails fund_ledger:showcase_tieout FUND_ID=395 USER_ID=413
  desc "Tie every ledger line of a fund to the figure its source screen shows (FUND_ID, USER_ID; read only; never in production)"
  task showcase_tieout: :environment do
    abort "fund_ledger:showcase_tieout never runs in production." if Rails.env.production?

    require Rails.root.join("lib/tasks/support/fund_ledger_showcase_tieout")
    fund = Fund.find_by(id: ENV.fetch("FUND_ID") { abort "Give the fund: FUND_ID=<id>" }) || abort("No fund #{ENV.fetch('FUND_ID', nil)}")
    abort "Fund #{fund.id} has no ledger setting" unless fund.fund_ledger_setting
    # The pages are read as a user of the fund's entity, through the app's own Pundit scopes
    user = User.where(entity_id: fund.entity_id).find_by(id: ENV.fetch("USER_ID") { abort "Give a user of the fund's entity: USER_ID=<id>" })
    abort "USER_ID must be a user of entity #{fund.entity_id}" unless user

    failed = FundLedgerShowcaseTieout.new(fund:, user:).run
    exit(1) if failed.positive?
  end
end
