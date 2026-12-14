# Review comments on a document (pdf-viewer-enhancements, design card ③). Every rule delegates to
# DocumentPolicy#fund_side? of the comment's document - comments never reach anyone outside the
# owning firm - and only the author may change or delete a comment.
# Worked examples E30, X10-X12 - openspec/changes/pdf-viewer-enhancements/business-rules.md
class DocumentCommentPolicy < ApplicationPolicy
  def index?
    fund_side?
  end

  def create?
    fund_side?
  end

  # The author only (X12)
  def update?
    fund_side? && record.user_id == user.id
  end

  def destroy?
    update?
  end

  private

  def fund_side?
    DocumentPolicy.new(user, record.document).fund_side?
  end
end
