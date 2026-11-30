# Reading time per page (pdf-viewer-enhancements, design cards ⑦ and ⑧).
#   create - a reading update from the viewer's reading timer. A signed-in reader may send it for a
#            document they can open; an emailed-link reader sends the 12-hour reading token their share
#            page was given (D12), which names the share and so the document.
#   index  - the Viewed By tab's Reading activity table (lazy turbo frame), owning firm's staff only.
#   pages  - one reader's time per page (nested lazy frame), same rule.
# Worked examples H7-H9, E13-E28, X3-X9 - openspec/changes/pdf-viewer-enhancements/business-rules.md
class DocumentPageReadsController < ApplicationController
  # A link reader is not signed in: their reading token is the credential (as DocSharesController#view)
  skip_before_action :authenticate_user!, only: :create

  READING_TOKEN_PURPOSE = "doc_share_reading".freeze

  # The frames are swapped into the Viewed By tab: no page layout around them (the layout's menu,
  # favourites and bell counts cost queries the frame never shows)
  layout false
  READERS_PER_PAGE = 25

  # POST /document_page_reads
  def create
    document, reader = reading_from_token || reading_from_session
    # Unknown or expired token, or a document that does not exist: nothing recorded (X4, E26)
    return head(:not_found) unless document

    DocumentPageReadRecorder.call(document:, reader:, page_count: params[:page_count], reads: params[:reads] || {})
    head :no_content
  end

  # GET /document_page_reads?document_id= - the Viewed By tab's one table (lazy frame): who opened the
  # document, how often, and how much of it they read
  def index
    @document = Document.find(params[:document_id])
    authorize @document, :fund_side?
    skip_policy_scope

    # Opens and reading put together, one row per person, newest first (DocumentReadingActivity)
    activity = DocumentReadingActivity.call(@document)
    @page_count = activity.page_count
    @pagy, @readers = page_of(activity.rows)

    # Names and firms for the shown rows only, in two queries (no per-row lookups)
    @users = User.includes(:entity).where(id: @readers.filter_map(&:user_id)).index_by(&:id)
    @doc_shares = DocShare.where(id: @readers.filter_map(&:doc_share_id)).index_by(&:id)
    # "Staff" in the Kind column: readers from the document's own firm
    @firm_id = @document.entity_id
  end

  # GET /document_page_reads/pages?document_id=&reader_key= - one reader's time on every page
  def pages
    @document = Document.find(params[:document_id])
    authorize @document, :fund_side?

    @reader_key = params[:reader_key].to_s
    @page_count = DocumentPageRead.latest_page_count(@document) || 0
    @seconds_by_page = DocumentPageRead.where(document_id: @document.id, reader_key: @reader_key)
                                       .pluck(:page_number, :seconds).to_h
  end

  private

  # 25 rows a page; a page number past the end shows the last page (E23)
  def page_of(rows)
    pages = [(rows.size / READERS_PER_PAGE.to_f).ceil, 1].max
    pagy = Pagy.new(count: rows.size, page: params[:page].to_i.clamp(1, pages), limit: READERS_PER_PAGE)
    [pagy, rows[pagy.offset, pagy.limit] || []]
  end

  # [document, reader] from a share page's reading token; nil when no token was sent
  def reading_from_token
    return if params[:reading_token].blank?

    # Authorization by token, not Pundit: there is no user (X5 - the token's share decides the document)
    skip_authorization
    share_id = DocShareTokenService.new(purpose: READING_TOKEN_PURPOSE).verify_token(params[:reading_token])
    doc_share = share_id && DocShare.find_by(id: share_id)
    return [nil, nil] unless doc_share

    [doc_share.document, { key: DocumentPageRead.share_key(doc_share), doc_share_id: doc_share.id }]
  end

  # [document, reader] for a signed-in reader who can open the document (X3)
  def reading_from_session
    document = current_user && Document.find_by(id: params[:document_id])
    # No session or no such document: nothing to authorize against, and nothing is recorded
    unless document
      skip_authorization
      return [nil, nil]
    end

    authorize document, :show?
    [document, { key: DocumentPageRead.user_key(current_user), user_id: current_user.id }]
  end
end
