# plaid-bank-feed D6 — where a fund's bank feeds come from. The funds pack (BankFeedReconcile, the remittance
# reconciliation agent, the run modal) asks BankFeedReconcile.feeds_for(fund); the integrations pack answers with the
# fund's Plaid connections. to_prepare so a code reload in development picks up the reloaded classes.
Rails.application.config.to_prepare do
  BankFeedReconcile.feed_source = ->(fund) { PlaidProvider.feeds_for(fund) }
end
