# ⑥ The first Loans screen of a fund: six cards, what needs attention, money by month and principal by days late.
# Worked examples H35, H36, H38, E31, E32, E35, E36 — openspec/changes/debt-fund-management/business-rules.md#3-monitoring-screens--phase-2
class LoanOverviewsController < ApplicationController
  include LoanContext

  # Pill => the kinds of LoanAttentionList it shows
  # A loan in default is both late money and a credit matter
  KINDS = { "payments" => %w[in_default overdue due_soon borrowing_late borrowing_due], "credit" => %w[in_default covenant_breach suggestion covenant_missing covenant_untestable covenant_warning],
            "approvals" => %w[approval], "rates" => %w[waiting_for_rate], "close" => %w[period_close] }.freeze
  ROWS = 10

  before_action :set_fund
  after_action :verify_authorized

  def show
    authorize new_loan, :index?
    @figures = LoanOverviewFigures.new(@fund, user: current_user)
    @kind = params[:kind].presence_in(KINDS.keys)
    @kind_counts = KINDS.transform_values { |kinds| @figures.attention.count { |item| item.kind.in?(kinds) } }
    rows = @kind ? @figures.attention.select { |item| item.kind.in?(KINDS[@kind]) } : @figures.attention
    # The most urgent first; the rest behind "and N more"
    @rows = params[:all].present? ? rows : rows.first(ROWS)
    @more = rows.size - @rows.size
    loan_breadcrumbs
  end
end
