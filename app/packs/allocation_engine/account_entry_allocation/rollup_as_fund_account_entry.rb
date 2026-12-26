module AccountEntryAllocation
  ############################################################
  # 10. RollupAsFundAccountEntry Operation
  ############################################################
  class RollupAsFundAccountEntry < AllocationBaseOperation
    step :rollup_as_fund_account_entry

    def rollup_as_fund_account_entry(ctx, **)
      fund         = ctx[:fund]
      fund_formula = ctx[:fund_formula]
      end_date     = ctx[:end_date]
      start_date   = ctx[:start_date]

      # Rollup the fund-level entries, by default its only the fund formula name
      # For GenerateAccountEntryMultiple each name in the formula's array produced
      # its own commitment-level entries, so each prefixed name gets its own fund
      # rollup — matching what N single-name GenerateAccountEntry formulas produce.
      rollups_for_name = if fund_formula.rule_type == "GenerateAccountEntryMultiple"
                           fund_formula.multiple_entry_prefixed_names
                         else
                           [fund_formula.name]
                         end
      if fund_formula.generate_ytd_qtly
        # Add the YTD and Quarterly rollups
        AccountEntryAllocation::CreateAccountEntry::ADDITONAL_AE.each do |ae_name|
          rollups_for_name << "#{ae_name} #{fund_formula.name}"
        end
      end

      # Generate the fund-level entries for each of the names
      rollups_for_name.each do |name|
        generate_fund_rollup(ctx, name, fund, fund_formula, start_date, end_date)
      end

      true
    end

    def generate_fund_rollup(ctx, name, fund, fund_formula, start_date, end_date)
      # Destroy old fund-level entries
      AccountEntrySqlite.fund_entries.where(
        fund_id: fund.id,
        name: name,
        entity_id: fund.entity_id,
        reporting_date: end_date,
        entry_type: fund_formula.entry_type,
        generated: true,
        capital_commitment_id: nil
      ).find_each(&:destroy)

      account_entries = AccountEntrySqlite
                        .where(
                          fund_id: fund.id,
                          name: name,
                          entity_id: fund.entity_id,
                          entry_type: fund_formula.entry_type,
                          generated: true,
                          cumulative: false
                        ).where(reporting_date: start_date..end_date)

      sum_cents = account_entries.sum(:amount_cents)

      fund_rollup = AccountEntrySqlite.fund_entries.new(
        name: name,
        entity_id: fund.entity_id,
        fund_id: fund.id,
        reporting_date: end_date,
        entry_type: fund_formula.entry_type,
        generated: true,
        cumulative: true,
        fund_formula_id: fund_formula.id,
        # Since this is a rollup, the rule_for is reporting
        rule_for: :reporting,
        amount_cents: sum_cents,
        allocation_run_id: ctx[:allocation_run_id]
      )
      # E3 - saved one by one, not through insert_all, so it is converted here from its own total
      fund_rollup.tracking_amount_cents = ctx[:tracking_amounts].cents_for(fund_rollup.attributes) if ctx[:tracking_amounts]
      fund_rollup.save!
    end
  end
end
