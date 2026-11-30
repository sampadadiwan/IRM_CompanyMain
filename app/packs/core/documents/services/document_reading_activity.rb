# The Viewed By tab's one table (pdf-viewer-enhancements, design card ⑧): one row per person who opened
# or read a document, putting together
#   - how many times they opened it   - viewed_bies (signed-in users) and doc_shares.view_count (links)
#   - how much of it they read         - document_page_reads, grouped per reader
# so the tab no longer shows the same people in two lists. Newest activity first.
#
#   activity = DocumentReadingActivity.call(document)
#   activity.page_count  # => 12 (latest the viewer reported; 0 if nobody read it in the viewer)
#   activity.rows        # => [Row(reader_key: "u4512", opens: 3, pages_read: 9, total_seconds: 840, ...)]
#
# Three grouped queries for the whole document, then names and firms for the shown page only
# (DocumentPageReadsController#index) - nothing is looked up per row.
class DocumentReadingActivity
  Row = Struct.new(:reader_key, :user_id, :doc_share_id, :opens, :pages_read, :total_seconds,
                   :last_read_at, :last_opened_at, keyword_init: true) do
    # A link reader (s<id>) or a signed-in user (u<id>)
    def link?
      reader_key.start_with?("s")
    end

    # Any time recorded in the viewer - the Pages button needs something to show
    def read?
      total_seconds.to_i.positive?
    end

    # Sort key: the later of last read and last opened
    def last_activity
      [last_read_at, last_opened_at].compact.max
    end
  end

  attr_reader :page_count, :rows

  def self.call(document)
    new(document).tap(&:build)
  end

  def initialize(document)
    @document = document
  end

  def build
    @page_count = DocumentPageRead.latest_page_count(@document) || 0
    by_key = {}

    # 1. Reading, one grouped row per reader
    DocumentPageRead.summary_for(@document, @page_count).each do |read|
      by_key[read.reader_key] = Row.new(reader_key: read.reader_key, user_id: read.user_id, doc_share_id: read.doc_share_id,
                                        opens: 0, pages_read: read.pages_read.to_i, total_seconds: read.total_seconds.to_i,
                                        last_read_at: read.last_read_at)
    end

    # 2. Opens by signed-in users (documents#show counts each open)
    ViewedBy.where(owner: @document).where.not(user_id: nil).pluck(:user_id, :count, :updated_at).each do |user_id, count, opened_at|
      row = by_key["u#{user_id}"] ||= blank_row("u#{user_id}", user_id:)
      row.opens += count.to_i
      row.last_opened_at = opened_at
    end

    # 3. Opens through emailed links (doc_shares#view counts each open)
    @document.doc_shares.where(view_count: 1..).pluck(:id, :view_count, :viewed_at).each do |share_id, count, opened_at|
      row = by_key["s#{share_id}"] ||= blank_row("s#{share_id}", doc_share_id: share_id)
      row.opens += count.to_i
      row.last_opened_at = opened_at
    end

    @rows = by_key.values.sort_by { |row| row.last_activity || Time.zone.at(0) }.reverse
  end

  private

  # Opened, but never read in the viewer
  def blank_row(reader_key, user_id: nil, doc_share_id: nil)
    Row.new(reader_key:, user_id:, doc_share_id:, opens: 0, pages_read: 0, total_seconds: 0)
  end
end
