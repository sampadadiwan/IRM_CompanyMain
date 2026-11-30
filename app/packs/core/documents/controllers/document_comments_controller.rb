# Fund-side review comments in the document viewer (pdf-viewer-enhancements, design card ③).
# JSON only, called by custom/pdf_viewer/review_comments.js: the saved comments on open, then one
# request per annotation change. Every action is for the owning firm's staff (DocumentCommentPolicy
# → DocumentPolicy#fund_side?); changing or deleting is for the author only.
# Worked examples H14-H18, E30, E35, E36, E40-E43, X10-X18 - openspec/changes/pdf-viewer-enhancements/business-rules.md
class DocumentCommentsController < ApplicationController
  NOT_ALLOWED = "You are not allowed to view comments on this document.".freeze

  before_action :set_document
  before_action :set_comment, only: %i[update destroy]

  # A refusal is a JSON 403 the viewer can show - not the HTML redirect other pages get (X10-X12)
  rescue_from Pundit::NotAuthorizedError do
    SecurityMetrics.event(:authorization_denied, reason: "NotAuthorizedError")
    render json: { error: NOT_ALLOWED }, status: :forbidden
  end

  # GET /documents/:document_id/document_comments.json
  # { authors: { "u4512" => "Arjun Mehta" }, comments: [{ annotation_id:, xfdf: }] }
  def index
    authorize DocumentComment.new(document: @document)
    # policy_scope is not used: the document's own comments, behind the document's policy (above)
    skip_policy_scope

    # One query for the comments, one for their authors' names (query budget: ≤ 6 in all)
    rows = @document.document_comments.order(:id).pluck(:annotation_id, :xfdf, :user_id)
    authors = User.where(id: rows.map(&:last).uniq).to_h { |user| [DocumentComment.author_key(user), user.full_name] }

    render json: { authors:, comments: rows.map { |annotation_id, xfdf, _| { annotation_id:, xfdf: } } }
  end

  # POST /documents/:document_id/document_comments - a new annotation. A repeat of the same annotation
  # (a retry, a double click) updates the author's own row instead of adding a second one (E40).
  def create
    existing = @document.document_comments.find_by(annotation_id: params[:annotation_id].to_s)
    return update_comment(existing) if existing

    comment = @document.document_comments.new(user: current_user, annotation_id: params[:annotation_id].to_s)
    authorize comment
    save_comment(comment, :created)
  end

  # PATCH /documents/:document_id/document_comments/:annotation_id - the author changed it
  def update
    update_comment(@comment)
  end

  # DELETE /documents/:document_id/document_comments/:annotation_id - the author deleted it, with its
  # replies (D9). Already gone (a reply removed with its thread): nothing to do.
  def destroy
    if @comment
      authorize @comment
      @comment.destroy_thread
    else
      authorize DocumentComment.new(document: @document), :create?
    end
    head :no_content
  end

  private

  # Same rules as show? - a document the user cannot open has no comments for them
  def set_document
    @document = Document.find(params[:document_id])
  rescue ActiveRecord::RecordNotFound
    render json: { error: NOT_ALLOWED }, status: :not_found
  end

  def set_comment
    @comment = @document.document_comments.find_by(annotation_id: params[:annotation_id].to_s)
    return if @comment || action_name == "destroy"

    # Not found for update: the same answer as not allowed, so ids cannot be probed
    authorize DocumentComment.new(document: @document), :create?
    render json: { error: "This comment no longer exists. Reload the document." }, status: :not_found
  end

  # Author-only (DocumentCommentPolicy#update?), then the same cleaning as a new comment
  def update_comment(comment)
    authorize comment, :update?
    save_comment(comment, :ok)
  end

  # Cleans the XFDF (author rewritten to the signed-in user), then saves (D7)
  def save_comment(comment, status)
    result = DocumentCommentXfdf.call(xfdf: params[:xfdf], annotation_id: comment.annotation_id,
                                      author_key: DocumentComment.author_key(comment.user))
    return render(json: { error: result.error }, status: :unprocessable_entity) unless result.ok?

    comment.assign_attributes(xfdf: result.xfdf, page_number: result.page_number, in_reply_to: result.in_reply_to)
    if comment.save
      render json: { annotation_id: comment.annotation_id }, status:
    else
      render json: { error: comment.errors.full_messages.to_sentence }, status: :unprocessable_entity
    end
  end
end
