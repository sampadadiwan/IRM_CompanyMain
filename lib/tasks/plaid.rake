# Demo data for a simulated Plaid bank feed (openspec/changes/plaid-bank-feed): simulated bank transactions on a USD
# fund's simulated feed, read at once so the call's Reconciliation tab shows the matches. See PlaidDemoFeed.
# Dry run unless EXECUTE=1.
#
#   bin/rails plaid:demo_feed ENTITY_ID=157                        the first USD fund with an open call, its newest open call
#   bin/rails plaid:demo_feed ENTITY_ID=157 FUND_ID=23 CALL_ID=268  a chosen fund and call
#   ... USER_ID=103   record the connection and read against this user (default: the firm's first company admin)
#   ... MAIL=1        also send the reconciliation report email (off by default: letter_opener opens a browser tab in dev)
namespace :plaid do
  desc "Simulated Plaid bank feed deposits for a USD fund, read and reconciled at once. Dry run unless EXECUTE=1"
  task demo_feed: :environment do
    abort("plaid:demo_feed — never in production") if Rails.env.production?

    # 1. The read and the reconciliation it starts run here, now — no Sidekiq needed
    ActiveJob::Base.queue_adapter = :inline
    # 2. The report email only when asked for
    ActionMailer::Base.perform_deliveries = ENV["MAIL"] == "1"
    PlaidDemoFeed.new(entity_id: ENV.fetch("ENTITY_ID") { abort("plaid:demo_feed — ENTITY_ID is required") },
                      fund_id: ENV.fetch("FUND_ID", nil), call_id: ENV.fetch("CALL_ID", nil), user_id: ENV.fetch("USER_ID", nil), execute: ENV["EXECUTE"] == "1").call
  rescue PlaidDemoFeed::Error, IntegrationSimulation::Error => e
    abort("plaid:demo_feed — #{e.message}")
  end
end
