# Demo data for a simulated Plaid bank feed (rake plaid:demo_feed): so a firm can see the bank feed reconciliation on a
# real fund without a bank. Only the bank side is invented — the fund, its call and its remittances are the firm's own,
# and the matching, tiers and review screen are the app's (nothing bypasses RemittanceReconciliationAgent).
#
# For one USD fund (FUND_ID, or the firm's first USD fund with an open call) and one call (CALL_ID — any call of the fund;
# else the fund's newest open call), it:
# 1. uses the fund's simulated bank feed, or creates one (never a real feed: a real connection is refused);
# 2. writes simulated bank transactions — one per kind the read and the matcher treat differently:
#    - exact: an investor's full amount due, wired with their KYC bank account (H8 → Exact, applied or proposed)
#    - fee:   a second investor's amount less a $25 wire fee, name only (tolerance → review)
#    - part:  half of a third investor's amount, name only (partial → review)
#    - unknown sender, the fund's own sweep (internal), money out and a pending deposit (skipped by the read, E9/E11)
#    - on a call with more than three investors due, two more exact wires
# 3. reads the feed at once, which starts the reconciliation on each open call of the fund (H8);
# 4. a picked call that isn't open (e.g. not approved yet) is then run from the feed, as Run Reconciliation › Use the
#    bank feed does — the automatic run only covers approved calls with money due.
# Running it again adds nothing already there (same description), so it is safe to repeat. Dry run unless execute.
class PlaidDemoFeed
  class Error < StandardError; end

  WIRE_FEE = 25

  def initialize(entity_id:, fund_id: nil, call_id: nil, user_id: nil, execute: false, out: $stdout)
    @entity = Entity.find_by(id: entity_id) || raise(Error, "No entity #{entity_id}")
    @fund_id = fund_id.presence
    @call_id = call_id.presence
    @user_id = user_id.presence
    @execute = execute
    @out = out
  end

  def call
    # 1. Who, which fund, which call — the same open-call rule the feed uses
    user = actor
    fund = pick_fund
    capital_call = pick_call(fund)
    agent = BankFeedReconcile.agent_for(@entity)
    say("#{@entity.name} (#{@entity.id}) · #{fund.name} (fund #{fund.id}) · #{capital_call.name} (call #{capital_call.id}) · as user #{user.id}")
    say("Warning: no enabled Remittance Reconciliation agent — deposits will be read but not matched") unless agent

    # 2. The fund's simulated feed (or what would be created)
    connection = feed_connection(fund)
    mask = connection ? Array(connection.settings_hash["accounts"]).first&.dig("mask").to_s : PlaidMockApi::ACCOUNTS.first.first
    transactions = plan(capital_call, fund, mask)
    transactions.each { |t| say("  #{t[:kind].ljust(8)} #{t[:fields]['Amount'].rjust(14)}  #{t[:fields]['Description'].truncate(90)}") }
    return say("Dry run — nothing written. Run again with EXECUTE=1.") unless @execute

    connection ||= IntegrationSimulation.new(execute: true, out: StringIO.new, actor: user).connect("plaid", @entity.id, owner_id: fund.id).connection
    raise Error, "Connection #{connection.id} is not simulated — demo data is never written to a real bank feed" unless connection.simulated?

    # 3. The transactions at the simulated bank, skipping any already there; then one read (which starts the matching)
    written = transactions.count { |t| write_once(connection, t[:fields].merge("Account" => mask), user) }
    say("#{connection.name} (connection #{connection.id}): #{written} new simulated transactions")
    IntegrationPassJob.perform_now(connection.id, "manual", user.id)
    run = connection.integration_sync_runs.where(kind: "pass").order(:id).last
    say("Read: #{run&.status} — #{run&.read_count} read, #{run&.written_count} kept, #{run&.skipped_count} skipped #{run&.payload&.dig('detail')}".strip)
    # 4. A picked call the feed doesn't match by itself (not approved, or nothing due): run it from the feed, as
    #    Run Reconciliation › Use the bank feed does
    reconcile_picked(capital_call, agent) if agent && BankFeedReconcile.open_calls(fund).where(id: capital_call.id).none?
    say("Open #{capital_call.name} › Reconciliation tab to see the matches.")
    connection
  end

  private

  def say(line) = @out.puts(line)

  # The user the connection and the read are recorded against: USER_ID, else the firm's first company admin
  def actor
    scope = User.where(entity_id: @entity.id)
    user = @user_id ? scope.find_by(id: @user_id) : scope.with_role(:company_admin).order(:id).first
    user || raise(Error, "No #{@user_id ? "user #{@user_id}" : 'company admin'} in #{@entity.name}")
  end

  # A USD fund (A3): FUND_ID, else the first one with an open call
  def pick_fund
    funds = Fund.where(entity_id: @entity.id).order(:id).select { |f| PlaidProvider.fund_owner?(f) }
    raise Error, "#{@entity.name} has no USD fund" if funds.empty?
    return funds.find { |f| f.id == @fund_id.to_i } || raise(Error, "Fund #{@fund_id} is not a USD fund of #{@entity.name}") if @fund_id

    funds.find { |f| BankFeedReconcile.open_calls(f).exists? } || raise(Error, "No USD fund of #{@entity.name} has an open call (an approved call with money due)")
  end

  # CALL_ID (any call of the fund: one that isn't open is reconciled after the read, see #reconcile_picked), else the
  # fund's newest open call
  def pick_call(fund)
    return CapitalCall.find_by(id: @call_id, fund_id: fund.id) || raise(Error, "Call #{@call_id} is not a call of #{fund.name}") if @call_id

    BankFeedReconcile.open_calls(fund).last || raise(Error, "#{fund.name} has no open call (an approved call with money due)")
  end

  # The same run as Run Reconciliation › Use the bank feed on the call's Reconciliation tab
  def reconcile_picked(capital_call, agent)
    say("#{capital_call.name} isn't an open call (approved, with money due), so the read didn't match it: running it from the bank feed")
    SupportAgentJob.perform_now(support_agent_id: agent.id, target_id: capital_call.id, target_type: "CapitalCall",
                                execution_mode: :single_company_with_steps, bank_feed: true)
  end

  # The fund's live simulated feed, if it has one
  def feed_connection(fund)
    IntegrationConnection.where(entity_id: @entity.id, provider: "plaid", owner: fund).not_disconnected.order(:id).to_a.find(&:simulated?)
  end

  # One transaction per kind the read and the matcher treat differently, in Plaid's sign (money in is negative)
  def plan(capital_call, fund, mask)
    due = capital_call.capital_remittances.where("capital_remittances.collected_amount_cents < capital_remittances.call_amount_cents")
                      .includes(:investor, :investor_kyc).order(:id).to_a
    # Exact wires go to investors whose KYC bank account no one else on the call has (a shared one is ambiguous)
    clean = unique_account(capital_call, due)
    first = clean.first || due.first
    others = (due - [first]).first(2)
    today = Time.zone.today
    obi = "OBI=#{capital_call.name.upcase.first(30)}"
    rows = []
    # Exact: the full amount due, sent from the investor's KYC bank account (ORG=/…); else the first investor due, by name
    rows << exact_row(first, obi, today - 3) if first
    # Fee: the amount due less a wire fee, name only
    rows << tx(:fee, "FEDWIRE CREDIT VIA: CITIBANK/021000089 B/O: #{sender(others[0])} #{obi}", -(outstanding(others[0]) - WIRE_FEE), today - 2) if others[0]
    # Part: half the amount due, name only
    rows << tx(:part, "FEDWIRE CREDIT VIA: BANK OF AMERICA/026009593 B/O: #{sender(others[1])} #{obi}", -(outstanding(others[1]) / 2).round(2), today - 2) if others[1]
    # A big call: two more exact wires, from the next investors with an account of their own
    (clean - [first] - others).first(due.size > 3 ? 2 : 0).each { |r| rows << exact_row(r, obi, today - 3) }
    rows << tx(:unknown, "FEDWIRE CREDIT VIA: TD BANK/031101266 B/O: HARBOR LANE PARTNERS LLC OBI=SUBSCRIPTION", -100_000, today - 1)
    rows << tx(:sweep, "DEPOSIT SWEEP RETURN #{fund.name.upcase.first(30)} MMDA ****#{mask}", -1_000_000, today - 1)
    rows << tx(:out, "OUTGOING WIRE TO FUND COUNSEL LLP INV 2291", 15_000, today - 1)
    rows << tx(:pending, "FEDWIRE CREDIT VIA: JPMORGAN CHASE/021000021 B/O: NORTHSTAR FAMILY OFFICE #{obi}", -50_000, today, pending: true)
    rows
  end

  # The remittances due whose KYC bank account belongs to no other remittance of the call (one grouped query)
  def unique_account(capital_call, due)
    counts = capital_call.capital_remittances.joins(:investor_kyc).where.not(investor_kycs: { bank_account_number: [nil, ""] })
                         .group("investor_kycs.bank_account_number").count
    due.select { |r| counts[r.investor_kyc&.bank_account_number.presence] == 1 }
  end

  def exact_row(remittance, obi, date)
    account = remittance.investor_kyc&.bank_account_number.to_s.gsub(/\s/, "").presence
    # The account holder's name as the KYC has it (the account, not the name, makes it Exact)
    holder = (remittance.investor_kyc&.full_name.presence || remittance.investor&.investor_name).to_s.upcase.squish.first(60)
    org = account ? " ORG=/#{account} #{holder}" : ""
    tx(:exact, "FEDWIRE CREDIT VIA: WELLS FARGO BANK/121000248 B/O: #{account ? holder : sender(remittance)}#{org} #{obi}", -outstanding(remittance), date)
  end

  def tx(kind, description, amount, date, pending: false)
    fields = { "Date" => date.iso8601, "Amount" => format("%.2f", amount), "Currency" => "USD", "Description" => description }
    fields["Pending"] = true if pending
    { kind: kind.to_s, fields: }
  end

  # A name-only wire: the stakeholder's name (what the matcher compares by name), else the KYC's full name
  def sender(remittance) = (remittance.investor&.investor_name.presence || remittance.investor_kyc&.full_name).to_s.upcase.squish.first(60)

  def outstanding(remittance) = (remittance.call_amount - remittance.collected_amount).to_d

  # A transaction with this description is already at the simulated bank: leave it (re-running adds nothing twice)
  def write_once(connection, fields, user)
    existing = IntegrationSimulatedRecord.live.where(integration_connection_id: connection.id).of_type("Transaction")
                                         .any? { |r| r.fields["Description"] == fields["Description"] }
    return false if existing

    IntegrationSimulatedRecord.write!(connection, "Transaction", fields, origin: "seed", user:)
    true
  end
end
