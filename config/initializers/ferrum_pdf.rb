# frozen_string_literal: true

# PDFs made from our own pages with headless Chrome (WithTrustedPdfHost#render_pdf, FinancialStatementPdf,
# SupportAssistantTranscriptPdf). One browser per process, started by the first PDF; ferrum_pdf makes one PDF at a time in it.
FerrumPdf.configure do |config|
  # Seconds for each step: loading the page, waiting for its requests, printing. One browser, so one value for every PDF.
  config.timeout = 60
  # The width scripts see while they draw, before Chrome lays the page out for paper
  config.window_size = [1024, 768]
  # A request still open after the timeout (a websocket, a slow image) prints what has loaded, rather than failing the download
  config.page_options.timeout_if_open_connections = false
end
