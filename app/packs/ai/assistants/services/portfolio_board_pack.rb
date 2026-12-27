# frozen_string_literal: true

# Everything on record that bears on a company's next board meeting, in one lookup (prepare_board_meeting).
#
# It works nothing out: each section is another lookup's own answer, cut to what matters in a meeting.
#   figures      the latest period against a year ago and budget        PortfolioKpiComparison
#   margin       which cost line moved the EBITDA margin                PortfolioMarginBridge
#   promised     what the board asked for and management said           PortfolioPromises
#   papers       where the papers and our figures disagree              PortfolioPaperCheck
#   missing      periods, KPIs and papers that did not come             PortfolioSubmissions
#   investment   what we put in and what it is worth                    PortfolioHoldingComparison
#   to do        our own open tasks on the company
# The questions to ask are the assistant's to write from these rows, so that each rests on one. The papers are read once for both that need them.
class PortfolioBoardPack
  # In the order a meeting goes through them; what the company sends beyond these follows
  FIRST_KPIS = ["Revenue", "Contribution", "EBITDA", "PAT", "Cash Balance"].freeze
  MAX_KPIS = 10
  MAX_PROMISES = 8
  MAX_DIFFERENCES = 5
  PERIODS = 4
  MAX_TASKS = 5
  KEYS = %i[section item period figure unit year_ago change_on_year budget change_against_budget detail view_link].freeze

  def initialize(user:, portfolio_company_id:)
    @user = user
    @company_id = portfolio_company_id
  end

  # @return [Array<Hash>, Hash] rows in sections, or { error: }
  def call
    return { error: "This is for the firm's own team." } if @user.curr_role_investor?
    return [] unless Pundit.policy(@user, Kpi).index?

    @company = AssistantRecordAccess.find(@user, Pundit.policy_scope(@user, Investor).portfolio_companies, @company_id)
    return { error: "Portfolio company not found or access denied." } unless @company

    @reader = PortfolioPaperReader.new(user: @user, company: @company)
    rows = [figures, runway, margin, promised, papers, missing, investment, tasks].flatten.compact
    rows.empty? ? { error: "Nothing is on record for #{@company.investor_name} that bears on a meeting." } : rows
  end

  private

  def row(section, item, **rest) = KEYS.index_with(nil).merge(section:, item:, **rest)

  # A lookup that refuses has nothing for the pack: its reason is given in one row, so that a silent section is not read as "all well"
  def section(name, found)
    return [row(name, "Not available", detail: found[:error])] if found.is_a?(Hash)

    yield found
  end

  def compared(kpis, compare_with = nil)
    PortfolioKpiComparison.new(user: @user, kpis:, portfolio_company_ids: [@company.id], compare_with:, skip_unknown: true).call
  end

  def figures
    section("figures", compared(["all"], "year_ago")) do |rows|
      rows = rows.select { |found| found[:name] }
      budget = compared(["all"], "budget")
      budget = budget.is_a?(Array) ? budget.index_by { |found| found[:name] } : {}
      rows.sort_by.with_index { |found, at| [FIRST_KPIS.index(found[:name]) || FIRST_KPIS.size, at] }.first(MAX_KPIS).map { |found| figure(found, budget[found[:name]]) }
    end
  end

  def figure(found, plan)
    name = found[:reported_name] ? "#{found[:reported_name]} (#{found[:name]})" : found[:name]
    row("figures", name, period: found[:as_of_date], figure: found[:value], unit: found[:unit], year_ago: found[:compared_value], change_on_year: change(found),
                         budget: plan&.dig(:compared_value), change_against_budget: change(plan), detail: found[:note], view_link: found[:view_link])
  end

  def change(found) = ("#{'+' if found[:change].positive?}#{found[:change]} #{found[:change_unit]}" if found&.dig(:change))

  def runway
    rows = compared(["Cash runway"])
    return unless rows.is_a?(Array) && (found = rows.first)

    row("figures", "Cash runway", period: found[:as_of_date], figure: found[:value], unit: (found[:unit] if found[:value]), detail: found[:note])
  end

  def margin
    found = PortfolioMarginBridge.new(user: @user, portfolio_company_id: @company.id).call
    # No two periods to compare is no news for a meeting
    return if found.is_a?(Hash)

    found.map do |line|
      row("margin", line[:line], period: line[:as_of], figure: line[:percent_of_revenue_now], unit: "% of revenue", year_ago: line[:percent_of_revenue_before],
                                 change_on_year: "#{'+' if line[:points].positive?}#{line[:points]} points", detail: line[:how])
    end
  end

  def promised
    section("asked and promised", PortfolioPromises.new(user: @user, portfolio_company_id: @company.id, reader: @reader).call) do |rows|
      # The board's own requests, then what a figure can be set beside; the newest first in each
      rows.sort_by.with_index { |said, at| [said[:kind] == "board request" ? 0 : 1, said[:result] ? 0 : 1, at] }.first(MAX_PROMISES).map do |said|
        times = "Said for #{said[:times_said]} periods, first for #{said[:first_said_for]}." if said[:times_said] > 1
        aim = "Aimed at: #{said[:target_kpi]} #{said[:target]}; the figure for #{said[:result_for]} is beside it." if said[:result]
        row("asked and promised", said[:words], period: said[:said_for], figure: said[:result], unit: said[:result_unit], view_link: said[:view_link],
                                                detail: [said[:kind].humanize, times, aim, (said[:note] if said[:target])].compact.map { |words| words.delete_suffix(".") }.join(". "))
      end
    end
  end

  def papers
    section("papers against our figures", PortfolioPaperCheck.new(user: @user, portfolio_company_id: @company.id, reader: @reader).call) do |rows|
      summary, *others = rows
      next [] unless summary

      told = "#{summary[:figures_that_agree]} of #{summary[:figures_compared]} figures agree. #{summary[:note]}".strip
      [row("papers against our figures", summary[:status].upcase_first, detail: told),
       *others.select { |found| found[:status] == "differs" }.first(MAX_DIFFERENCES).map do |found|
         row("papers against our figures", found[:kpi], period: found[:as_of], figure: found[:our_figure], unit: found[:unit], view_link: found[:view_link],
                                                        detail: ["The paper says #{found[:paper_figure]} (#{found[:documents]})", found[:our_comment], found[:note]].compact.join(". "))
       end]
    end
  end

  def missing
    section("missing", PortfolioSubmissions.new(user: @user, portfolio_company_id: @company.id, periods: PERIODS).call) do |rows|
      rows.select { |found| found[:row_type] == "period" }.filter_map do |found|
        words = [("Figures: #{found[:figures]}" unless found[:figures] == "in and approved"), ("KPIs: #{found[:kpis_missing]}" if found[:kpis_missing]),
                 ("Papers: #{found[:papers_missing]}" if found[:papers_missing]), ("Never sent, though most others do: #{found[:kpis_never_sent]}" if found[:kpis_never_sent])].compact
        row("missing", "Not in for this period", period: found[:as_of], detail: words.join(". "), view_link: found[:view_link]) if words.any?
      end
    end
  end

  # One row for each fund: two funds' investments are in two currencies
  def investment
    found = PortfolioHoldingComparison.new(user: @user, portfolio_company_ids: [@company.id]).call
    return unless found.is_a?(Array)

    found.select { |holding| holding[:fund] }.map do |holding|
      row("investment", holding[:fund], period: holding[:as_of_date], figure: holding[:moic], unit: "times cost", view_link: holding[:view_link],
                                        detail: "Invested #{money(holding, :invested)}, now worth #{money(holding, :fmv)}, #{holding[:status]}")
    end
  end

  def money(holding, key) = "#{holding[:currency]} #{ActiveSupport::NumberHelper.number_to_delimited(holding[key].to_d.round(0).to_i)}"

  def tasks
    return unless Pundit.policy(@user, Task).index?

    Pundit.policy_scope(@user, Task).where(owner: @company, completed: false).order(:due_date, :id).limit(MAX_TASKS).map do |task|
      row("to do", task.details.to_s.squish.truncate(160), period: task.due_date&.iso8601, detail: "Our own open task", view_link: "/tasks/#{task.id}")
    end
  end
end
