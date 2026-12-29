class DemoEntity
  # One closed-ended demo fund, driven the way the fund team drives it on the screens: folios, calls, receipts, payouts,
  # units, then a quarter close. Every write goes through the app's own service, so a bug there shows up here too.
  #
  # What is INPUT and what is WORKED OUT:
  #   input   — commitments, calls, receipts, purchases, sales, prices, invoices (raw fund-level expense entries)
  #   app     — each folio's share of cost / expenses / fees / cash / FMV (allocation run), then XIRR, MOIC, DPI, RVPI and
  #             TVPI (FundRatiosJob). Nothing in this file types a ratio or an FMV in.
  class FundBook
    NOTE = "Demo data (irm:seed_demo_entity)".freeze
    # Money owed to the fund for a unit: calls issue and distributions redeem at this price
    UNIT_PRICE = "100".freeze
    # Raw invoices carry this entry type; the allocation turns them into each folio's "Expense"
    RAW_EXPENSE = "Fund Expense".freeze
    RAW_INCOME = "Fund Income".freeze
    # What an investor does with a call unless the story says otherwise (see #settle)
    PAID_ON_TIME = { pay: 1, days: -5, verify: true, notice: true }.freeze

    # The quarter close. Order matters: a later formula reads what the earlier ones wrote.
    #   ratio code (CapitalCommitmentCalcs#value_entry) reads the ONE latest "Portfolio FMV" / "Cash In Hand" / "Net Current
    #   Assets" / "Estimated Carry" entry of a folio, so the per-company FMV entries are added up into one entry per folio.
    FORMULAS = [
      # name, rule type, entry type, roll up to the fund?, formula
      ["Valuations are recent", "PreRunCheck", nil, false, "valuations_present(within_days: 200, severity: :warning)"],
      # Invoices and income first, before any rolled-up fund entry exists that could be allocated a second time
      [RAW_EXPENSE, "AllocateAccountEntry-EntryType", "Expense", false, "fund_account_entry.amount_cents * capital_commitment.percentage / 100"],
      [RAW_INCOME, "AllocateAccountEntry-EntryType", "Income", false, "fund_account_entry.amount_cents * capital_commitment.percentage / 100"],
      # The quarter's fee on commitment at the unit class's rate (GP units: 0%), then GST on it
      ["Management Fee", "GenerateAccountEntry", "Expense", true,
       "capital_commitment.committed_amount_cents * (fund_unit_setting.management_fee / 4) / 100"],
      ["GST on Management Fee", "GenerateAccountEntry", "Expense", true,
       "capital_commitment.on_date('Management Fee', 'Expense', @end_date) * 18 / 100"],
      ["Company FMV", "AllocateAggregatePortfolios", "Portfolio", false, "api.fmv_cents * capital_commitment.percentage / 100"],
      ["Company Cost", "AllocateAggregatePortfolios", "Portfolio", false, "api.cost_of_remaining_cents * capital_commitment.percentage / 100"],
      ["Portfolio FMV", "GenerateAccountEntry", "NAV", true, "capital_commitment.on_date('Company FMV', 'Portfolio', @end_date)"],
      # Bank balance: receipts - payouts - purchases + sales + income - expenses. The quarter's own expenses are paid next
      # quarter, so they are a payable (Net Current Assets), not cash. conversion_date: nil skips shares that arrived by a
      # conversion (no money moved).
      ["Cash In Hand", "GenerateAccountEntry", "NAV", true, <<~FORMULA.squish],
        capital_commitment.capital_remittance_payments.where(payment_date: ..@end_date).sum(:amount_cents)
        - capital_commitment.capital_distribution_payments.where(completed: true, payment_date: ..@end_date).sum(:net_payable_cents)
        - (@fund.portfolio_investments.where(investment_date: ..@end_date, conversion_date: nil).buys.sum(:amount_cents)
           - @fund.portfolio_investments.where(investment_date: ..@end_date).sells.sum(:amount_cents)) * capital_commitment.percentage / 100
        + capital_commitment.since_inception(nil, 'Income', @start_date, @end_date)
        - capital_commitment.since_inception(nil, 'Expense', @start_date, @start_date - 1)
      FORMULA
      # The quarter's unpaid expenses. since_inception, not on_date: with no name, on_date also adds the engine's cumulative copies
      ["Net Current Assets", "GenerateAccountEntry", "NAV", true, <<~FORMULA.squish],
        capital_commitment.since_inception(nil, 'Expense', @start_date, @start_date - 1)
        - capital_commitment.since_inception(nil, 'Expense', @start_date, @end_date)
      FORMULA
      # Carry only once the folio has cleared its 8% hurdle (compute_hurdle), then the class's carry % of the whole profit
      ["Estimated Carry", "GenerateAccountEntry", "NAV", true, <<~FORMULA.squish],
        profit = capital_commitment.on_date('Portfolio FMV', 'NAV', @end_date) + capital_commitment.on_date('Cash In Hand', 'NAV', @end_date)
        + capital_commitment.on_date('Net Current Assets', 'NAV', @end_date)
        + capital_commitment.capital_distribution_payments.where(completed: true, payment_date: ..@end_date).sum(:net_payable_cents)
        - capital_commitment.capital_remittance_payments.where(payment_date: ..@end_date).sum(:amount_cents);
        profit > capital_commitment.compute_hurdle(@end_date) ? profit * fund_unit_setting.carry / 100 : 0
      FORMULA
      # What the statements are compared with (see LedgerBook). Not rolled up: the roll-up would add a running copy to each folio.
      #   Closing Capital — the investor's share of net assets before carry: holdings + cash - unpaid bills + calls not yet paid
      ["Closing Capital", "GenerateAccountEntry", "Capital Account", false, <<~FORMULA.squish],
        capital_commitment.on_date('Portfolio FMV', 'NAV', @end_date) + capital_commitment.on_date('Cash In Hand', 'NAV', @end_date)
        + capital_commitment.on_date('Net Current Assets', 'NAV', @end_date)
        + capital_commitment.capital_remittances.where(remittance_date: ..@end_date).sum(:call_amount_cents)
        - capital_commitment.capital_remittance_payments.where(payment_date: ..@end_date).sum(:amount_cents)
      FORMULA
      #   Fees to date (renamed and without GST outside India, see #formulas) — the engine marks every fund total as a running total, so the ledger needs one that really is
      ["Management Fee and GST to Date", "GenerateAccountEntry", "Running Total", false, <<~FORMULA.squish]
        capital_commitment.since_inception('Management Fee', 'Expense', @start_date, @end_date)
        + capital_commitment.since_inception('GST on Management Fee', 'Expense', @start_date, @end_date)
      FORMULA
    ].freeze

    attr_reader :fund, :folios, :market

    # maker prepares, approver approves: the two people a real fund needs
    def initialize(entity:, market:, maker:, approver:, say:)
      @entity = entity
      @market = market
      @maker = maker
      @approver = approver
      @say = say
      @folios = {}
      @to_issue = [] # calls settled since units were last issued
    end

    # The fund, its two unit classes (LP units pay fee and carry, GP units pay neither) and the quarter-close formulas
    # classes: [name, fee % a year, carry %, sponsor's own?]; nil: the usual two at management_fee and carry. hurdle: a fraction a year.
    # fee_on and catch_up: see Setup::STANDARD
    def open(name:, start:, details:, management_fee: 2, carry: 20, classes: nil, hurdle: 0.08, fee_on: :commitment, catch_up: true)
      classes ||= [["Class A", management_fee, carry, false], ["Class B", 0, 0, true]]
      @unit_types = classes.map(&:first)
      @fund = Fund.create!(entity: @entity, name:, currency: @market.currency, unit_types: @unit_types.join(","), category: @market.fund_category,
                           start_date: start, first_close_date: start,
                           # First month of the financial year, counted from 0: "year to date" would otherwise follow the server's country
                           json_fields: { "month_offset_for_fy" => @market.year_start_month - 1 }, details: "#{details} — #{NOTE}")
      classes.each do |unit, fee, carry_pct, gp|
        FundUnitSetting.create!(entity: @entity, fund: @fund, name: unit, management_fee: fee, carry: carry_pct, gp_units: gp,
                                # A fraction, as compute_hurdle reads it: 0.08 is 8% a year
                                json_fields: { "hurdle_rate" => hurdle })
      end
      [*formulas(fee_on, catch_up), *StatementFormulas.all].each.with_index(1) do |(formula_name, rule_type, entry_type, roll_up, formula), i|
        FundFormula.create!(fund: @fund, entity: @entity, name: formula_name, rule_type:, entry_type:, roll_up:, formula:,
                            rule_for: entry_type == StatementFormulas::TYPE ? "Reporting" : "Accounting", sequence: i * 10, enabled: true, description: formula_name)
      end
      @say.call("  Fund #{@fund.id} #{@fund.name}")
      self
    end

    # Takes over a fund that is already there with its folios (an SPV: the app made it), so that it can be called and paid like the others
    def adopt(fund)
      @fund = fund
      @unit_types = fund.unit_types.split(",").map(&:strip)
      @folios = fund.capital_commitments.order(:id).index_by(&:folio_id)
      self
    end

    # One folio through CapitalCommitmentCreate. On a fund that already called money the app raises the catch-up
    # remittances for a later-close LP itself (CapitalCommitmentRemittanceJob).
    def commit(folio_id, investor:, kyc:, amount_cents:, date:, close: "First Close", unit: "Class A", currency: @market.currency, onboarded: true)
      cc = CapitalCommitment.new(entity: @entity, fund: @fund, investor:, investor_kyc: kyc, folio_id:, unit_type: unit, fund_close: close,
                                 folio_currency: currency, commitment_date: date, orig_folio_committed_amount_cents: amount_cents,
                                 onboarding_completed: onboarded, notes: NOTE)
      run!(CapitalCommitmentCreate, cc, "Commitment #{folio_id}", capital_commitment: cc)
      # The app numbers the folio itself when no id is given and the fund asks for it (an SPV)
      @folios[cc.folio_id] = cc
    end

    # A call at pct of commitment for every close in `closes`, approved by the second person unless approve: false
    # (a draft call the CFO has not looked at yet). excluded: folios excused from it; the others cover the shortfall.
    def call(name, pct:, call_date:, due_date:, closes:, excluded: [], approve: true)
      cc = CapitalCall.new(entity: @entity, fund: @fund, name:, call_basis: "Percentage of Commitment", percentage_called: pct,
                           close_percentages: closes.index_with { pct }, fund_closes: closes, call_date:, due_date:,
                           unit_prices: @unit_types.index_with { { "price" => UNIT_PRICE, "premium" => "0" } },
                           excluded_commitment_ids: excluded.map { |f| @folios.fetch(f).id }, cover_shortfall: excluded.any?,
                           send_call_notice_flag: false, send_payment_notification_flag: false, notes: NOTE)
      run!(CapitalCallCreate, cc, name, capital_call: cc)
      return cc unless approve

      cc.approved = true
      cc.approved_by_user = @approver
      WithValidationRules.skip { run!(CapitalCallApprove, cc, "Approve #{name}", capital_call: cc) }
      # CapitalCallJob logs and skips a remittance it cannot create, so a missing one must stop the seed here
      expected = @folios.values.count { |f| closes.include?(f.fund_close) } - excluded.size
      made = cc.capital_remittances.reload.size
      raise "#{name}: #{made} remittances for #{expected} folios — see the Rails log" unless made == expected

      cc
    end

    # Settles every unpaid remittance of a call. outcomes: folio id => what that investor did (default: paid on time)
    #   { pay: 1.0, days: -5, verify: true, notice: true }   pay = share of the amount due, days = relative to the due date
    def settle(call, outcomes = {})
      call.capital_remittances.reload.each do |remittance|
        next if remittance.capital_remittance_payments.exists?

        how = PAID_ON_TIME.merge(outcomes.fetch(remittance.folio_id, {}))
        remittance.update_column(:notification_sent, true) if how[:notice]
        receive(remittance, share: how[:pay], on: call.due_date + how[:days].days) if how[:pay].positive?
        # Verifying is a toggle. An unpaid remittance is verified too ("we checked the bank: nothing came") — only a
        # verified remittance turns Overdue; an unverified one stays Pending however late it is.
        verify(remittance) if how[:verify]
      end
      @to_issue |= [call]
      statuses = call.capital_remittances.reload.group(:status).count.map { |s, n| "#{s} #{n}" }.join(", ")
      @say.call("  #{@fund.name} · #{call.name}: #{statuses}")
    end

    # Money in: one receipt against a remittance, as a share of what was due
    def receive(remittance, share:, on:)
      due = remittance.folio_call_amount_cents + remittance.folio_other_fee_cents
      payment = CapitalRemittancePayment.new(entity: @entity, fund: @fund, capital_remittance: remittance, notes: NOTE,
                                             payment_date: [on, Time.zone.today].min, folio_amount_cents: (due * share.to_d).round,
                                             reference_no: "UTR#{remittance.capital_call_id}#{remittance.folio_id}".delete("-").first(40))
      run!(CapitalRemittancePaymentCreate, payment, "Payment #{remittance.folio_id}", capital_remittance_payment: payment)
    end

    # A payout to every folio by its share. unpaid: folios whose bank transfer bounced and is still open
    def distribute(title, date:, income_cents:, cost_cents:, unpaid: [], approve: true)
      cd = CapitalDistribution.new(entity: @entity, fund: @fund, title:, distribution_date: date, distribution_on: "Commitment Percentage",
                                   income_cents:, cost_of_investment_cents: cost_cents, reinvestment_cents: 0, generate_payments: approve,
                                   generate_payments_paid: false, unit_prices: @unit_types.index_with { UNIT_PRICE }, notes: NOTE)
      run!(CapitalDistributionCreate, cd, title, capital_distribution: cd)
      return cd unless approve

      cd.update!(approved: true, approved_by_user: @approver)
      payments = cd.capital_distribution_payments.reload
      raise "#{title}: no payments generated" if payments.empty?

      payments.each do |payment|
        next if unpaid.include?(payment.folio_id)

        payment.completed = true
        run!(CapitalDistributionPaymentUpdate, payment, "Payout #{payment.folio_id}", capital_distribution_payment: payment)
      end
      FundUnitsJob.perform_now(cd.id, "CapitalDistribution", cd.title, @maker.id)
      @say.call("  #{@fund.name} · #{title}: #{payments.size} payouts#{", unpaid: #{unpaid.join(', ')}" if unpaid.any?}")
      cd
    end

    # A change to a folio's commitment ("Top Up" and the like)
    def adjust(folio_id, amount_cents:, as_of:, type:, reason:)
      adjustment = CommitmentAdjustment.new(entity: @entity, fund: @fund, capital_commitment: @folios.fetch(folio_id), folio_amount_cents: amount_cents,
                                            reason:, as_of:, adjustment_type: type)
      run!(AdjustmentCreate, adjustment, "#{type} #{folio_id}", commitment_adjustment: adjustment)
    end

    # A secondary: part of one folio's units, receipts, payouts and history move to another investor's folio
    def transfer(from, to, ratio:, date:)
      transfer = FundUnitTransfer.new(entity: @entity, fund: @fund, from_commitment: @folios.fetch(from).reload, to_commitment: @folios.fetch(to).reload,
                                      transfer_ratio: ratio, transfer_date: date, price: UNIT_PRICE.to_i, premium: 0, transfer_account_entries: true)
      result = FundUnitTransferService.call(transfer:)
      raise "Transfer #{from} to #{to}: #{result[:error] || result[:errors]}" unless result.success?

      @say.call("  #{@fund.name} · #{ratio}% of #{from} transferred to #{to}")
    end

    # A supplier invoice or income line on the fund itself; the quarter close shares it out
    def book(name, amount_cents, date:, type: RAW_EXPENSE)
      AccountEntry.create!(entity: @entity, fund: @fund, name:, entry_type: type, reporting_date: date, amount_cents:, notes: NOTE)
    end

    # Units for the calls settled since the last time. Never again for an older call: after a transfer the buyer's copied
    # remittances have no units of their own (they came with the transfer), so the job would issue them a second time.
    def issue_units
      @to_issue.each { |c| FundUnitsJob.perform_now(c.id, "CapitalCall", c.name, @maker.id) }
      @to_issue = []
    end

    # Quarter close: units, the allocation run, then ratios for the fund and every folio — as the finance team runs it
    def close_quarter(quarter_end)
      issue_units
      start_date = quarter_end.beginning_of_quarter
      run = AllocationRun.create!(fund: @fund, entity_id: @entity.id, start_date:, end_date: quarter_end, run_allocations: true, user_id: @maker.id)
      AccountEntryAllocationJob.perform_now(@fund.id, start_date, quarter_end, rule_for: "", tag_list: nil, run_allocations: true, explain: true,
                                                                               user_id: @maker.id, generate_soa: false, template_id: nil,
                                                                               fund_ratios: false, sample: false, allocation_run_id: run.id)
      raise "#{@fund.name} #{quarter_end}: allocation run #{run.id} is #{run.reload.status}" unless run.reload.status == "Success"

      FundRatiosJob.perform_now(@fund.id, nil, quarter_end, @maker.id, true)
      @last_close = quarter_end
      @say.call("  #{@fund.name} · close #{quarter_end}: FMV #{money(value('Portfolio FMV'))}, cash #{money(value('Cash In Hand'))}, #{headline}")
    end

    # ---------- Reading back ----------

    # A fund-level total the last close worked out, in cents (paise)
    def value(name, date = @last_close)
      @fund.fund_account_entries.where(name:, reporting_date: date).sum(:amount_cents)
    end

    # "TVPI 1.42 x, DPI 0.21 x, ..." from the fund's own ratio rows
    def headline
      ratios.map { |r| "#{r.name} #{r.display_value}" }.join(", ")
    end

    def ratios(date = @last_close)
      DebtRatioDefinitions.without_loan_ratios(FundRatio.where(fund: @fund, capital_commitment_id: nil, end_date: date, owner_type: "Fund")).order(:id).first(6)
    end

    # Things that must hold after the build, as [what, ok?]. Each compares the app's output with the raw records by another route.
    def checks
      fund = @fund.reload
      buys = fund.portfolio_investments.where(investment_date: ..@last_close, conversion_date: nil).where("quantity > 0").sum(:amount_cents)
      sells = fund.portfolio_investments.where(investment_date: ..@last_close).where("quantity < 0").sum(:amount_cents)
      paid_in = fund.capital_remittance_payments.where(payment_date: ..@last_close).sum(:amount_cents)
      paid_out = fund.capital_distribution_payments.where(completed: true, payment_date: ..@last_close).sum(:net_payable_cents)
      income = raw(RAW_INCOME, @last_close)
      spent = expenses_to(@last_close.beginning_of_quarter - 1.day)
      owed = expenses_to(@last_close) - spent
      bank = paid_in - paid_out - buys + sells + income - spent
      fmv = fund.aggregate_portfolio_investments.sum { |api| api.as_of(@last_close).fmv_cents }
      folio_ratios = FundRatio.where(fund:, end_date: @last_close, name: "TVPI").where.not(capital_commitment_id: nil)
      [["folio shares add up to 100%", (fund.capital_commitments.sum(:percentage) - 100).abs < 0.001],
       ["cash from the formulas equals the bank position worked out from raw records (#{money(bank)})", close?(value("Cash In Hand"), bank)],
       ["net current assets equal the quarter's unpaid expenses (#{money(-owed)})", close?(value("Net Current Assets"), -owed)],
       ["cash is never negative at a quarter end", negative_cash_quarters.empty?],
       ["folio FMVs add up to the portfolio's FMV (#{money(fmv)})", close?(value("Portfolio FMV"), fmv)],
       ["collected total equals the verified receipts", close?(fund.collected_amount_cents, verified_receipts)],
       ["every folio holds the units its receipts and payouts give it", fund.capital_commitments.all? { |folio| units_right?(folio) }],
       ["every folio has a TVPI", folio_ratios.distinct.count(:capital_commitment_id) == fund.capital_commitments.count],
       *StatementFormulas.checks(fund, @last_close)]
    end

    # Invoices or income booked on the fund itself, up to a date
    def raw(type, to) = @fund.fund_account_entries.where(entry_type: type, reporting_date: ..to).sum(:amount_cents)

    # The management fee and its GST, up to a date. cumulative: false — the engine also keeps running totals per folio.
    def fees_to(date)
      AccountEntry.where(fund_id: @fund.id, name: ["Management Fee", "GST on Management Fee"], cumulative: false, reporting_date: ..date)
                  .where.not(capital_commitment_id: nil).sum(:amount_cents)
    end

    def expenses_to(date) = raw(RAW_EXPENSE, date) + fees_to(date)

    def money(cents) = @market.money(cents)

    private

    # The quarter's fee on the cost of what the fund held when the quarter began (the last close's own figure), instead of on commitments
    FEE_ON_INVESTED = "capital_commitment.on_date('Company Cost', 'Portfolio', @start_date - 1) * (fund_unit_setting.management_fee / 4) / 100".freeze
    # Carry only on the profit above the hurdle: the manager has no catch-up
    CARRY_ENDINGS = { true => "profit > capital_commitment.compute_hurdle(@end_date) ? profit * fund_unit_setting.carry / 100 : 0",
                      false => "hurdle = capital_commitment.compute_hurdle(@end_date); profit > hurdle ? (profit - hurdle) * fund_unit_setting.carry / 100 : 0" }.freeze

    # FORMULAS with this fund's own fee and carry
    def formulas(fee_on, catch_up)
      formulas_here.map do |name, *rest, formula|
        formula = FEE_ON_INVESTED if name == "Management Fee" && fee_on == :invested
        formula = formula.sub(CARRY_ENDINGS[true], CARRY_ENDINGS[false]) if name == "Estimated Carry" && !catch_up
        [name, *rest, formula]
      end
    end

    # FORMULAS as they are in India. Elsewhere no GST is charged on the fee, and the running total of fees is named without it.
    def formulas_here
      return FORMULAS if @market.india?

      FORMULAS.reject { |name, *| name == "GST on Management Fee" }.map do |name, *rest, formula|
        next [name, *rest, formula] unless name == "Management Fee and GST to Date"

        [@market.fees_to_date, *rest, "capital_commitment.since_inception('Management Fee', 'Expense', @start_date, @end_date)"]
      end
    end

    # 100 paise of rounding per folio line is fine; anything more is a real difference
    def close?(one, other) = (one.to_d - other.to_d).abs < 100 * 100

    # The fund's collected total counts a receipt only once someone has verified it
    def verified_receipts
      CapitalRemittancePayment.where(capital_remittance_id: @fund.capital_remittances.verified.select(:id)).sum(:amount_cents)
    end

    # Units = verified receipts (up to the amount called) less cost returned, at the unit price. One unit of tolerance per record.
    def units_right?(folio)
      issued = folio.capital_remittances.verified.sum { |r| [r.collected_amount_cents, r.call_amount_cents].min }
      redeemed = folio.capital_distribution_payments.completed.sum(:cost_of_investment_cents)
      (folio.total_fund_units_quantity.to_d - ((issued - redeemed) / (UNIT_PRICE.to_d * 100))).abs < 10
    end

    def negative_cash_quarters
      @fund.fund_account_entries.where(name: "Cash In Hand").where("amount_cents < 0").pluck(:reporting_date)
    end

    def verify(remittance)
      result = CapitalRemittanceVerify.call(capital_remittance: remittance.reload)
      raise "Verify #{remittance.folio_id}: #{result[:errors]}" unless result.success?
    end

    # Runs a service and stops the seed with its own words when it refuses
    def run!(service, record, label, **args)
      result = service.call(**args)
      raise "#{label}: #{record.errors.full_messages.to_sentence.presence || result[:errors]}" unless result.success?

      record
    end
  end
end
