# frozen_string_literal: true

# explain_fund_ratio: why one stored fund, folio or investor ratio is what it is. The stored row keeps only the value,
# so the ratio is rebuilt with the engine's own calculator (RatioRebuild) and explained only when the rebuild matches
# the stored value; a mismatch is itself the answer (the stored ratio is out of date) and is returned with what changed
# since (ChangedSince).
#
# Every number comes back in the one shape of plan §3.0 (Formatting#figure): `value`, `rule`, `inputs` (how to open
# its records with list_ratio_inputs), `arithmetic` for a derived figure (with the real numbers, in the engine's
# order), and `left_out` for records the rule excludes. The model copies them; it never works a figure out.
#
# Read-only: the rebuild and every read of the calculator run inside RatioRebuild.read_only (a derived exchange rate
# the engine stores is rolled back, X9). Never writes a FundRatio, never queues FundRatiosJob. The ratio's `notes`
# column is never returned (X8: it is free text and can carry planted instructions).
#
# Worked examples H1-H6, H9, H10, H21, E5, E9, E11-E15, E26 (could_not_rebuild), X8, X9 —
# docs/modules/ai/support_assistant_plans/fund_performance.md
module RatioReview
  class RatioExplanation
    include Formatting

    LOOKUP = "list_ratio_inputs"

    # In words a reader sees: what each base ratio measures (the `method` line)
    METHODS = {
      xirr: "Annual rate at which the money paid in, the money paid out and the value left on %<on>s net to zero, counting each by its date",
      gross_irr: "Annual rate at which the portfolio's purchases, sales, income and the value left on %<on>s net to zero, counting each by its date",
      moic: "Value of the holdings (FMV plus what was sold) divided by what was paid to buy them",
      dpi: "Money paid back to investors divided by the money they paid in",
      rvpi: "Value still held (FMV, cash and net current assets) divided by the money paid in",
      tvpi: "Money paid back plus the value still held, divided by the money paid in (DPI plus RVPI)",
      pic: "Money paid in divided by the money committed",
      value_to_cost: "Value of the holdings divided by the cost of the holdings still held"
    }.freeze

    # @param user [User]
    # @param ratio [FundRatio] a stored row the user may see (RatioFinder)
    def initialize(user, ratio)
      @user = user
      @ratio = ratio
    end

    # @return [Hash]
    def call
      # X9 — the rebuild, every calculator read and every input set inside one rolled-back transaction
      RatioRebuild.read_only { explain }
    end

    private

    def explain
      # A loan ratio has no equity calculator to rebuild it with; an uploaded one is answered below, as any upload
      return loan_ratio if DebtRatioDefinitions.loan_ratio?(@ratio) && @ratio.import_upload_id.nil?

      result = RatioRebuild.call(@ratio)
      out = header(result)
      case result.mode
      when :uploaded then out.merge(uploaded)
      when :scenario_run then out.merge(scenario_run)
      when :could_not_rebuild then out.merge(could_not_rebuild(result))
      else out.merge(rebuilt(result))
      end
    end

    # --- the parts every mode shares ------------------------------------------------------------------------

    # X8 — the stored row's own facts; its `notes` column is never read here
    def header(result)
      fund = @ratio.fund
      out = { ratio: { name: @ratio.name, shown_as: shown_as, as_of: date(@ratio.end_date), level: level_name,
                       computed_on: date(@ratio.created_at), view_link: fund_ratio_link(@ratio.id) },
              fund: ({ name: fund.name, currency: fund.currency, view_link: fund_link(fund.id) } if fund) }
      out[:folio] = folio_of(result) if @ratio.capital_commitment_id
      # B10-1 — the other level's figure for the same date, when there is one
      out[:ratio].merge!(other_level_keys(@user, @ratio))
      out[:mode] = result.mode.to_s
      out.compact
    end

    # The row's own shown text ("25.63 %"), else the stored value in the engine's shape
    def shown_as
      @ratio.display_value.presence || @ratio.value.to_s
    end

    def level_name
      level_label(@ratio)
    end

    def folio_of(result)
      commitment = result.commitment || @ratio.capital_commitment
      return unless commitment

      { investor: commitment.investor_name, folio_id: commitment.folio_id, view_link: commitment_link(commitment.id) }
    end

    # E12 — a row from an upload: CapHive did not work it out, so there is nothing to rebuild
    def uploaded
      { message: "This ratio was uploaded; CapHive did not compute it, so there is no working to show",
        upload: ({ view_link: "/import_uploads/#{@ratio.import_upload_id}" } if @ratio.import_upload_id) }.compact
    end

    # E13 — a scenario or cross-fund run's row
    def scenario_run
      { message: "This ratio comes from a scenario or cross-fund run; it is not rebuilt here",
        what_to_do: "Open the scenario's results for the working" }
    end

    # E26, E10 — the engine's own reason, in its own words, with the stored value
    def could_not_rebuild(result)
      service = result.error == RatioRebuild::SERVICE_DOWN
      { reason: result.error, stored: shown_as,
        what_to_do: service ? "Try again in a few minutes; the IRR service did not answer" : "Fix what the message names (a valuation or an exchange rate), then press Compute Ratios on the fund's Ratios tab for #{date(@ratio.end_date)}" }
    end

    # A loan ratio: the working saved when it ran, as How it's worked out shows it on the ratio's page.
    # Worked examples H61, E53 — openspec/changes/debt-fund-management/business-rules.md#5-credit-covenants-and-ratios--phase-4
    def loan_ratio
      result = RatioRebuild::Result.new(mode: :stored_working)
      working = stored_working_for(result, nil)
      return header(result).merge(message: "The working of this ratio was not kept. Compute the ratios again to see it") unless working

      header(result).merge(working:)
    end

    # --- a rebuilt ratio ------------------------------------------------------------------------------------

    def rebuilt(result)
      parts = RatioParts.new(result)
      out = { rebuilt: shown(result.base, result.rebuilt), method: format(METHODS[result.base] || "", on: date(result.end_date)) }
      out[:stored] = shown_as unless result.matches?
      out.merge!(working_for(result, parts))
      # FP-G1 / G9: the working stored with the ratio when it was computed, beside the rebuilt one (the rebuild still says whether it is current)
      stored_working = stored_working_for(result, parts)
      out[:stored_working] = stored_working if stored_working
      out[:formula_adjustments] = formula_adjustments(parts)
      out[:notes] = notes(result, parts)
      # Only IRR and MOIC rows ever get a Cash Flows document (FundRatio#create_cashflow_document); the multiples never do
      out[:stored_cash_flows_document] = cash_flows_document if RatioRebuild::IRR_KINDS.include?(result.base) # nil is dropped below (B10-6)
      # B10-6 — a key with nothing in it is left out, so the model has no empty field to write "()" from
      unless result.matches?
        out[:changed_since] = changed_since(result)
        out[:what_to_do] = out[:changed_since][:what_to_do]
      end
      out.compact
    end

    # A problem reading the stored working never costs the answer: the rebuilt working above stands alone
    def stored_working_for(result, parts)
      StoredWorking.new(@ratio, result, parts).call
    rescue StandardError => e
      Rails.logger.warn { "RatioExplanation: stored working for #{@ratio.id}: #{e.class}: #{e.message}" }
      nil
    end

    def shown(base, value)
      # FP-G3: a rebuilt IRR can be Not defined (nil)
      return "Not defined" if value.nil?

      %i[xirr gross_irr].include?(base) ? percent(value) : multiple(value)
    end

    # E5, E6 — differs: what changed after the ratio was computed (the records themselves are today's, H26)
    def changed_since(result)
      ChangedSince.new(fund: result.fund, commitment: result.commitment, end_date: result.end_date, computed_at: @ratio.created_at).call
    end

    # H9 — the CSV the job stored when Return Cash Flows was ticked: linked, never read (it is on S3)
    def cash_flows_document
      scope = Pundit.policy_scope(@user, Document).unscope(:order).where(owner_type: "FundRatio", owner_id: @ratio.id)
      id, name = scope.where("documents.name LIKE ?", "Cash Flows -%").order(id: :desc).pick(:id, :name)
      { name:, view_link: "/documents/#{id}" } if id
    end

    def working_for(result, parts)
      case result.base
      when :xirr, :gross_irr then { cash_flows: cash_flows_block(result, parts) }
      when :moic then { working: moic_working(result, parts) }
      when :dpi, :rvpi, :tvpi, :pic then { working: multiple_working(result, parts) }
      when :value_to_cost then { working: value_to_cost_working(result, parts) }
      else {}
      end
    end

    # --- IRR: the cash flows grouped by what each is (H1, H5, E11, E15) -------------------------------------

    def cash_flows_block(result, parts)
      summary = FlowSummary.new(result.cash_flows, currency: parts.flow_currency, end_date: result.end_date).call
      lines = summary[:lines].map { |line| line.merge(inputs: line_inputs(line[:kind], parts)).compact }
      # FP-G10: XirrCashflow#sum works now, so no `to_a` workaround
      net = result.cash_flows&.sum(&:amount) || 0
      cash_flows = summary.merge(lines:)
      cash_flows[:net] = figure(value: money(net, parts.flow_currency),
                                arithmetic: "#{summary[:paid_in]} + #{summary[:paid_out_and_value]} = #{money(net, parts.flow_currency)}",
                                rule: "Money paid in is negative; money paid out and the value left on #{date(result.end_date)} are positive")
      cash_flows.merge(inputs: inputs("cash_flows"), verify: inputs("cash_flows", verify: true))
    end

    # Where each kind of flow opens: end values to their own sets, the payments to the cash flow list
    def line_inputs(kind, parts)
      case kind
      when "fmv" then parts.fund_level? ? inputs("fmv") : inputs("folio_value", of: "Portfolio FMV")
      when "cash_in_hand" then parts.fund_level? ? inputs("cash_in_hand") : inputs("folio_value", of: "Cash In Hand")
      when "net_current_assets" then parts.fund_level? ? inputs("net_current_assets") : inputs("folio_value", of: "Net Current Assets")
      when "formula" then inputs("formula")
      else inputs("cash_flows")
      end
    end

    # --- multiples: the working, line by line, each a figure (H2-H4, H10, H21) ------------------------------

    def multiple_working(result, parts)
      base = result.base
      cur = parts.fund.currency
      rows = []
      numerator = denominator = nil
      fmv_for_formula = 0
      case base
      when :dpi
        dist = distributions_line(parts, cur)
        paid = paid_in_line(parts, cur)
        rows += [dist, paid]
        numerator = parts.distribution_cents
        denominator = parts.collected_cents
        code = "DPI"
      when :rvpi, :tvpi
        rows << distributions_line(parts, cur) if base == :tvpi
        rows += value_lines(parts, cur)
        rows << total_value_line(parts, cur, include_distributions: base == :tvpi)
        rows << paid_in_line(parts, cur)
        distributions = base == :tvpi ? parts.distribution_cents : 0
        numerator = distributions + parts.fmv_cents + parts.net_current_assets_cents + parts.cash_in_hand_cents
        denominator = parts.collected_cents
        fmv_for_formula = parts.fmv_cents
        code = base.to_s.upcase
      when :pic
        rows << paid_in_line(parts, cur)
        rows << committed_line(parts, cur)
        numerator = parts.collected_cents
        denominator = parts.committed_cents
        code = "PIC"
      end
      adj_num, adj_den = adjusted(parts, code, numerator, denominator, fmv_for_formula)
      rows += formula_lines(parts, cur, numerator, adj_num, denominator, adj_den)
      rows << ratio_line(result, cur, adj_num, adj_den)
      rows
    end

    # The engine's own formula step on the same arguments, so the working shows what the ratio really divided
    def adjusted(parts, code, numerator, denominator, fmv)
      parts.calc.send(:apply_static_formulas, code, numerator, denominator, parts.tracking?, parts.calc.ratio_formula_level,
                      label: parts.result.label, fmv:)
    end

    # The ratio itself: engine numerator over engine denominator, shown as the engine's own result (not re-divided)
    def ratio_line(result, cur, numerator, denominator)
      label = result.name
      figure(value: multiple(result.rebuilt),
             arithmetic: "#{money(numerator, cur)} ÷ #{money(denominator, cur)} = #{multiple(result.rebuilt)}").merge(label:)
    end

    # H2 — Distributions (fund: gross less reinvested; folio: net payable), E29 left out
    def distributions_line(parts, cur)
      date_text = date(parts.end_date)
      label = parts.fund_level? ? "Distributions (gross, less reinvested)" : "Distributions (net payable)"
      what = parts.fund_level? ? "gross payable less reinvested" : "net payable"
      figure(value: money(parts.distribution_cents, cur),
             rule: "Distribution payments marked completed, payment date on or before #{date_text}: #{what}",
             inputs: inputs("distributions"), left_out: distribution_left_out(parts, cur)).merge(label:)
    end

    def distribution_left_out(parts, cur)
      # Both left-out sets in one grouped query (budget: batched, not one query per kind)
      parts.distribution_left_out_stats.filter_map do |kind, (count, cents)|
        next if count.zero?

        why = kind == :not_completed ? "Payment not marked completed" : "Payment dated after #{date(parts.end_date)}"
        { why:, count:, total: money(cents, cur), inputs: inputs("left_out", of: "distributions_#{kind}") }
      end
    end

    # H2, E28 — Paid in: verified remittances' collected amount
    def paid_in_line(parts, cur)
      column = parts.fund_level? ? "payment date" : "remittance date"
      figure(value: money(parts.collected_cents, cur),
             rule: "Verified remittances: collected amount, #{column} on or before #{date(parts.end_date)}",
             inputs: inputs("paid_in"), left_out: paid_in_left_out(parts, cur)).merge(label: "Paid in (verified remittances, collected)")
    end

    def paid_in_left_out(parts, cur)
      parts.paid_in_left_out_stats.filter_map do |kind, (count, cents)|
        next if count.zero?

        why = kind == :not_verified ? "Remittance not verified" : "Remittance dated after #{date(parts.end_date)}"
        { why:, count:, total: money(cents, cur), inputs: inputs("left_out", of: "paid_in_#{kind}") }
      end
    end

    def committed_line(parts, cur)
      figure(value: money(parts.committed_cents, cur), rule: "Every commitment of the fund: committed amount",
             inputs: inputs("committed")).merge(label: "Committed")
    end

    # H4 — FMV, Cash In Hand and Net Current Assets, each from its records
    def value_lines(parts, cur)
      date_text = date(parts.end_date)
      fmv = if parts.fund_level?
              figure(value: money(parts.fmv_cents, cur), rule: "Each holding: quantity on #{date_text} × the valuation this fund accepts, in #{cur}",
                     inputs: inputs("fmv")).merge(label: "Portfolio value (FMV) on #{date_text}")
            else
              entry_line(parts, cur, "Portfolio FMV", parts.fmv_cents, inputs("folio_value", of: "Portfolio FMV"))
            end
      cash_inputs = parts.fund_level? ? inputs("cash_in_hand") : inputs("folio_value", of: "Cash In Hand")
      nca_inputs = parts.fund_level? ? inputs("net_current_assets") : inputs("folio_value", of: "Net Current Assets")
      [fmv, entry_line(parts, cur, "Cash In Hand", parts.cash_in_hand_cents, cash_inputs),
       entry_line(parts, cur, "Net Current Assets", parts.net_current_assets_cents - parts.loan_interest_cents, nca_inputs), *loan_interest_line(parts, cur)]
    end

    # Debt funds, H69 — only when the fund has closed a loan period
    def loan_interest_line(parts, cur)
      return [] if parts.loan_interest_cents.zero?

      [figure(value: money(parts.loan_interest_cents, cur),
              rule: "Interest receivable on the fund's loans at its last period close, less what was received since").merge(label: "Loan interest receivable")]
    end

    # H4 — an entry the calculator picked: the latest on or before the date, with a trace to how the entry was made
    def entry_line(parts, cur, name, cents, links)
      picks = parts.entry_picks(name)
      date_text = date(parts.end_date)
      label = picks.size == 1 ? "#{name} (entry of #{date(picks.first.reporting_date)})" : name
      rule = if parts.kyc_level?
               "The latest #{name} entry of each of the investor's folios on or before #{date_text}"
             else
               "The latest #{name} entry on or before #{date_text}"
             end
      rule = "No #{name} entry on or before #{date_text}" if picks.empty?
      line = figure(value: money(cents, cur), rule:, inputs: (links if picks.any?)).merge(label:)
      line[:trace] = trace_for(picks.first, name, parts) if picks.size == 1
      line
    end

    # The allocation lookup that explains how the entry itself was made (H19)
    def trace_for(entry, name, parts)
      trace = { lookup: "trace_allocation_figure", name:, period_end: entry.reporting_date.iso8601 }
      trace[:folio_id] = parts.commitment.folio_id unless parts.fund_level?
      trace
    end

    def total_value_line(parts, cur, include_distributions:)
      amounts = []
      amounts << parts.distribution_cents if include_distributions
      amounts += [parts.fmv_cents, parts.cash_in_hand_cents, parts.net_current_assets_cents - parts.loan_interest_cents]
      amounts << parts.loan_interest_cents unless parts.loan_interest_cents.zero?
      total = amounts.sum
      figure(value: money(total, cur), arithmetic: "#{amounts.map { |cents| money(cents, cur) }.join(' + ')} = #{money(total, cur)}").merge(label: "Total value")
    end

    # Ratio formula lines: each formula's signed total, then the side it moves (E14, E15)
    def formula_lines(parts, cur, numerator, adj_num, denominator, adj_den)
      rows = parts.formulas.map do |formula|
        entries = parts.formula_entries(formula)
        signed = entries.sum { |entry| formula_amount(parts, entry) } * parts.formula_sign(formula)
        figure(value: money(signed, cur), rule: "Ratio formula #{formula.action_text} (#{formula.account_entry_names.join(', ')}): #{entries.size} entries on or before #{date(parts.end_date)}",
               inputs: inputs("formula", ratio_formula_id: formula.id)).merge(label: "Ratio formula adjustment (#{parts.formula_side(formula)})")
      end
      rows << figure(value: money(adj_num - numerator, cur), rule: "Numerator after ratio formulas: #{money(numerator, cur)} → #{money(adj_num, cur)}").merge(label: "Numerator adjustment") if adj_num != numerator
      rows << figure(value: money(adj_den - denominator, cur), rule: "Denominator after ratio formulas: #{money(denominator, cur)} → #{money(adj_den, cur)}").merge(label: "Denominator adjustment") if adj_den != denominator
      rows
    end

    def formula_amount(parts, entry)
      parts.tracking? ? entry.tracking_amount_cents : entry.amount_cents
    end

    # Portfolio Value to Cost: the holdings' value over the cost of what is still held
    def value_to_cost_working(result, parts)
      cur = parts.fund.currency
      cost = parts.calc.total_investment_costs_cents
      value = parts.fmv_cents
      date_text = date(parts.end_date)
      [figure(value: money(value, cur), rule: "Each holding: quantity on #{date_text} × the valuation this fund accepts, in #{cur}",
              inputs: inputs("fmv")).merge(label: "Portfolio value (FMV) on #{date_text}"),
       figure(value: money(cost, cur), rule: "Cost of the holdings still held on #{date_text}").merge(label: "Cost of remaining holdings"),
       ratio_line(result, cur, value, cost)]
    end

    # --- MOIC (H6) ------------------------------------------------------------------------------------------

    def moic_working(result, parts)
      cur = result.tracking_currency || parts.fund.currency
      date_text = date(parts.end_date)
      # The rebuild's own flows already carry the parts: purchases as positive flows, sales as negative flows and the
      # portfolio value as the "FMV" flow (fund_ratio_calcs.rb moic_components), so nothing is read twice. The `moic`
      # input set reads the records per holding and its tie check guards this reading (R9).
      flows = result.cash_flows.to_a
      fmv_flows, others = flows.partition { |flow| flow.notes == "FMV" }
      bought = others.select { |flow| flow.amount.positive? }.sum { |flow| flow.amount.to_d }
      sold = -others.select { |flow| flow.amount.negative? }.sum { |flow| flow.amount.to_d }
      fmv = fmv_flows.sum { |flow| flow.amount.to_d }
      numerator, denominator = adjusted(parts, "MOIC", fmv + sold, bought, fmv)
      rows = [figure(value: money(bought, cur), rule: "Positive-quantity portfolio investments dated on or before #{date_text}: amount paid",
                     inputs: inputs("moic")).merge(label: "Cost bought"),
              figure(value: money(sold, cur), rule: "Negative-quantity portfolio investments dated on or before #{date_text}: amount received",
                     inputs: inputs("moic")).merge(label: "Proceeds sold"),
              figure(value: money(fmv, cur), rule: "Each investment's FMV on #{date_text}", inputs: inputs("moic")).merge(label: "Portfolio value (FMV)"),
              figure(value: money(fmv + sold, cur), arithmetic: "#{money(fmv, cur)} + #{money(sold, cur)} = #{money(fmv + sold, cur)}").merge(label: "Value (FMV + sold)")]
      rows += formula_lines(parts, cur, fmv + sold, numerator, bought, denominator)
      rows << ratio_line(result, cur, numerator, denominator).merge(label: "MOIC")
      rows
    end

    # --- formulas, notes (E9, E11, E14, E15) ----------------------------------------------------------------

    # E14 — the ratio formulas that adjust this ratio, each with the entries it summed
    def formula_adjustments(parts)
      cur = parts.flow_currency
      parts.formulas.map do |formula|
        entries = parts.formula_entries(formula)
        signed = entries.sum { |entry| formula_amount(parts, entry) } * parts.formula_sign(formula)
        { formula: formula.to_s, action: formula.action_text, side: parts.formula_side(formula).to_s, label: formula.label,
          skip_portfolio_fmv: formula.skip_portfolio_fmv || nil, entries: entries.size,
          **figure(value: money(signed, cur), inputs: inputs("formula", ratio_formula_id: formula.id),
                   rule: "Entries named #{formula.account_entry_names.join(', ')} dated on or before #{date(parts.end_date)}, #{formula.action_text}") }.compact
      end
    end

    # What a reader would otherwise get wrong: counted-but-unverified payments, tracking multiples, skipped FMV
    def notes(result, parts)
      notes = []
      notes << unverified_note(parts) if %i[xirr gross_irr].include?(result.base)
      notes << "tracking_multiples_not_converted: DPI, RVPI and TVPI are worked out from #{parts.fund.currency} sums, so the tracking-currency figure equals the base one" if parts.tracking? && %i[dpi rvpi tvpi pic].include?(result.base)
      notes << "skip_portfolio_fmv: a ratio formula leaves the portfolio FMV out; its entries stand in for it" if parts.formulas.any?(&:skip_portfolio_fmv)
      notes << "investor_level: the ratio covers all of the investor's folios in this fund" if parts.kyc_level?
      notes.compact
    end

    # E11 — an IRR counts every remittance payment; paid in for the multiples counts only verified remittances
    def unverified_note(parts)
      # FP-G8: the engine's own scope of the payments an IRR counts
      payments = parts.calc.irr_remittance_payments
                      .where(capital_remittance_id: CapitalRemittance.where(fund_id: parts.fund.id, verified: false).select(:id)).unscope(:order)
      count, cents = payments.pick(Arel.sql("COUNT(*)"), Arel.sql("COALESCE(SUM(capital_remittance_payments.amount_cents), 0)"))
      "unverified_payments_counted: #{count}#{" (#{money(cents, parts.fund.currency)})" if count.positive?}"
    end

    # How a figure opens: list_ratio_inputs with the input name (plan §3.0) and this row's id, so the model can pass
    # the reference straight on (no id to dig out of a view_link)
    def inputs(input, **extra)
      { lookup: LOOKUP, fund_ratio_id: @ratio.id, input:, **extra }
    end
  end
end
