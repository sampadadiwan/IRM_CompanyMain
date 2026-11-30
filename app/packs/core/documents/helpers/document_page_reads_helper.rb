# Labels for the Reading activity table (pdf-viewer-enhancements, design card ⑧)
module DocumentPageReadsHelper
  # Total time as m:ss, the same as each page's time so the two add up visibly: 840 s → "14:00",
  # 4 s → "0:04" (E20)
  def reading_total_time(seconds)
    reading_page_time(seconds)
  end

  # Time on one page as m:ss: 250 s → "4:10"
  def reading_page_time(seconds)
    format("%<m>d:%<s>02d", m: seconds / 60, s: seconds % 60)
  end

  # Emailed link / Staff (the document's own firm) / LP (anyone else)
  def reading_kind(row, user, firm_id)
    return "Emailed link" if row.reader_key.start_with?("s")

    user&.entity_id == firm_id ? "Staff" : "LP"
  end
end
