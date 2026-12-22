# PDF download of one scenario: what its Scenario, Cash flows and Sensitivity tabs show, in one file.
# It prints saved results only and never computes. Rendered with headless Chrome (FerrumPdf), as
# FinancialStatementPdf is. Other scenarios of the fund (the Compare tab) are deliberately left out.
class FundScenarioPdf
  def initialize(fund_scenario)
    @fund_scenario = fund_scenario
  end

  # The current result, or the last good one while a newer one is pending or failed (as the screen does)
  def result
    return @result if defined?(@result)

    current = @fund_scenario.current_result
    @result = current&.ok? ? current : @fund_scenario.last_ok_result
  end

  def html
    # Rendered through the controller so the view gets the app helpers (FundScenariosHelper, l)
    FundScenariosController.render(template: "fund_scenarios/pdf", layout: false, assigns: { fund_scenario: @fund_scenario, result: })
  end

  def render
    FerrumPdf.render_pdf(html:, javascript_enabled: false,
                         pdf_options: { format: :A4, print_background: true, margin_top: 0.55, margin_bottom: 0.65, margin_left: 0.45, margin_right: 0.45,
                                        display_header_footer: true, header_template: "<span></span>", footer_template: footer })
  end

  def filename
    # A name with no Latin letters parameterizes to nothing
    "#{@fund_scenario.name.parameterize.presence || 'fund'}-scenario-#{@fund_scenario.as_of_date.strftime('%Y-%m-%d')}.pdf"
  end

  private

  # Scenario name and page numbers on every page
  def footer
    "<div style='font-size:8px;width:100%;text-align:center;color:#888'>#{ERB::Util.html_escape(@fund_scenario.name)} — Confidential — " \
      "Page <span class='pageNumber'></span> of <span class='totalPages'></span></div>"
  end
end
