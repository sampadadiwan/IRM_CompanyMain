module AccountEntryAllocation
  ############################################################
  # AllocateLedgerAccounts Operation
  # Rule types AllocateLedgerAccount / AllocateLedgerAccountIndividual.
  # Takes the fund's GL journal lines (FundLedgerJournal, approved only) posted to the statement account
  # that has the same name as the formula, dated inside the run period, and allocates that amount to the
  # commitments exactly like AllocateAccountEntry-Name does with an uploaded fund-level entry: it builds
  # an unsaved fund-level entry and hands it to AllocateEntry, so the split, rounding and explanation
  # logic is shared. Nothing is written to the GL.
  #   AllocateLedgerAccount            one allocation of the period's net amount
  #   AllocateLedgerAccountIndividual  one allocation per journal
  # Journals are read from the live database (the scratch SQLite holds account entries only). Amounts are in
  # the account's natural sign (an expense is a positive cost); a reversal journal nets out on its own.
  # The opening journal is a balance, not a movement, so it is never picked up.
  # See docs/modules/allocation/gl_journal_allocation_plan.md
  ############################################################
  class AllocateLedgerAccounts < AllocationBaseOperation
    step :allocate_ledger_accounts

    def allocate_ledger_accounts(ctx, individual:, **)
      fund = ctx[:fund]
      fund_formula = ctx[:fund_formula]

      account = FinancialStatementAccount.find_by(fund_id: fund.id, name: fund_formula.name)
      raise "Error in #{fund_formula.name}:#{fund_formula.id}: no movement statement account named '#{fund_formula.name}' in #{fund}" unless account&.behaviour == "movement"

      lines = FundLedgerJournalLine.joins(:journal)
                                   .where(financial_statement_account_id: account.id)
                                   .merge(FundLedgerJournal.approved.where(fund_id: fund.id, journal_date: ctx[:start_date]..ctx[:end_date])
                                                           .where.not(kind: "opening"))

      if individual
        # One allocation per journal: a journal may have several lines on the account
        lines.group("fund_ledger_journals.id", "fund_ledger_journals.description").sum(:amount_cents).each do |(_journal_id, description), cents|
          allocate(ctx, cents, description)
        end
      else
        cents = lines.sum(:amount_cents)
        if lines.exists?
          allocate(ctx, cents, nil)
        else
          Rails.logger.warn "No approved GL journal lines for #{fund_formula.name} in #{fund.name}"
        end
      end

      true
    end

    private

    def allocate(ctx, cents, description)
      fund_formula = ctx[:fund_formula]
      entry = AccountEntrySqlite.new(entity_id: ctx[:fund].entity_id, fund_id: ctx[:fund].id, name: fund_formula.name,
                                     entry_type: fund_formula.entry_type, reporting_date: ctx[:end_date],
                                     period: "As of #{ctx[:end_date]}", amount_cents: cents, cumulative: false)
      entry.parent_name = description.to_s[0..254] if description.present?

      AccountEntryAllocation::AllocateEntry.call(ctx.merge(fund_account_entry: entry, individual_account_entries: [entry], parent: entry))
    end
  end
end
