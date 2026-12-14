# Gives AI report generation a private local copy of one report's folder documents.
#
# Every generation and refine call used to read a single shared folder (/tmp/test_documents),
# so one firm's documents could reach another firm's prompt, and a report with no folder
# reused whatever the previous report had downloaded. Each call now gets its own temporary
# directory holding only its own report's documents, removed when the block finishes.
#
# @example
#   AiReportDocuments.with_local_copy(report) do |dir|
#     PortfolioReportAgent.call(..., document_folder_path: dir)
#   end
class AiReportDocuments
  # File types the report agents and chart generator can read
  SUPPORTED_EXTENSIONS = %w[.pdf .txt .md .docx .xlsx .xls .pptx .ppt .csv].freeze

  # Downloads the report's folder documents into a fresh temp directory, yields its path,
  # and always deletes the directory afterwards.
  #
  # @param report [AiPortfolioReport] the report whose folder documents are needed
  # @yieldparam dir [String] path of the private directory (empty when the report has no folder)
  # @return [Object] the block's return value
  def self.with_local_copy(report)
    # A unique directory per call, so concurrent jobs and requests never share files
    dir = Dir.mktmpdir("ai_report_#{report.id}_")
    download(report.folder, dir)
    yield dir
  ensure
    # Remove the copy even when generation raised
    FileUtils.rm_rf(dir) if dir
  end

  # Copies each supported document of the folder into dir.
  #
  # @param folder [Folder, nil] the report's document folder
  # @param dir [String] destination directory
  # @return [void]
  def self.download(folder, dir)
    # No folder: leave the directory empty, never fall back to another report's files
    return if folder.nil?

    Rails.logger.info "[AiReportDocuments] Downloading documents for folder: #{folder.name}"

    folder.documents.each do |doc|
      next if doc.file.blank?

      begin
        # Sanitise the original filename so it is safe on disk
        filename = File.basename(doc.file.original_filename).gsub(/[^0-9A-Za-z.\-_]/, '_')
        next unless SUPPORTED_EXTENSIONS.include?(File.extname(filename).downcase)

        # Prefix with the document id so two documents with the same filename don't overwrite each other
        file_path = File.join(dir, "#{doc.id}_#{filename}")
        doc.file.open { |io| File.binwrite(file_path, io.read) }

        Rails.logger.info "[AiReportDocuments] Downloaded: #{filename}"
      rescue StandardError => e
        # One unreadable document must not stop the others
        Rails.logger.error "[AiReportDocuments] Failed to download #{doc.name}: #{e.message}"
      end
    end
  end
end
