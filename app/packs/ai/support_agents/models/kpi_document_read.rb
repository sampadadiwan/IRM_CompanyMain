# frozen_string_literal: true

# One KPI report document the KPI Report Analyst has read. A file is read once: only a replaced file, which has
# another file_key, is read again. A file that could not be read has no row, so the next run tries it again.
#
# @see KpiReportAnalystAgent
class KpiDocumentRead < ApplicationRecord
  belongs_to :entity
  belongs_to :document

  validates :file_key, presence: true, length: { maximum: 500 }

  # The stored file's id: Shrine gives every upload its own
  def self.file_key_for(document)
    document.file.id.to_s.last(500)
  end

  # The documents, out of these, whose present file has not been read. One query for the whole list.
  #
  # @param documents [Array<Document>]
  # @return [Array<Document>]
  def self.unread(documents)
    read = where(document_id: documents.map(&:id)).pluck(:document_id, :file_key).to_h
    documents.reject { |document| read[document.id] == file_key_for(document) }
  end

  # @param file_key [String] the file that was read, taken before reading: it may have been replaced since
  def self.record!(document, file_key:, notes_count:)
    read = find_or_initialize_by(document_id: document.id)
    read.update!(entity_id: document.entity_id, file_key:, notes_count:)
  end
end
