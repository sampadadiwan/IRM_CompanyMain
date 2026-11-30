# Labels for the Reading activity table (pdf-viewer-enhancements, design card ⑧)
module DocumentPageReadsHelper
  # Total time in whole minutes, rounded down: 840 s → "14 min"; under a minute → "under 1 min" (E20)
  def reading_total_time(seconds)
    seconds < 60 ? "under 1 min" : "#{seconds / 60} min"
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
