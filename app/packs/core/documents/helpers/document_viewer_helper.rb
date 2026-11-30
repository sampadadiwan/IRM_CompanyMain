# Works out who is reading a document in the viewer, and hands pdf_controller.js its settings
# (pdf-viewer-enhancements, design card ①). A share-link page is always the link reader, even when a
# user happens to be signed in (E2, E27).
module DocumentViewerHelper
  # Is the reader the owning firm's staff? DocumentPolicy#fund_side?, asked once per page view and
  # reused by the viewer settings and the reading notice (D1)
  def viewer_fund_side?(document, doc_share)
    return false if doc_share.present? || current_user.nil?

    @viewer_fund_side ||= {}
    @viewer_fund_side.fetch(document.id) { @viewer_fund_side[document.id] = policy(document).fund_side? }
  end

  # The watermark's "who": "Priya Shah · priya@sunrise.in", or the link's email. The viewer adds the
  # time when the page opens, and again on download and print (D2)
  def viewer_watermark_identity(doc_share)
    return doc_share.email if doc_share.present?
    return "" unless current_user

    [current_user.full_name, current_user.email].compact_blank.join(" · ")
  end

  # data-pdf-*-value attributes for the viewer (pdf_controller.js static values)
  def pdf_viewer_values(document, doc_share)
    fund_side = viewer_fund_side?(document, doc_share)
    values = {
      pdf_fund_side_value: fund_side,
      pdf_reading_url_value: document_page_reads_path,
      pdf_firm_name_value: document.entity.name
    }

    # Review comments: the owning firm's staff only
    if fund_side
      values[:pdf_comments_url_value] = document_document_comments_path(document)
      values[:pdf_author_key_value] = DocumentComment.author_key(current_user)
      values[:pdf_author_name_value] = current_user.full_name
    end

    # Reading time: a link reader sends a 12-hour token naming their share; a signed-in reader the document id
    if doc_share.present?
      token_service = DocShareTokenService.new(purpose: DocumentPageReadsController::READING_TOKEN_PURPOSE)
      values[:pdf_reading_token_value] = token_service.generate_token(doc_share.id, expires_in: 12.hours)
    elsif current_user
      values[:pdf_reading_document_id_value] = document.id
    end

    values
  end
end
