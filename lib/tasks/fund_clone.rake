# Clone a fund — and everything that hangs off it — into another entity, to hand out demo funds to
# prospective clients. Works in production. Dry run unless EXECUTE=1 (a dry run does the whole copy
# inside a transaction and rolls it back, so its counts and checks are exactly what a real run does).
#
#   bin/rails fund_clone:copy FUND_ID=109 TARGET_ENTITY_ID=912                       # dry run
#   bin/rails fund_clone:copy FUND_ID=109 TARGET_ENTITY_ID=912 EXECUTE=1             # create it
#   bin/rails fund_clone:copy FUND_ID=109 TARGET_ENTITY_ID=912 NAME="Alpha Fund" AS_USER_ID=4410 EXECUTE=1
#   bin/rails fund_clone:copy FUND_ID=109 NEW_ENTITY=true ENTITY_NAME="Prospect Capital" \
#                             NEW_USER=true USER_EMAIL=gp@prospect.com USER_NAME="Asha Rao" EXECUTE=1
#   bin/rails fund_clone:extras FUND_ID=109 CLONE_FUND_ID=385 [EXECUTE=1]            # catch up an older clone
#   bin/rails fund_clone:guard                                                       # schema drift check only
#
#   bin/rails fund_clone:copy FUND_ID=2,5,9 NEW_ENTITY=true ENTITY_NAME="Demo Alternatives" \
#                             NEW_USER=true USER_EMAIL=fm1@demo.com EXECUTE=1          # several funds, one entity
#
# FUND_ID           the fund to copy (any entity), or several, comma-separated. Each is cloned on its own,
#                   in order; with EXECUTE=1 the first creates NEW_ENTITY / NEW_USER and the rest go into
#                   that entity as that user (investors / instruments the first copied are reused). The run
#                   stops at the first fund that fails, and says which were already cloned. NAME= is
#                   single-fund only. A dry run checks each fund against a fresh (rolled-back) new entity.
# TARGET_ENTITY_ID  the existing entity that receives the copy — or, instead:
# NEW_ENTITY=true   create the receiving entity, named ENTITY_NAME (an "Investment Fund" entity with the
#                   source entity's currency, units and module switches); needs NEW_USER=true
# NEW_USER=true     create a company admin with USER_EMAIL (and USER_NAME, else taken from the email) in
#                   the target; a random password is printed once at the end of a real run
# AS_USER_ID        a GP user of the target who stands in for every GP user of the source
#                   (approver, signatory, uploader…); defaults to the new user, else the target's first user
# NAME              the copy's fund name; required when the target already has a fund of that name
# A dry run creates the new entity and user too, inside the same transaction, and rolls them back.
#
# Copied: the fund and every fund-scoped row (commitments, calls, remittances, distributions, account
# entries, portfolio, NAVs, units, formulas, ratios, ledger, statements…), its investors, KYCs, investor
# accesses, folders, documents (each file copied to a new key), access rights, valuations, notes, the grid
# column layouts of its form types, and the source entity's saved reports (their filters rewritten to the
# copied records; a report filtering on another fund of the source is left out, and copies send no emails),
# and the source entity's dashboard layouts the target has none of (Fund Dashboard, Portfolio Company
# Dashboard…: a layout the target already has is left as it is; record ids in widget settings are rewritten).
# Reused, not copied: LP entities and LP logins (demo data); an investor / form type / instrument the
# target already holds. Not copied: the source's GP users, imports, audits, notifications, integrations.
# Nothing is sent: rows are inserted without callbacks. Rules: lib/tasks/support/fund_clone/plan.rb
#
# The report also lists: references cleared (they pointed outside the fund), stale investor ids
# repaired from the row's commitment / remittance, rows not copied (they belong to another fund), and files
# that could not be copied. Modules (Documents, Investors, Fund Ledger…) the source entity has and the
# target lacks are switched on in the target, and named in the report: without them the cloned screens
# stay hidden — e.g. no Documents hides generated documents still pending approval. Same for :extras.
require_relative "support/fund_clone/plan"
require_relative "support/fund_clone/schema_guard"
require_relative "support/fund_clone/isolation_check"
require_relative "support/fund_clone/cloner"

