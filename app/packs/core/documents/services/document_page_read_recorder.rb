# Adds one reading update from the viewer to the reader's running totals (pdf-viewer-enhancements,
# design card ⑦). Everything in the update is untrusted, so it is capped here (D11): at most 10 pages
# per update, at most 60 seconds per page, pages 1..page_count (and never above 2,000); zero, negative
# and non-numbers are dropped. A forged update can only move the sender's own row.
#
#   DocumentPageReadRecorder.call(document:, reader: { key: "u4512", user_id: 4512 },
#                                 page_count: "12", reads: { "6" => "30" })
#
# Worked examples H7, E13-E18 - openspec/changes/pdf-viewer-enhancements/business-rules.md
class DocumentPageReadRecorder
  MAX_PAGES_PER_UPDATE = 10
  MAX_SECONDS_PER_PAGE = 60
  MAX_PAGE_COUNT = 2000

  def self.call(document:, reader:, page_count:, reads:)
    new(document, reader, page_count, reads).call
  end

  def initialize(document, reader, page_count, reads)
    @document = document
    @reader = reader
    @page_count = Integer(page_count.to_s, exception: false)
    @reads = reads.respond_to?(:to_unsafe_h) ? reads.to_unsafe_h : reads.to_h
  end

  # Returns the { page => seconds } actually added
  def call
    return {} unless @page_count&.between?(1, MAX_PAGE_COUNT)

    accepted.each { |page, seconds| add(page, seconds) }
  end

  private

  # The capped, valid part of the update: the first 10 pages in page order (E17)
  def accepted
    @reads.filter_map do |page, seconds|
      page = Integer(page.to_s, exception: false)
      seconds = Integer(seconds.to_s, exception: false)
      # Pages outside the document (E16), and nothing / negative / text (E15)
      next if page.nil? || !page.between?(1, @page_count)
      next if seconds.nil? || seconds <= 0

      [page, [seconds, MAX_SECONDS_PER_PAGE].min] # (E13, E14)
    end.sort.first(MAX_PAGES_PER_UPDATE).to_h
  end

  # seconds = seconds + n on this reader's row for the page, with the page count and time, in ONE
  # atomic UPDATE - created on first read. Two updates racing to create the same row: the loser finds
  # the winner's row (E18). Cost per page: one SELECT + one UPDATE (two INSERT-path queries the first time).
  def add(page, seconds)
    row = find_or_create_row(page)
    DocumentPageRead.where(id: row.id)
                    .update_all(["seconds = seconds + ?, page_count = ?, last_read_at = ?", seconds, @page_count, Time.current])
  end

  def find_or_create_row(page)
    scope = DocumentPageRead.where(document_id: @document.id, reader_key: @reader[:key], page_number: page)
    # Objects, not ids: belongs_to would otherwise load each one to validate it
    scope.first || scope.create!(document: @document, entity: @document.entity, user_id: @reader[:user_id], doc_share_id: @reader[:doc_share_id],
                                 page_count: @page_count, last_read_at: Time.current)
  rescue ActiveRecord::RecordNotUnique
    scope.first!
  end
end
