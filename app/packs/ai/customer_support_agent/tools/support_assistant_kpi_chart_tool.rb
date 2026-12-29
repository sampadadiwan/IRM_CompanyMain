# frozen_string_literal: true

# Draws one portfolio company's KPIs, one KPI of a few companies, or one KPI against another, under a Support Assistant answer. Web chat only.
#
# The model names what to draw and never handles the picture or its figures: they come from the same lookup it would call for the table
# (PortfolioKpiComparison, as this user), the chart is built by the same code as Jarvis's (JarvisAnswerChart), and the app puts it under the
# answer word for word (SupportAssistantAnswerFilter's `append`). A chart the model typed out itself could carry a figure nobody looked up.
class SupportAssistantKpiChartTool < RubyLLM::Tool
  TOOL_NAME = "draw_kpi_chart"
  # Charts under one answer: one for each unit counts as one each
  MAX_CHARTS = 3
  HEADING = "## Chart"

  description "Draws a chart of portfolio company KPIs over time under your answer, when the user asks to plot, chart or graph them or to " \
              "see a trend. Pass several KPIs of one company, or one KPI of several companies. To plot one KPI against another, a point for each " \
              "company, pass the two KPIs and against true (companies may then be left out for all of them). KPIs in different units (crores, %, stores) " \
              "are drawn as separate charts. The app shows the chart itself: never write chart code or HTML, and never describe a figure " \
              "that compare_portfolio_kpis did not return."

  parameters({
               type: "object",
               properties: {
                 kpis: { type: "array", items: { type: "string" }, description: "The KPIs, as in compare_portfolio_kpis, e.g. [\"Revenue\", \"EBITDA margin\"]." },
                 portfolio_company_ids: { type: "array", items: { type: "integer" }, description: "The companies, from list_portfolio_companies." },
                 periods: { type: "integer", description: "How many of the latest periods, 2 to 13. 8 if left out." },
                 against: { type: "boolean", description: "Plots the first KPI (along the bottom) against the second (up the side), one point per company, as in compare_kpi_against_kpi." },
                 latest: { type: "string", enum: PortfolioKpiComparison::LATEST, description: "With against: as in compare_kpi_against_kpi." },
                 compare_with: { type: "string", enum: ["budget"], description: "Draws the budget beside the actual figure, for one KPI of one company." }
               },
               required: %w[kpis]
             })

  # @param user [User]
  # @param notices [Array<String>] app-written text shown under the answer as it is
  # @param recorder [#call, nil] the read log (tool:, summary:, outcome:, reason:)
  def initialize(user:, notices:, recorder: nil)
    super()
    @user = user
    @notices = notices
    @recorder = recorder
  end

  def name = TOOL_NAME

  # @return [String] what was drawn, in words, or why nothing was
  def execute(kpis:, portfolio_company_ids: [], periods: nil, compare_with: nil, against: false, latest: nil)
    said = against == true ? draw_against(Array(kpis), Array(portfolio_company_ids), latest.presence) : draw(Array(kpis), Array(portfolio_company_ids), (periods.presence || 8).to_i.clamp(2, PortfolioKpiComparison::MAX_PERIODS), compare_with.presence)
    record(kpis, portfolio_company_ids, "ok")
    said
  rescue Refused => e
    record(kpis, portfolio_company_ids, "error")
    "No chart was drawn: #{e.message}"
  end

  # Words the model can act on
  class Refused < StandardError; end

  private

  def draw(kpis, company_ids, periods, compare_with)
    raise Refused, "name at least one company by its id." if company_ids.empty?
    raise Refused, "chart several KPIs of one company, or one KPI of several companies." if kpis.many? && company_ids.many?
    raise Refused, "only \"budget\" can be drawn beside a figure, for one KPI of one company." if compare_with && (compare_with != "budget" || kpis.many? || company_ids.many?)

    rows = PortfolioKpiComparison.new(user: @user, kpis:, portfolio_company_ids: company_ids, periods:, compare_with:).call
    raise Refused, rows[:error] if rows.is_a?(Hash)

    charts, notes = build(rows, several_companies: company_ids.many?, budget: compare_with.present?)
    show(charts)
    ["Drawn, and shown under your answer: #{JarvisAnswerChart.drawn_words(charts)}.", *notes.map { |note| "#{note.upcase_first}." }, "Say in a sentence what it shows."].join(" ")
  end

  # Each company a point: the same rows as compare_kpi_against_kpi and the same picture as Jarvis's
  def draw_against(kpis, company_ids, latest)
    raise Refused, "pass exactly two KPIs to plot one against the other." unless kpis.size == 2
    raise Refused, "latest is one of: #{PortfolioKpiComparison::LATEST.join(', ')}." if latest && PortfolioKpiComparison::LATEST.exclude?(latest)

    rows = PortfolioKpiPairs.new(user: @user, x_kpi: kpis.first, y_kpi: kpis.last, portfolio_company_ids: company_ids, latest:).call
    raise Refused, rows[:error] if rows.is_a?(Hash)

    built = JarvisAnswerChart.scatter(JSON.parse(rows.to_json))
    raise Refused, "#{built[:refusal]}." if built[:refusal]

    show([[built[:heading], built[:spec]]])
    ["Drawn, and shown under your answer: #{built[:heading]}.", *built[:notes].map { |note| "#{note.upcase_first}." }, "Say in a sentence what it shows."].join(" ")
  end

  # @return [Array(Array<Array(String, Hash)>, Array<String>)] [unit, chart spec] pairs, and what to say about them
  def build(rows, several_companies:, budget:)
    # As the lookup's rows reach Jarvis: through JSON, with string keys and in date order
    rows = JSON.parse(rows.select { |row| row[:as_of_date] }.to_json)
    raise Refused, "none of these figures is on record." if rows.none? { |row| row["value"] }

    entry = { "rows" => rows, "columns" => rows.first.keys }
    ys = budget ? %w[value compared_value] : %w[value]
    # A line for each company, or for each KPI; the figure and its budget are two lines already
    series = (several_companies ? "portfolio_company" : "name") unless budget
    built = if JarvisAnswerChart.units_mixed?(entry, ys)
              JarvisAnswerChart.build_by_unit(entry, x: "as_of", ys:, series:, kind: "line")
            else
              JarvisAnswerChart.build(entry, x: "as_of", ys:, series:, kind: "line")
            end
    raise Refused, "#{built[:refusal]}." if built[:refusal]

    charts = built[:charts] || [[JarvisAnswerChart.unit_of(rows.find { |row| row["value"] }), built[:spec]]]
    # The columns' own names, "Value" and "Compared value", say nothing on a chart
    name_lines(charts, ["#{rows.first['name']}, actual", "#{rows.first['name']}, budget"]) if budget
    [charts, built[:notes]]
  end

  def name_lines(charts, names)
    charts.each do |chart|
      chart.last.dig("data", "datasets").zip(names) { |set, label| set["label"] = label }
      chart.last["options"]["scales"]["y"]["title"]["text"] = chart.first.presence&.upcase_first || "Value"
    end
  end

  def show(charts)
    # The heading is written once, and closes the section above it: without it the chart would sit in Follow-ups, which is not shown
    drawn = @notices.count { |notice| notice.include?("chart-renderer") }
    raise Refused, "this answer already has #{drawn} charts." if drawn + charts.size > MAX_CHARTS

    @notices << HEADING unless @notices.include?(HEADING)
    charts.each { |unit, spec| @notices << html(unit, spec) }
  end

  # One line of HTML, so that the markdown pass keeps it whole. The spec is JSON inside an escaped attribute: a name with HTML in it is only text.
  # The answer's own rules drop every style, so the height comes from a class (ai-chart--app-drawn, scaffolds.scss)
  def html(unit, spec)
    label = unit.present? ? "<p><strong>#{ERB::Util.html_escape(unit.upcase_first)}</strong></p>\n\n" : ""
    "#{label}<div class=\"ai-chart ai-chart--app-drawn\" data-controller=\"chart-renderer\" data-chart-renderer-spec-value=\"#{ERB::Util.html_escape(spec.to_json)}\">" \
      "<canvas data-chart-renderer-target=\"canvas\"></canvas></div>"
  end

  def record(kpis, company_ids, outcome)
    @recorder&.call(tool: TOOL_NAME, summary: McpToolBridge.summarize({ kpis:, portfolio_company_ids: company_ids }), outcome:)
  end
end