namespace :fund_clone do
  desc "Clone FUND_ID with everything under it into TARGET_ENTITY_ID, or a NEW_ENTITY=true ENTITY_NAME= " \
       "(NEW_USER=true USER_EMAIL= USER_NAME=, AS_USER_ID=, NAME=; dry run unless EXECUTE=1)"
  task copy: :environment do
    # true / 1 / yes switch a flag on
    flag = ->(key) { %w[1 true yes].include?(ENV.fetch(key, "").strip.downcase) }
    execute = ENV["EXECUTE"] == "1"
    # FUND_ID=2 or FUND_ID=2,5,9 — each fund is its own clone (own transaction), in the order given
    fund_ids = ENV.fetch("FUND_ID") { abort "FUND_ID is required" }.split(",").map(&:strip).compact_blank.uniq
    abort "FUND_ID is required" if fund_ids.empty?
    # NAME renames one fund; with several it would give them all the same name (and clash)
    abort "NAME= renames a single fund — leave it out when FUND_ID lists several" if fund_ids.size > 1 && ENV["NAME"].present?

    target_entity_id = ENV.fetch("TARGET_ENTITY_ID", nil)
    as_user_id = ENV.fetch("AS_USER_ID", nil)
    new_entity = flag.call("NEW_ENTITY")
    new_user = flag.call("NEW_USER")
    done = []

    fund_ids.each_with_index do |fund_id, i|
      puts "\n===== Fund #{fund_id} (#{i + 1} of #{fund_ids.size}) =====" if fund_ids.size > 1
      cloner = FundClone::Cloner.new(
        fund_id:, target_entity_id:, as_user_id:, execute:, new_entity:, new_user:,
        name: ENV.fetch("NAME", nil),
        entity_name: ENV.fetch("ENTITY_NAME", nil),
        user_email: ENV.fetch("USER_EMAIL", nil),
        user_name: ENV.fetch("USER_NAME", nil)
      )
      ok = cloner.run
      abort "Stopped at fund #{fund_id}: nothing of it was saved. Done before it: #{done.presence&.join(', ') || 'none'}" unless ok
      done << fund_id

      # A real run created the entity / user with the first fund: the rest go into that same entity, as
      # that same user. A dry run rolled them back, so each fund dry-runs against a fresh new entity again.
      next unless execute

      target_entity_id = cloner.target_entity_id.to_s
      as_user_id = cloner.stand_in_user_id.to_s
      new_entity = new_user = false
    end
    puts "\nAll #{fund_ids.size} funds cloned into entity #{target_entity_id}." if execute && fund_ids.size > 1
  rescue FundClone::Error => e
    # Precheck / guard / source-data stops: a message, not a stack trace (bugs keep their trace)
    msg = e.message
    msg += "\nAlready cloned into entity #{target_entity_id}: funds #{done.join(', ')} — re-run the rest with TARGET_ENTITY_ID=#{target_entity_id}" if execute && done.any?
    abort msg
  end

  # A fund cloned before saved reports, grid layouts and dashboards were copied: copy just those into the
  # clone's entity.
  # Reports reuse by name, so running it twice copies nothing new. Dry run unless EXECUTE=1.
  desc "Catch up CLONE_FUND_ID (an earlier clone of FUND_ID) with the source entity's saved reports, " \
       "form-type grid layouts and missing dashboard layouts (AS_USER_ID=; dry run unless EXECUTE=1)"
  task extras: :environment do
    FundClone::Cloner.new(
      fund_id: ENV.fetch("FUND_ID") { abort "FUND_ID is required" },
      clone_fund_id: ENV.fetch("CLONE_FUND_ID") { abort "CLONE_FUND_ID is required" },
      as_user_id: ENV.fetch("AS_USER_ID", nil),
      execute: ENV["EXECUTE"] == "1"
    ).run
  rescue FundClone::Error => e
    abort e.message
  end

  desc "Check that every column and table the fund clone can touch is classified in its plan"
  task guard: :environment do
    copyable = FundClone::Cloner.new(fund_id: 0, target_entity_id: 0).copyable_tables
    problems = FundClone::SchemaGuard.new(copyable).problems
    puts(problems.empty? ? "fund_clone plan covers the schema" : problems)
    exit(1) if problems.any?
  end
end
