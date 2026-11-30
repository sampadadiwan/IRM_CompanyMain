# Sends the in-app alert for a new review comment (pdf-viewer-enhancements, design card ④, D15):
# to the document's uploader and everyone who commented on it before, never the comment's author,
# and only to people who are still fund-side for the document (they may have left the firm - E39).
# Runs after the comment is committed; safe to retry - one alert per comment.
# Worked examples H19, H20, E37-E39, E46 - openspec/changes/pdf-viewer-enhancements/business-rules.md
class DocumentCommentNotificationJob < ApplicationJob
  queue_as :default

  # A bound on the people one comment can alert (the earliest commenters are kept)
  MAX_RECIPIENTS = 25

  def perform(comment_id)
    # Deleted before the job ran: nothing to say (E46)
    comment = DocumentComment.find_by(id: comment_id)
    return unless comment

    # Already sent on an earlier attempt
    return if Noticed::Event.exists?(record: comment, type: DocumentCommentNotifier.name)

    users = recipients(comment)
    return if users.empty?

    DocumentCommentNotifier.with(record: comment, entity_id: comment.entity_id).deliver(users)
  end

  private

  # Uploader + earlier commenters, minus the author, each once, still fund-side (E37-E39)
  def recipients(comment)
    document = comment.document
    earlier_ids = document.document_comments.where(id: ...comment.id)
                          .unscope(:order).distinct.pluck(:user_id)
    ids = ([document.user_id] + earlier_ids).uniq - [comment.user_id]

    User.where(id: ids).order(:id).limit(MAX_RECIPIENTS).select do |user|
      DocumentPolicy.new(user, document).fund_side?
    end
  end
end
