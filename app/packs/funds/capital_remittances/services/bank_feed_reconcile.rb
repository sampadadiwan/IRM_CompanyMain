# Starts the remittance reconciliation on each open capital call of a fund after its bank feed brought new or withdrawn
# deposits (openspec/changes/plaid-bank-feed, design ⑥, D6). The run is the firm's own RemittanceReconciliationAgent with
# bank_feed: true — the same scoring, tiers, auto-apply, report and email as an uploaded statement; only its input is the
# call's window of BankFeedDeposit rows.
# - H8 one open call; H11 several, oldest first (a wire recorded on Call #3 shows as recorded there on Call #4)
# - E28 no open call: nothing runs (the deposits wait, kept)
# - E31 no enabled Remittance Reconciliation agent: nothing runs; the connection says why (Activity + card)
# Lives in the funds pack: the feed (integrations) calls in; funds never reaches back into integrations — it asks
# `feeds_for(fund)`, which the integrations pack answers (config/initializers/bank_feed_source.rb).
module BankFeedReconcile
  AGENT_TYPE = "RemittanceReconciliationAgent".freeze
  # The words Activity and the Bank feed card show when there is no agent to match with (E31)
  AGENT_MISSING = "Set up the Remittance Reconciliation agent to match deposits".freeze
  # X12 — a feed run for a fund with no bank feed
  NO_FEED = "This fund has no bank feed. Connect one on the Reconciliation tab, or upload a statement.".freeze

  # A fund's bank feed as the funds pack sees it: which connection, what to call it, which bank's wording to parse,
  # and whether it is reading now (connected, not paused, switched on — E39)
  Feed = Data.define(:connection_id, :label, :institution_name, :working)

  # A callable fund → [Feed], set by the integrations pack at boot (dependency inversion); none = no feeds
  mattr_accessor :feed_source

  module_function

  # The fund's feeds that aren't disconnected (E39, E40, X12)
  def feeds_for(fund)
    feed_source ? Array(feed_source.call(fund)) : []
  end

  # Approved calls of the fund where any remittance still has money due, oldest first — one query
  def open_calls(fund)
    due = CapitalRemittance.where(fund_id: fund.id).where("collected_amount_cents < call_amount_cents").select(:capital_call_id)
    CapitalCall.where(fund_id: fund.id, approved: true, id: due).order(:call_date, :id)
  end

  # The firm's enabled agent — the same rule as the call page's Reconciliation tab (entity flag + enabled record)
  def agent_for(entity)
    return nil unless entity.support_agents.set?(:capital_remittance_reconciliation_agent)

    SupportAgent.find_by(agent_type: AGENT_TYPE, entity_id: entity.id, enabled: true)
  end

  # @return [Integer, Symbol] the number of runs queued, or :agent_missing (E31)
  def enqueue(fund, _connection = nil)
    agent = agent_for(fund.entity)
    return :agent_missing unless agent

    calls = open_calls(fund).to_a
    calls.each do |call|
      SupportAgentJob.perform_later(support_agent_id: agent.id, target_id: call.id, target_type: "CapitalCall",
                                    execution_mode: :single_company_with_steps, bank_feed: true)
    end
    calls.size
  end
end
