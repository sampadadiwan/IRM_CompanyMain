class DemoEntity
  # Small PDFs for the demo's documents, shared by the desks that need one
  module PdfPaper
    private

    # A PDF, open for the length of the block. ASCII only: the built-in Helvetica has no rupee sign
    def with_pdf(title, lines, &)
      Dir.mktmpdir do |dir|
        path = File.join(dir, "#{title.parameterize}.pdf")
        HexaPDF::Composer.create(path, page_size: :A4, margin: 48) do |pdf|
          pdf.style(:base, font: "Helvetica", font_size: 11, line_spacing: 1.5)
          pdf.text(title, font_size: 18)
          lines.each { |line| pdf.text(line) }
        end
        File.open(path, &)
      end
    end
  end
end
