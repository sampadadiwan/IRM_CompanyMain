# frozen_string_literal: true

# The table of a list lookup, drawn without waiting to be asked. The model is told to call show_table, and sometimes says
# "the details are on screen" without doing it (owner, 2026-12-20: "Cant see the details"). A show_table that follows
# replaces this one; it chooses better columns, so this only has to be a sensible default.
module JarvisAutoTable
  NAMES = %w[investor investor_name full_name name title portfolio_company].freeze
  CONTEXT = %w[capital_call capital_distribution fund instrument kind import_type].freeze
  STATES = %w[status submission_status_label outcome verified state].freeze
  # Figures given as a plain number beside a currency column: a valuation table had an instrument and a date but no value (Dec 21, 2026)
  PER_UNIT = %w[per_share_value currency].freeze
  # A ratio's own column: fund ratios were drawn as sixteen names with no figures
  RATIO = %w[fund_name display_value].freeze
  MAX_COLUMNS = 6
  COMPARISONS = %w[find_documents compare_portfolio_kpis compare_portfolio_holdings get_portfolio_company_snapshot companies_needing_attention compare_value_with_trading
                   find_in_company_documents get_cap_table company_submissions check_papers_against_kpis promises_and_results explain_margin_change
                   prepare_board_meeting value_by_kpi_result board_requests compare_kpi_against_kpi advisor_onboarding investors_without_login investor_people
                   check_call_payments fund_cash_plan check_before_paying check_fund_limits investor_positions fund_performance fund_fees fund_ledger check_fund_formulas].freeze
  # KPI rows: whose, which, when, how much, against what. (The rule below took "/kpis/123" for an amount and left out the company and the
  # value, Dec 21, 2026.) Columns with nothing in them are not drawn
  KPI_COLUMNS = %w[portfolio_company name as_of value unit compared_value change_amount change note].freeze
  # What a company's papers say: which paper, where in it, and the words
  PASSAGE_COLUMNS = %w[document page passage note].freeze
  # Investments compared: each view's own columns, named by one only that view has. Empty ones are not drawn
  HOLDING_COLUMNS = {
    "change_since_date_before" => %w[portfolio_company sector fund as_of_date cost_of_remaining fmv change_since_date_before moic],
    "deal_price" => %w[portfolio_company fund deal deal_date deal_price valued_at_before valued_before_on difference_percent valued_at_latest latest_against_deal_percent],
    "to_do" => %w[portfolio_company fund price_per_unit price_date price_source valued_for_quarter to_do reason_on_file],
    "value_after" => %w[portfolio_company sector fund planned_purchases planned_sales cost_of_remaining cost_after fmv value_after share_of_value_percent share_after_percent],
    "what_if_value" => %w[portfolio_company sector fund fmv what_if_value what_if_change what_if_multiple what_if_portfolio_change_percent],
    "exit_multiple" => %w[portfolio_company sector fund status last_sold_on cost_of_sold sale_proceeds realized_gain exit_multiple],
    "price_per_unit" => %w[portfolio_company fund price_per_unit price_date price_source price_age_days price_change_percent change_since_cost_percent fmv],
    "price_effect" => %w[portfolio_company sector fund unrealized_gain price_effect currency_effect realized_gain],
    "opening_value" => %w[portfolio_company sector fund opening_value purchases sale_proceeds converted_in converted_out value_change value_change_percent closing_value
                          total_change],
    "moic" => %w[portfolio_company sector fund cost_of_remaining fmv share_of_value_percent total_gain income_received moic irr_percent]
  }.freeze
  # One company, a row for each fund and instrument we hold it through (get_portfolio_company_snapshot)
  SNAPSHOT_COLUMNS = %w[fund instrument status money_paid fmv unrealized_gain sale_proceeds moic irr_percent].freeze
  # What needs attention: which company, and the reasons in words
  ATTENTION_COLUMNS = %w[portfolio_company points reasons note].freeze
  # The price against the company's own growth
  TRADING_COLUMNS = %w[portfolio_company price_change_since_percent revenue_change_since_percent ebitda_change_since_percent price_change_over_year_percent revenue_change_percent value_ahead_by_points revenue_multiple revenue_multiple_year_before price_date reading].freeze
  # Purchases and sales: when, which way, how many, for how much. (Three amounts and no date or direction were drawn, Dec 21, 2026)
  INVESTMENT_COLUMNS = %w[portfolio_company fund investment_date transaction quantity amount cost_per_share sale_price_per_share gain].freeze
  # Valuations: what the price was, where it came from and how far it moved
  VALUATION_COLUMNS = %w[owner instrument valuation_date per_share_value currency source change_percent].freeze
  # Income: the tag tells money received from money expected. NAVs: one row for each unit class on a day
  CASHFLOW_COLUMNS = %w[portfolio_company fund payment_date tag currency amount].freeze
  NAV_COLUMNS = %w[fund unit_type nav_date nav_per_unit nav status].freeze
  # Scenarios: which, on what fund, and the fund before and after. Cap table: who holds how much
  SCENARIO_COLUMNS = %w[name fund actual_irr_percent scenario_irr_percent actual_moic scenario_moic scenario_dpi status].freeze
  CAP_TABLE_COLUMNS = %w[grouping_field instrument quantity percentage fully_diluted fully_diluted_percentage].freeze
  # What a company sent: the period, its figures, its papers, and what is missing of each
  SUBMISSION_COLUMNS = %w[as_of figures kpis_missing kpis_never_sent requested_on submitted_on papers papers_missing note].freeze
  # The lookups about one company that read its papers or its cost lines, each named by a column only it has
  COMPANY_COLUMNS = {
    "paper_figure" => %w[kpi as_of paper_figure our_figure unit status documents our_comment note],
    "times_said" => %w[said_for kind words times_said target result_for result documents note],
    "points" => %w[line percent_of_revenue_before percent_of_revenue_now points note],
    "section" => %w[section item period figure unit year_ago budget detail]
  }.freeze
  # The lookups that read every company at once, each named by a column only it has
  ACROSS_COLUMNS = {
    # A fund's rules, each view by a column only it has: what was found, whom each entry reached, what a run needs, what changed, against another fund
    "rules_count" => %w[severity rule what affects what_to_do amount],
    "investors_reached" => %w[entry investors_reached missing nil_for holdings_reached holdings_missing holdings_nil total note],
    "used_by" => %w[input state detail amount used_by what_to_do],
    "changed_by" => %w[rule change what changed_on changed_by],
    "how_it_differs" => %w[rule how_it_differs what],
    "share_of_value_percent" => %w[test result share_of_value_percent fmv company_count portfolio_companies figures_to note],
    "times_asked" => %w[portfolio_company kind request times_asked last_asked_for documents note],
    "on_chart" => %w[portfolio_company as_of x_kpi x_value x_unit y_kpi y_value y_unit note],
    # Advisors, each view by a column only it has; permission_given_on first, as its rows have investors_onboarded too
    "permission_given_on" => %w[advisor advisor_firm fund permission_given_on given_by investors_onboarded],
    "investors_onboarded" => %w[advisor advisor_firm investors_onboarded committed_onboarded investors_linked committed_linked kyc_verified kyc_submitted kyc_to_finish note],
    "linked_on" => %w[investor advisor advisor_firm how linked_on linked_by funds committed kyc_status],
    "route" => %w[route investors_total committed investors],
    "advisor_can_sign_in" => %w[investor reason funds advisor_can_sign_in],
    # The people at our investors, each view by a column only it has; may_approve_access first, as our own team has ever_signed_in too
    "may_approve_access" => %w[person company_admin may_approve_access ever_signed_in account account_made_on],
    "ever_signed_in" => %w[investor person kind access added_on days_waiting access_given_by ever_signed_in email note],
    "only_through_advisor" => %w[investor fund gets_email who_gets_it emails who_does_not_and_why],
    "notice_marked_sent" => %w[investor folio_id notice_marked_sent what_happened who_was_told emails_sent last_notice_on],
    "can_open" => %w[shared kind place papers shared_with can_open cannot_open_yet],
    # Calls and distributions: work waiting, each view of the payment checks, the cash plan, and the checks before paying
    "waiting_since" => %w[name fund date waiting_for days_waiting overdue days_overdue still_to_collect received_not_verified to_pay_out amount_not_approved note],
    "paid_in_full_on" => %w[investor capital_call due_date paid_in_full_on days_late still_owed note],
    "times_late" => %w[investor times_late days_late_longest capital_calls still_owed],
    "paid_percent" => %w[investor capital_call called collected still_owed days_late],
    "overpaid_by" => %w[investor capital_call called collected overpaid_by payment_date],
    "payment_reference" => %w[payment_reference investors capital_calls amounts_paid note],
    "why_no_units" => %w[investor capital_call collected payment_date why_no_units],
    "left_out" => %w[investor capital_call committed commitment_date left_out note],
    "cash_recorded" => %w[fund unit_class cash_recorded as_of due_in_approved due_in_not_approved due_out_approved due_out_not_approved source],
    "made_up_of" => %w[month fund due_in_approved due_in_not_approved due_out_approved due_out_not_approved made_up_of note],
    "capped_above_percent" => %w[investor capped_above_percent left_to_call call_of_that_size],
    "payment_state" => %w[investor payment_state net_payable kyc_verified bank_verified bank_details still_owes_on_calls days_open],
    # A fund's limits, and our share of a company: round by round, after a new round, and against what the funds hold
    "kind_of_rule" => %w[fund check result figure limit about room_or_excess status assigned_to fix_by],
    "our_share_percent" => %w[round round_date our_share_percent change_in_points founders_percent employees_percent others_percent held_by],
    "amount_to_keep_share" => %w[holder share_now_percent share_after_percent change_in_points amount_to_keep_share],
    "our_units_in_cap_table" => %w[portfolio_company result our_units_in_cap_table units_our_funds_hold difference by_fund],
    # A fund's ledger, each view by a column only it has: funds, periods, accounts, one account's movements, journals, and the statements
    "keeps_ledger" => %w[fund keeps_ledger ledger_since statements_to state locked_to what_stops_the_lock],
    "changed_since_locked" => %w[period_from period_to state locked_by locked_on changed_since_locked what_stops_the_lock],
    "side" => %w[account kind at_start moved at_end side],
    "balance_after" => %w[date what went_up went_down balance_after],
    "voucher" => %w[date description amount status prepared_by approved_by may_approve sent_back_because],
    "booked_as" => %w[line what booked_as this_period year_to_date last_on],
    "at_last_year_end" => %w[line at_end at_start change_in_period at_last_year_end change_since_year_end],
    "same_time_last_year" => %w[line this_period period_before year_to_date same_time_last_year change_on_last_year],
    # A deal: who is in and where they have got to, whether they can see it, and the steps
    "days_idle" => %w[investor_name status current_step steps_done steps_total primary_amount secondary_investment days_idle decline_reason],
    "can_see_deal" => %w[investor_name status can_see_deal nudge_would_reach why_not],
    "sequence" => %w[investor_name title status due_date days_late],
    # Investors' positions: one of them, all of them, and what was raised or transferred
    "unpaid_in_all" => %w[fund committed paid overdue undrawn received_back worth worth_as_of yearly_return],
    "running_share_percent" => %w[investor funds committed paid overdue undrawn worth yearly_return share_percent running_share_percent],
    "seller_commitment_now" => %w[change date fund investor commitment_from commitment_to seller buyer units_transferred price_per_unit our_value_per_unit payments_moved],
    # A capital account: each company, each investor, or the lines of one account
    "held_at_cost" => %w[portfolio_company held_at_cost held_at_value value_less_cost above_or_below_cost share_of_value_held_percent],
    "unfunded_commitment" => %w[investor opening_balance capital_called distributions_paid profit_or_loss closing_balance balance_change unfunded_commitment],
    "account_of" => %w[line quarter year_to_date since_inception on_date source],
    # Documents, how many of each kind, tasks and notes
    "signing" => %w[document investor deal fund filed_on filed_by signing],
    "counted_by" => %w[counted_by documents],
    "response_written" => %w[details investor deal assigned_to due_date status],
    "reminder_on" => %w[on investor deal author text],
    # Returns: what to check, investors against each other, and funds side by side. The first column is one only that view has
    "finding" => %w[check state finding],
    "share_of_paid_in_percent" => %w[investor fund irr_percent multiple multiple_after_carry share_of_paid_in_percent share_of_value_percent paid_not_completed],
    "fund_irr_percent" => %w[investor fund irr_percent multiple fund_irr_percent fund_multiple],
    "still_to_pay_back_today" => %w[fund as_of irr_percent multiple irr_after_carry_percent given_back_multiple irr_before_fees_percent above_or_below_paid_in note],
    # Fees: the terms, what was charged, the checks, the bills and who bore them, carry, and what is owed
    "fee_percent_a_year" => %w[fund unit_class investor fee_percent_a_year charged_on carry_percent hurdle_percent_a_year performance_fee_percent term in_force],
    "fee_charged" => %w[investor fund fee period charged_on_day fee_charged tax_on_fee fee_with_tax charged_up_to],
    "fee_check" => %w[fund fee_check result investor charged about_difference_with_tax note],
    "investors_share" => %w[investor fund investors_share share_percent fund_bill],
    "fund_bill" => %w[period expense fund fund_bill shared_with_investors not_shared fee_with_tax note],
    "carry_built_up" => %w[investor period fund carry_built_up as_at change_since_quarter_before carry_percent carry_paid_out],
    "fee_owed_for" => %w[fund fee_owed_for booked_to last_charged last_paid last_paid_on still_owed not_approved_amount status],
    # One name of several, when which is the fee or the carry is not known
    "amount_recorded" => %w[fund recorded_as amount_recorded as_at note],
    # Investors with no advisor: last, as the views above have funds too
    "funds" => %w[investor funds committed]
  }.freeze
  # KPI reports: whose, for when, where it has got to
  REPORT_COLUMNS = %w[portfolio_company as_of report_type status requested_on due_on submitted_on days_late kpis_waiting_for_approval report_notes kpi_comments note].freeze

  module_function

  # @return [String, nil] the table's HTML, marked so the panel drops it when another table replaces it; nil for a lookup
  #   that is not a list of records (a total, a count, one record)
  def render(session:, call_ref:, tool:, args:, rows:)
    return unless (tool.start_with?("list_") || COMPARISONS.include?(tool)) && rows.any?
    # One total is said, not drawn. A total for each sector is a table: "the complete breakdown is shown" was said of nothing (Dec 21, 2026)
    return if args["aggregate"].present? && rows.size < 2

    table = JarvisAnswerTable.render(session:, call_ref:, columns: args["aggregate"].present? ? total_columns(rows) : columns(rows))
    table && table[:html] && %(<div data-jarvis-auto>#{table[:html]}</div>).html_safe
  end

  # Movements that did not happen in any row: most portfolios convert nothing in a quarter, and most companies have not been sold
  def idle(rows) = %w[purchases sale_proceeds converted_in converted_out planned_purchases planned_sales income_received].select { |column| rows.none? { |row| row[column].to_s.match?(/[1-9]/) } }

  # Of these columns, the ones that say something in at least one row
  def filled(columns, rows) = columns.select { |column| rows.any? { |row| row[column].present? } }

  # Actual and budget reports are two rows of one date: which is which is said when both are listed
  def report_columns(rows)
    columns = filled(REPORT_COLUMNS, rows)
    rows.pluck("report_type").uniq.many? ? columns : columns - ["report_type"]
  end

  # Who or what, which call or fund, the amounts, a date and the state: whatever of these the rows carry
  def columns(rows)
    keys = rows.first.keys
    # Any lookup of KPIs carries both the figure and its unit
    return KPI_COLUMNS & keys if %w[value unit].all? { |key| keys.include?(key) }

    return filled(SUBMISSION_COLUMNS, rows) if keys.include?("papers_missing")

    # "points" is also a column of companies_needing_attention, whose rows have no line
    own = COMPANY_COLUMNS.find { |column, _| keys.include?(column) && (column != "points" || keys.include?("line")) }
    return filled(own.last, rows) if own

    # Holdings carry a share of value too, but no test
    across = ACROSS_COLUMNS.find { |column, _| keys.include?(column) && (column != "share_of_value_percent" || keys.include?("test")) }
    return filled(across.last, rows) if across

    return filled(ATTENTION_COLUMNS, rows) if keys.include?("points")
    return filled(TRADING_COLUMNS, rows) if keys.include?("value_ahead_by_points")
    return filled(CAP_TABLE_COLUMNS, rows) if keys.include?("grouping_field")
    return HOLDING_COLUMNS.find { |column, _| keys.include?(column) }.last & (keys - idle(rows)) if keys.include?("row_type")

    return filled(INVESTMENT_COLUMNS, rows) if keys.include?("transaction")
    return filled(CASHFLOW_COLUMNS, rows) if keys.include?("payment_date") && keys.include?("tag")
    return filled(NAV_COLUMNS, rows) if keys.include?("nav_per_unit")
    return filled(SCENARIO_COLUMNS, rows) if keys.include?("scenario_irr_percent")
    return filled(VALUATION_COLUMNS, rows) if keys.include?("per_share_value")

    return filled(SNAPSHOT_COLUMNS - idle(rows), rows) if keys.include?("money_paid")
    return report_columns(rows) if keys.include?("kpis_waiting_for_approval")
    return filled(PASSAGE_COLUMNS, rows) if keys.include?("passage")

    keys -= [JarvisAnswerTable::VIEW_LINK_COLUMN]
    named = NAMES & keys
    money = keys.select { |key| rows.any? { |row| JarvisAnswerTable::MONEY.match?(row[key].to_s) } }
    dates = keys.grep(/date/).first(1)
    (named.first(1) + (CONTEXT & keys).first(2) + money.first(3) + dates + (keys.include?(PER_UNIT.first) ? PER_UNIT & keys : RATIO & keys) + (STATES & keys).first(1)).uniq.first(MAX_COLUMNS)
  end

  # A grouped total: the group's name rather than its id when it has one
  def total_columns(rows)
    keys = rows.first.keys
    (keys.include?("group_name") ? ["group_name", *(keys - %w[group group_name])] : keys).first(MAX_COLUMNS)
  end
end
