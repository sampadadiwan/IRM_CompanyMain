# frozen_string_literal: true

# H47 — prints a Support Assistant conversation (SupportAssistantTranscriptsController's page) to an A4 PDF
# with headless Chrome, as FinancialStatementPdf and the fund dashboard do. A page with charts draws them
# with chart.js first: the page sets window.transcriptReady once they are drawn (or at once when it has none),
# and the print waits for that, up to CHARTS_WAIT, so a chart that fails never holds the download.
class SupportAssistantTranscriptPdf
  CHARTS_WAIT = 10.seconds
  TITLE_MAX = 120

  # Margins in inches; the footer sits in the bottom one
  PDF_OPTIONS = { format: :A4, print_background: true, margin_top: 0.5, margin_bottom: 0.6, margin_left: 0.45,
                  margin_right: 0.45, display_header_footer: true, header_template: "<span></span>" }.freeze

  # @param html [String] the page, rendered by the controller
  # @param display_url [String] the address Chrome gives the page, on our own trusted host ("https://app.caphive.com/"): assets load from it
  # @param title [String] the conversation's title, for every page's footer
  # @return [String] the PDF, binary
  def self.render(html:, display_url:, title:)
    # The block runs once the page has loaded, before it is printed
    FerrumPdf.render_pdf(html:, display_url:, pdf_options: { **PDF_OPTIONS, footer_template: footer(title) }) do |_browser, page|
      wait_for_charts(page)
    end
  end

  # chart.js's bundle (vendor/javascript, the importmap's "chart.js" pin), read once per process
  #
  # @return [String]
  def self.chartjs_source
    @chartjs_source ||= Rails.root.join("vendor/javascript/chart.js.js").read.tap do |source|
      # It goes inside a <script> element: a closing tag in it would end the element early
      raise "chart.js bundle holds a closing script tag" if source.include?("</script")
    end
  end

  # The conversation's first question, on one line: the PDF's title and its file name
  #
  # @param messages [Array<AgentChatMessage>] oldest first
  # @return [String]
  def self.title(messages)
    question = messages.find { |message| message.role == "user" }&.content.to_s.squish
    question.presence&.truncate(TITLE_MAX) || "Support Assistant conversation"
  end

  # "Support Assistant – Why is my unfunded zero – 2026-12-15.pdf", safe on every system
  #
  # @param title [String]
  # @param session [AgentChatSession]
  # @return [String]
  def self.filename(title, session)
    # A machine date (sorts by name), not a display one
    name = "Support Assistant – #{title.truncate(60, omission: '')} – #{session.created_at.to_date.strftime('%Y-%m-%d')}.pdf"
    ActiveStorage::Filename.new(name).sanitized
  end

  # The conversation's title and the page count at the foot of every page. Chrome's own template: inline
  # styles only, and its default font size is too small to read.
  def self.footer(title)
    "<div style='font-size:8px;width:100%;padding:0 32px;display:flex;justify-content:space-between;color:#5A6A85'>" \
      "<span>CapHive Support Assistant · #{ERB::Util.html_escape(title.truncate(90))}</span>" \
      "<span>Page <span class='pageNumber'></span> of <span class='totalPages'></span></span></div>"
  end

  # Waits until the page says its charts are drawn, or CHARTS_WAIT passes
  def self.wait_for_charts(page)
    deadline = CHARTS_WAIT.from_now
    sleep 0.1 until page.evaluate("window.transcriptReady === true") || Time.current > deadline
  end
  private_class_method :footer, :wait_for_charts
end
