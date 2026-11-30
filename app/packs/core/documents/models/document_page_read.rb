# One reader's running total of seconds on one page of a document, as timed by the viewer while the
# page was on screen with the tab in front. One row per (document, reader, page), added to by each
# reading update - never a row per update (D10).
# openspec/changes/pdf-viewer-enhancements/design.md#⑦-reading-store
class DocumentPageRead < ApplicationRecord
  belongs_to :entity
  belongs_to :document
  # Kept without foreign keys: a removed user or share link leaves its history (E28)
  belongs_to :user, optional: true
  belongs_to :doc_share, optional: true

  attr_readonly :entity_id

  # "u4512" for a signed-in reader, "s93" for an emailed-link reader
  def self.user_key(user)
    "u#{user.id}"
  end

  def self.share_key(doc_share)
    "s#{doc_share.id}"
  end

  # Reading activity, one row per reader of `document`, newest first (design card ⑧): pages read,
  # total seconds and last read, in a single grouped query. "Pages read" counts only pages within the
  # latest page count the viewer reported, so a file replaced with fewer pages reads "10 of 10" (E24).
  def self.summary_for(document, page_count)
    where(document_id: document.id)
      .group(:reader_key)
      .select(:reader_key,
              "MAX(user_id) AS user_id",
              "MAX(doc_share_id) AS doc_share_id",
              sanitize_sql_array(["SUM(CASE WHEN page_number <= ? AND seconds > 0 THEN 1 ELSE 0 END) AS pages_read", page_count]),
              "SUM(seconds) AS total_seconds",
              "MAX(last_read_at) AS last_read_at")
      # The aggregate, not the column: MySQL refuses an ungrouped column in ORDER BY here
      .order(Arel.sql("MAX(last_read_at) DESC"))
  end

  # The document's page count as last reported by any reader's viewer (D13)
  def self.latest_page_count(document)
    where(document_id: document.id).order(last_read_at: :desc).pick(:page_count)
  end
end
