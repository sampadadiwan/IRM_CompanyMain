# The PDF viewer (public/lib, WebViewer) falls back to files we do not ship, e.g. /lib/core/pdf/full/PDFNetCWasm.js, when
# its download is cut off - as when a scenario ends while a document page is still loading. In production that is a
# harmless 404; here the RoutingError would be raised again by Capybara's reset after the last step, failing a scenario
# whose steps all passed. So a viewer file that does not exist is a plain 404 in the tests too.
class PdfViewerMissingFiles
  def initialize(app)
    @app = app
  end

  def call(env)
    @app.call(env)
  rescue ActionController::RoutingError
    # Only the viewer's own folder: any other unknown address still fails the scenario
    raise unless env["PATH_INFO"].to_s.start_with?("/lib/core/")

    [404, { "content-type" => "text/plain" }, ["Not found"]]
  end
end

Capybara.app = PdfViewerMissingFiles.new(Capybara.app)
